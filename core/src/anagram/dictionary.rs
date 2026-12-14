//! The dictionary: the SharpBlue dictionary's `dict.db` (the same file dictws
//! serves), which the app ships as a resource. Its `words` table is Collins
//! Scrabble Words (CSW15, plus words dropped from CSW12 that it kept, plus
//! the words CSW19 and CSW24 added); its definitions are looked up as asked.
//!
//! The list is licensed by Collins, so dict.db isn't in git:
//! `tools/fetch-dictionary.sh` fetches it.

use super::definitions::{Definition, Definitions};
use crate::error::Result;
use std::path::Path;
use std::sync::Mutex;

pub struct Dictionary {
    /// Every word, lower-case a–z, sorted.
    words: Vec<Box<str>>,
    /// Lookups share one SQLite connection, which isn't safe to share
    /// between threads unguarded.
    definitions: Mutex<Definitions>,
}

/// How many of each letter `word` has, or `None` if it has anything but a–z.
pub fn letter_counts(word: &str) -> Option<[u8; 26]> {
    let mut counts = [0u8; 26];
    for b in word.bytes() {
        if !b.is_ascii_lowercase() {
            return None;
        }
        counts[(b - b'a') as usize] += 1;
    }
    Some(counts)
}

/// Whether `word` uses only `letters` (each no more times than it's there).
pub fn makes(letters: &[u8; 26], word: &str) -> bool {
    let mut left = *letters;
    for b in word.bytes() {
        let i = b.wrapping_sub(b'a') as usize;
        if i >= 26 || left[i] == 0 {
            return false;
        }
        left[i] -= 1;
    }
    true
}

impl Dictionary {
    /// Opens dict.db and reads its word list.
    pub fn open(path: &Path) -> Result<Dictionary> {
        let definitions = Definitions::open(path)?;
        let mut words: Vec<Box<str>> = definitions
            .words()?
            .into_iter()
            .map(|w| w.trim().to_string())
            .filter(|w| !w.is_empty() && w.bytes().all(|b| b.is_ascii_lowercase()))
            .map(String::into_boxed_str)
            .collect();
        words.sort_unstable();
        words.dedup();
        Ok(Dictionary { words, definitions: Mutex::new(definitions) })
    }

    pub fn len(&self) -> usize {
        self.words.len()
    }

    pub fn is_empty(&self) -> bool {
        self.words.is_empty()
    }

    /// Every word, sorted.
    pub fn words(&self) -> impl Iterator<Item = &str> {
        self.words.iter().map(|w| &**w)
    }

    pub fn is_word(&self, word: &str) -> bool {
        self.words.binary_search_by(|w| (**w).cmp(word)).is_ok()
    }

    /// Every word of at least `min` letters that `letters` makes, shortest
    /// first and alphabetical within a length.
    pub fn words_from(&self, letters: &str, min: usize) -> Vec<&str> {
        let Some(counts) = letter_counts(letters) else { return Vec::new() };
        let max = letters.len();
        let mut found: Vec<&str> = self.words().filter(|w| (min..=max).contains(&w.len()) && makes(&counts, w)).collect();
        found.sort_by(|a, b| a.len().cmp(&b.len()).then(a.cmp(b)));
        found
    }

    /// Every word exactly `length` letters long.
    pub fn of_length(&self, length: usize) -> impl Iterator<Item = &str> {
        self.words().filter(move |w| w.len() == length)
    }

    pub fn define(&self, word: &str) -> Result<Definition> {
        self.definitions.lock().unwrap_or_else(|e| e.into_inner()).define(word)
    }
}
