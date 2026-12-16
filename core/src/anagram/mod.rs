//! Anagrams: a handful of letters, and every word in the dictionary that can
//! be made from them.
//!
//! - `dictionary`: the SharpBlue dictionary (dict.db): the word list (Collins
//!   Scrabble Words), every word a set of letters makes, and definitions
//! - `crossword`: laying a puzzle's words out as a crossword
//! - `definitions`: reading dict.db's words and definitions
//! - `game`: a puzzle in play: the letters, the words to find, what's found

pub mod crossword;
pub mod definitions;
pub mod dictionary;
pub mod game;

#[cfg(test)]
pub(crate) mod tests;

/// Words shorter than this don't count.
pub const MIN_WORD: usize = 3;
/// The longest set of letters a puzzle can have (a Scrabble word's limit).
pub const MAX_LETTERS: usize = 15;
