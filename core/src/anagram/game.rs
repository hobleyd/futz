//! An anagram puzzle in play: the letters, every word they make laid out as
//! a crossword (with the ones that don't fit kept aside), and the words found
//! so far. Saved as JSON after every guess.
//!
//! Finding every word in the crossword completes the puzzle. A word scores a
//! point a letter, or two a letter if it isn't in the crossword.

use super::crossword::{lay_out, Crossword, Limits};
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
    /// The words laid out as a crossword. Saves from before there was one
    /// get one when they're loaded.
    #[serde(default)]
    pub grid: Crossword,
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
    pub in_grid: bool,
    /// What it scores (or scored).
    pub points: usize,
}

/// A word in the crossword.
#[derive(Debug, Clone, Serialize)]
pub struct EntryView {
    pub row: usize,
    pub col: usize,
    pub across: bool,
    pub length: usize,
    /// The word, once found or revealed.
    pub word: Option<String>,
    pub found: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct GridView {
    pub rows: usize,
    pub cols: usize,
    pub entries: Vec<EntryView>,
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
    pub grid: GridView,
    /// Words in the crossword found, and how many there are.
    pub grid_found: usize,
    pub grid_total: usize,
    pub score: usize,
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
    /// A puzzle from the letters of `word`, scrambled. Lay it out with
    /// `lay_out` before it's played.
    pub fn dealt(id: String, word: &str, dictionary: &Dictionary, rng: &mut Rng) -> Game {
        Game {
            id,
            letters: scramble(rng, word, word),
            source_word: Some(word.to_string()),
            source: Source::Dealt,
            words: dictionary.words_from(word, MIN_WORD).into_iter().map(String::from).collect(),
            found: Vec::new(),
            revealed: false,
            grid: Crossword::default(),
        }
    }

    /// Lays the words out as a crossword no bigger than `limits`.
    pub fn lay_out(&mut self, limits: Limits, rng: &mut Rng) {
        self.grid = lay_out(&self.words, limits, rng);
    }

    /// A puzzle from letters the player typed in, laid out in `limits`.
    pub fn entered(id: String, text: &str, dictionary: &Dictionary, limits: Limits, rng: &mut Rng) -> Result<Game> {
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
        let mut game = Game {
            id,
            letters: scramble(rng, &letters, ""),
            source_word: None,
            source: Source::Entered,
            words,
            found: Vec::new(),
            revealed: false,
            grid: Crossword::default(),
        };
        game.lay_out(limits, rng);
        Ok(game)
    }

    fn grid_found(&self) -> usize {
        self.grid.placements.iter().filter(|p| self.found.contains(&p.word)).count()
    }

    fn grid_done(&self) -> bool {
        self.grid_found() == self.grid.placements.len()
    }

    pub fn finished(&self) -> bool {
        self.revealed || self.grid_done()
    }

    /// Every word in the crossword found, none revealed.
    pub fn completed(&self) -> bool {
        !self.revealed && self.grid_done()
    }

    /// A point a letter, two if the word isn't in the crossword.
    pub fn points(&self, word: &str) -> usize {
        if self.grid.contains(word) { word.len() } else { word.len() * 2 }
    }

    pub fn score(&self) -> usize {
        self.found.iter().map(|w| self.points(w)).sum()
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
                WordView {
                    length: w.len(),
                    word: (found || finished).then(|| w.clone()),
                    found,
                    in_grid: self.grid.contains(w),
                    points: self.points(w),
                }
            })
            .collect();
        let entries = self
            .grid
            .placements
            .iter()
            .map(|p| {
                let found = self.found.contains(&p.word);
                EntryView {
                    row: p.row,
                    col: p.col,
                    across: p.across,
                    length: p.word.len(),
                    word: (found || finished).then(|| p.word.clone()),
                    found,
                }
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
            grid: GridView { rows: self.grid.rows, cols: self.grid.cols, entries },
            grid_found: self.grid_found(),
            grid_total: self.grid.placements.len(),
            score: self.score(),
            finished,
            revealed: self.revealed,
        }
    }
}
