//! Mad Lab: sort the reagents. Flasks hold layers of coloured liquid; pour
//! from one to another until each flask holds one colour (or nothing).
//!
//! - `flasks`: the rule of a pour, dealing a rack, and a solver (for hints,
//!   and to deal only racks that can be solved)
//! - `game`: a rack in play: the pours made, undo, hints

pub mod flasks;
pub mod game;

#[cfg(test)]
mod tests;

use serde::Serialize;

/// Layers a flask holds.
pub const CAPACITY: usize = 4;
/// Empty flasks dealt with every rack.
pub const SPARES: usize = 2;

/// How hard a rack is: how many reagents (colours) it has.
#[derive(Debug, Clone, Copy, PartialEq, Eq, serde::Serialize, serde::Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Level {
    Apprentice,
    Assistant,
    Chemist,
    Alchemist,
    MadScientist,
    EvilGenius,
}

#[derive(Debug, Clone, Serialize)]
pub struct LevelInfo {
    pub id: &'static str,
    pub name: &'static str,
    pub blurb: &'static str,
    pub colours: usize,
    pub flasks: usize,
}

impl Level {
    pub const ALL: [Level; 6] =
        [Level::Apprentice, Level::Assistant, Level::Chemist, Level::Alchemist, Level::MadScientist, Level::EvilGenius];

    pub fn id(self) -> &'static str {
        match self {
            Level::Apprentice => "apprentice",
            Level::Assistant => "assistant",
            Level::Chemist => "chemist",
            Level::Alchemist => "alchemist",
            Level::MadScientist => "mad_scientist",
            Level::EvilGenius => "evil_genius",
        }
    }

    pub fn from_id(id: &str) -> Option<Level> {
        Level::ALL.into_iter().find(|l| l.id() == id)
    }

    pub fn name(self) -> &'static str {
        match self {
            Level::Apprentice => "Apprentice",
            Level::Assistant => "Lab Assistant",
            Level::Chemist => "Chemist",
            Level::Alchemist => "Alchemist",
            Level::MadScientist => "Mad Scientist",
            Level::EvilGenius => "Evil Genius",
        }
    }

    pub fn blurb(self) -> &'static str {
        match self {
            Level::Apprentice => "Four reagents. Mind the fumes.",
            Level::Assistant => "Six reagents. Fetch more flasks, Igor.",
            Level::Chemist => "Eight reagents and a steady hand.",
            Level::Alchemist => "Ten reagents. Lead into gold, eventually.",
            Level::MadScientist => "Twelve reagents. They called you mad.",
            Level::EvilGenius => "Fourteen reagents. World domination awaits.",
        }
    }

    pub fn colours(self) -> usize {
        match self {
            Level::Apprentice => 4,
            Level::Assistant => 6,
            Level::Chemist => 8,
            Level::Alchemist => 10,
            Level::MadScientist => 12,
            Level::EvilGenius => 14,
        }
    }

    pub fn info(self) -> LevelInfo {
        LevelInfo {
            id: self.id(),
            name: self.name(),
            blurb: self.blurb(),
            colours: self.colours(),
            flasks: self.colours() + SPARES,
        }
    }
}
