//! Engine for Futz, a collection of time-wasting games.
//!
//! - `sudoku`: the board, a brute-force solver, the human solving techniques,
//!   grading by technique, generation, the puzzle bank and a game in play
//! - `db`: saved games, results and what has been played
//! - `api` + `ffi`: what the Swift app calls

pub mod api;
pub mod db;
pub mod error;
pub mod ffi;
pub mod rng;
pub mod sudoku;
