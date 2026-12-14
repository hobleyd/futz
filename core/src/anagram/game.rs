//! An anagram puzzle in play: the letters, every word they make, and the
//! words found so far. Saved as JSON after every guess.

use super::dictionary::{letter_counts, makes, Dictionary};
use super::MIN_WORD;
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Source {
    /// Dealt: the letters of a random word of the chosen length.
    Dealt,
    /// Letters the player typed in.
    Entered,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    /// The letters, in the order they're laid out.
    pub letters: String,
    /// The word the letters were dealt from, if they were.
    pub source_word: Option<String>,
    pub source: Source,
    /// Every word to find, shortest first, alphabetical within a length.
    pub words: Vec<String>,
    /// Found so far, in the order found.
    pub found: Vec<String>,
    /// The player asked to see every word.
    pub revealed: bool,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum Guess {
    Found,
    AlreadyFound,
    TooShort,
    /// Uses a letter that isn't there, or one too many times.
    NotTheLetters,
    NotAWord,
}

#[derive(Debug, Clone, Serialize)]
pub struct WordView {
    pub length: usize,
    /// The word, once found or revealed.
    pub word: Option<String>,
    pub found: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub letters: String,
    pub source: Source,
    /// The word the letters came from, once the puzzle's over.
    pub source_word: Option<String>,
    pub words: Vec<WordView>,
    pub found: usize,
    pub total: usize,
    pub finished: bool,
    pub revealed: bool,
}

/// Lower-cases `text` and keeps only its letters.
pub fn clean(text: &str) -> String {
    text.chars().filter(char::is_ascii_alphabetic).map(|c| c.to_ascii_lowercase()).collect()
}

/// `letters` in a random order, other than `avoid` if there's another.
fn scramble(rng: &mut Rng, letters: &str, avoid: &str) -> String {
    let mut bytes = letters.as_bytes().to_vec();
    for _ in 0..10 {
        rng.shuffle(&mut bytes);
        if bytes != avoid.as_bytes() {
            break;
        }
    }
    String::from_utf8(bytes).unwrap_or_else(|_| letters.to_string())
}

impl Game {
    /// A puzzle from the letters of `word`, scrambled.
    pub fn dealt(id: String, word: &str, dictionary: &Dictionary, rng: &mut Rng) -> Game {
        Game {
            id,
            letters: scramble(rng, word, word),
            source_word: Some(word.to_string()),
            source: Source::Dealt,
            words: dictionary.words_from(word, MIN_WORD).into_iter().map(String::from).collect(),
            found: Vec::new(),
            revealed: false,
        }
    }

    /// A puzzle from letters the player typed in.
    pub fn entered(id: String, text: &str, dictionary: &Dictionary, rng: &mut Rng) -> Result<Game> {
        let letters = clean(text);
        if letters.len() < MIN_WORD {
            return Err(Error::new(format!("Type at least {MIN_WORD} letters.")));
        }
        if letters.len() > super::MAX_LETTERS {
            return Err(Error::new(format!("That's more than {} letters.", super::MAX_LETTERS)));
        }
        let words: Vec<String> = dictionary.words_from(&letters, MIN_WORD).into_iter().map(String::from).collect();
        if words.is_empty() {
            return Err(Error::new(format!("No words of {MIN_WORD} letters or more in those letters.")));
        }
        Ok(Game {
            id,
            letters: scramble(rng, &letters, ""),
            source_word: None,
            source: Source::Entered,
            words,
            found: Vec::new(),
            revealed: false,
        })
    }

    pub fn finished(&self) -> bool {
        self.revealed || self.found.len() == self.words.len()
    }

    /// Every word found, none revealed.
    pub fn completed(&self) -> bool {
        !self.revealed && self.found.len() == self.words.len()
    }

    pub fn guess(&mut self, text: &str) -> Guess {
        let word = clean(text);
        if word.len() < MIN_WORD {
            return Guess::TooShort;
        }
        if self.found.contains(&word) {
            return Guess::AlreadyFound;
        }
        let fits = letter_counts(&self.letters).is_some_and(|counts| makes(&counts, &word));
        if !fits {
            return Guess::NotTheLetters;
        }
        // Every word the letters make is in `words`.
        if !self.words.contains(&word) {
            return Guess::NotAWord;
        }
        if !self.finished() {
            self.found.push(word);
        }
        Guess::Found
    }

    pub fn reveal(&mut self) {
        self.revealed = true;
    }

    pub fn view(&self) -> GameView {
        let finished = self.finished();
        let words = self
            .words
            .iter()
            .map(|w| {
                let found = self.found.contains(w);
                WordView { length: w.len(), word: (found || finished).then(|| w.clone()), found }
            })
            .collect();
        GameView {
            id: self.id.clone(),
            letters: self.letters.clone(),
            source: self.source,
            source_word: if finished { self.source_word.clone() } else { None },
            words,
            found: self.found.len(),
            total: self.words.len(),
            finished,
            revealed: self.revealed,
        }
    }
}
