//! Arrows: a cube covered in arrows, which bend round its edges from face to
//! face. Tap one and it slides the way its head points; if nothing's in the
//! way, its head reaches the edge of the face it's on and it's gone. If
//! another arrow's in the way it hits that, comes back, and counts as a miss.
//! Clear the cube.
//!
//! - `cube`: how the faces join, what's in an arrow's way, covering a cube
//! - `game`: a cube in play

pub mod cube;
pub mod game;

#[cfg(test)]
mod tests;

use serde::Serialize;

pub const FACES: usize = 6;
/// Colours the app draws arrows in.
pub const INKS: usize = 6;

/// How hard a cube is: the size of its faces, and how long its arrows get.
#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Level {
    Doodler,
    Draughter,
    Architect,
    Surveyor,
    Cartographer,
}

#[derive(Debug, Clone, Serialize)]
pub struct LevelInfo {
    pub id: &'static str,
    pub name: &'static str,
    pub blurb: &'static str,
    /// Squares along each edge of a face.
    pub size: usize,
}

impl Level {
    pub const ALL: [Level; 5] = [Level::Doodler, Level::Draughter, Level::Architect, Level::Surveyor, Level::Cartographer];

    pub fn id(self) -> &'static str {
        match self {
            Level::Doodler => "doodler",
            Level::Draughter => "draughter",
            Level::Architect => "architect",
            Level::Surveyor => "surveyor",
            Level::Cartographer => "cartographer",
        }
    }

    pub fn from_id(id: &str) -> Option<Level> {
        Level::ALL.into_iter().find(|l| l.id() == id)
    }

    pub fn name(self) -> &'static str {
        match self {
            Level::Doodler => "Doodler",
            Level::Draughter => "Draughter",
            Level::Architect => "Architect",
            Level::Surveyor => "Surveyor",
            Level::Cartographer => "Cartographer",
        }
    }

    pub fn blurb(self) -> &'static str {
        match self {
            Level::Doodler => "A few arrows a side, on the back of an envelope.",
            Level::Draughter => "Six squares a side, and the arrows start to bend.",
            Level::Architect => "Eight squares a side, and long arrows wound round the whole cube.",
            Level::Surveyor => "Twelve squares a side. Take a good look round before you start.",
            Level::Cartographer => "Sixteen squares a side, and a whole world of arrows to clear.",
        }
    }

    pub fn size(self) -> usize {
        match self {
            Level::Doodler => 4,
            Level::Draughter => 6,
            Level::Architect => 8,
            Level::Surveyor => 12,
            Level::Cartographer => 16,
        }
    }

    /// The most squares an arrow's dealt with. (Filling the gaps left over
    /// can lengthen a few.)
    pub fn longest(self) -> usize {
        match self {
            Level::Doodler => 3,
            Level::Draughter => 5,
            Level::Architect => 9,
            Level::Surveyor => 14,
            Level::Cartographer => 20,
        }
    }

    pub fn info(self) -> LevelInfo {
        LevelInfo { id: self.id(), name: self.name(), blurb: self.blurb(), size: self.size() }
    }
}
