//! Toy Blocks: drop pieces (the Tetris shapes, and some smaller and longer
//! ones) onto a grid. A full row or column clears; clearing several at once
//! multiplies the points. The game's over when none of the pieces in hand fit
//! anywhere.
//!
//! - `shapes`: the pieces in every orientation
//! - `game`: the board, the pieces in hand, placing one, scoring

pub mod game;
pub mod shapes;

#[cfg(test)]
mod tests;

/// The board is `SIZE` × `SIZE`.
pub const SIZE: usize = 8;
/// Pieces dealt at a time; more come when they've all been placed.
pub const HAND: usize = 3;
/// Points for each block placed.
pub const BLOCK_POINTS: u32 = 1;
/// Points for each row or column cleared, before the multiplier.
pub const LINE_POINTS: u32 = 10;
