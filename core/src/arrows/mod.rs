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
    Tracer,
    Draughter,
    Engineer,
    Architect,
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
    pub const ALL: [Level; 5] = [Level::Doodler, Level::Tracer, Level::Draughter, Level::Engineer, Level::Architect];

    pub fn id(self) -> &'static str {
        match self {
            Level::Doodler => "doodler",
            Level::Tracer => "tracer",
            Level::Draughter => "draughter",
            Level::Engineer => "engineer",
            Level::Architect => "architect",
        }
    }

    pub fn from_id(id: &str) -> Option<Level> {
        Level::ALL.into_iter().find(|l| l.id() == id)
    }

    pub fn name(self) -> &'static str {
        match self {
            Level::Doodler => "Doodler",
            Level::Tracer => "Tracer",
            Level::Draughter => "Draughter",
            Level::Engineer => "Engineer",
            Level::Architect => "Architect",
        }
    }

    pub fn blurb(self) -> &'static str {
        match self {
            Level::Doodler => "A few arrows a side, on the back of an envelope.",
            Level::Tracer => "Five squares a side. Stay inside the lines.",
            Level::Draughter => "Six squares a side, and the arrows start to bend.",
            Level::Engineer => "Seven squares a side. Measure twice, tap once.",
            Level::Architect => "Eight squares a side, and long arrows wound round the whole cube.",
        }
    }

    pub fn size(self) -> usize {
        match self {
            Level::Doodler => 4,
            Level::Tracer => 5,
            Level::Draughter => 6,
            Level::Engineer => 7,
            Level::Architect => 8,
        }
    }

    /// The most squares an arrow's dealt with. (Filling the gaps left over
    /// can lengthen a few.)
    pub fn longest(self) -> usize {
        match self {
            Level::Doodler => 3,
            Level::Tracer => 4,
            Level::Draughter => 5,
            Level::Engineer => 7,
            Level::Architect => 9,
        }
    }

    pub fn info(self) -> LevelInfo {
        LevelInfo { id: self.id(), name: self.name(), blurb: self.blurb(), size: self.size() }
    }
}
