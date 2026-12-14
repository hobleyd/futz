//! Engine for Futz, a collection of time-wasting games.
//!
//! - `anagram`: the word list, and puzzles of finding every word in some letters
//! - `blocks`: Toy Blocks, dropping Tetris shapes onto a grid to clear lines
//! - `lab`: Mad Lab, sorting reagents into flasks by pouring
//! - `sudoku`: the board, a brute-force solver, the human solving techniques,
//!   grading by technique, generation, the puzzle bank and a game in play
//! - `db`: saved games, results and what has been played
//! - `api` + `ffi`: what the Swift app calls

pub mod anagram;
pub mod api;
pub mod blocks;
pub mod db;
pub mod error;
pub mod ffi;
pub mod lab;
pub mod rng;
pub mod sudoku;
