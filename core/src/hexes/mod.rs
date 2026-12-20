//! Hexes: stacks of coloured hexagonal tiles on a honeycomb board. Move the
//! top run of a stack to an empty cell, and the same colour on top of every
//! stack touching that cell piles on. Ten or more of one colour, and nothing
//! else, flies away. Empty the board.
//!
//! - `board`: the honeycomb, the rule of a move, dealing a board
//! - `game`: a board in play: the moves made, undo, the score

pub mod board;
pub mod game;

#[cfg(test)]
mod tests;

use serde::Serialize;

/// Tiles of one colour, and nothing else, that fly away.
pub const CLEAR_AT: usize = 10;

/// How hard a board is: how many colours, how big, how crowded.
#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Level {
    Novice,
    HedgeWitch,
    Enchanter,
    Sorcerer,
    Archmage,
}

#[derive(Debug, Clone, Serialize)]
pub struct LevelInfo {
    pub id: &'static str,
    pub name: &'static str,
    pub blurb: &'static str,
    pub colours: usize,
    /// Cells from the centre to the edge (2: 19 cells, 3: 37).
    pub radius: usize,
    /// Stacks dealt.
    pub stacks: usize,
    /// The longest run of one colour dealt.
    pub longest_run: usize,
}

impl Level {
    pub const ALL: [Level; 5] = [Level::Novice, Level::HedgeWitch, Level::Enchanter, Level::Sorcerer, Level::Archmage];

    pub fn id(self) -> &'static str {
        match self {
            Level::Novice => "novice",
            Level::HedgeWitch => "hedge_witch",
            Level::Enchanter => "enchanter",
            Level::Sorcerer => "sorcerer",
            Level::Archmage => "archmage",
        }
    }

    pub fn from_id(id: &str) -> Option<Level> {
        Level::ALL.into_iter().find(|l| l.id() == id)
    }

    pub fn name(self) -> &'static str {
        match self {
            Level::Novice => "Novice",
            Level::HedgeWitch => "Hedge Witch",
            Level::Enchanter => "Enchanter",
            Level::Sorcerer => "Sorcerer",
            Level::Archmage => "Archmage",
        }
    }

    pub fn blurb(self) -> &'static str {
        match self {
            Level::Novice => "Four colours and room to spare. A gentle charm.",
            Level::HedgeWitch => "Six colours on a crowded little board.",
            Level::Enchanter => "Eight colours, scattered across the big board.",
            Level::Sorcerer => "Ten colours, and barely room to cast.",
            Level::Archmage => "Ten colours, every tile on its own.",
        }
    }

    pub fn colours(self) -> usize {
        match self {
            Level::Novice => 4,
            Level::HedgeWitch => 6,
            Level::Enchanter => 8,
            Level::Sorcerer | Level::Archmage => 10,
        }
    }

    pub fn radius(self) -> usize {
        match self {
            Level::Novice | Level::HedgeWitch => 2,
            _ => 3,
        }
    }

    pub fn stacks(self) -> usize {
        match self {
            Level::Novice => 13,
            Level::HedgeWitch => 16,
            Level::Enchanter => 28,
            Level::Sorcerer => 32,
            Level::Archmage => 33,
        }
    }

    /// The longest run of one colour dealt: shorter runs scatter each
    /// colour across more stacks.
    pub fn longest_run(self) -> usize {
        match self {
            Level::Novice => 3,
            Level::HedgeWitch | Level::Enchanter | Level::Sorcerer => 2,
            Level::Archmage => 1,
        }
    }

    pub fn info(self) -> LevelInfo {
        LevelInfo {
            id: self.id(),
            name: self.name(),
            blurb: self.blurb(),
            colours: self.colours(),
            radius: self.radius(),
            stacks: self.stacks(),
            longest_run: self.longest_run(),
        }
    }
}
