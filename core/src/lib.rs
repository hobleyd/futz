//! Engine for Futz, a collection of time-wasting games.
//!
//! - `anagram`: the word list, and puzzles of finding every word in some letters
//! - `arrows`: Arrows, sliding arrows off the faces of a cube
//! - `blocks`: Toy Blocks, dropping pieces onto a grid to clear lines
//! - `bus`: Bus Stop, sending buses to stops for queues of people in their colours
//! - `hexes`: Hexes, moving stacks of hexagonal tiles till ten of a colour fly away
//! - `lab`: Mad Lab, sorting reagents into flasks by pouring
//! - `sudoku`: the board, a brute-force solver, the human solving techniques,
//!   grading by technique, generation, the puzzle bank and a game in play
//! - `db`: saved games, results and what has been played
//! - `records`: beating your own best, and by how much
//! - `api` + `ffi`: what the Swift app calls; `jni`: the Android app's way in

pub mod anagram;
pub mod api;
pub mod arrows;
pub mod blocks;
pub mod bus;
pub mod db;
pub mod error;
pub mod ffi;
pub mod hexes;
#[cfg(feature = "jni")]
pub mod jni;
pub mod lab;
pub mod records;
pub mod rng;
pub mod sudoku;
