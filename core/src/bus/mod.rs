//! Bus Stop: two queues of people in coloured outfits, and a depot of buses
//! in the same colours. Send a bus to a stop and whoever's at the front of a
//! queue in its colour gets on; a full bus leaves and frees its stop. When
//! every bus has left, the next level starts. The game's over when every stop
//! has a bus at it and none is the colour of either person at the front.
//!
//! - `yard`: the queues, the depot and the stops, and the rule for boarding
//! - `deal`: how hard each level is, dealing one, and checking it can be done
//! - `game`: a game in play, level after level

use serde::{Deserialize, Serialize};

pub mod deal;
pub mod game;
pub mod yard;

#[cfg(test)]
mod tests;

/// Queues of people.
pub const QUEUES: usize = 2;
/// Stops a bus can wait at.
pub const STOPS: usize = 3;
/// Seats on a bus: it leaves when they're full.
pub const SEATS: u8 = 4;
/// Colours there are.
pub const COLOURS: usize = 8;
/// The most buses parked one behind another in a lane of the depot.
pub const LANE_DEPTH: usize = 4;

/// Where a game starts. It goes up a level at a time from there, so these
/// only choose how much of the easy going to skip.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Default, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Start {
    #[default]
    Learner,
    Village,
    CrossTown,
    RushHour,
    LastBus,
}

#[derive(Debug, Clone, Serialize)]
pub struct StartInfo {
    pub id: &'static str,
    pub name: &'static str,
    pub blurb: &'static str,
    /// The first level.
    pub level: u32,
    pub colours: usize,
    pub buses: usize,
}

impl Start {
    pub const ALL: [Start; 5] = [Start::Learner, Start::Village, Start::CrossTown, Start::RushHour, Start::LastBus];

    pub fn id(self) -> &'static str {
        match self {
            Start::Learner => "learner",
            Start::Village => "village",
            Start::CrossTown => "cross_town",
            Start::RushHour => "rush_hour",
            Start::LastBus => "last_bus",
        }
    }

    pub fn from_id(id: &str) -> Option<Start> {
        Start::ALL.into_iter().find(|s| s.id() == id)
    }

    pub fn level(self) -> u32 {
        match self {
            Start::Learner => 1,
            Start::Village => 5,
            Start::CrossTown => 9,
            Start::RushHour => 13,
            Start::LastBus => 17,
        }
    }

    pub fn info(self) -> StartInfo {
        let (name, blurb) = match self {
            Start::Learner => ("Learner Driver", "A quiet road and plenty of room at the stops."),
            Start::Village => ("Village Run", "Enough colours to need a look down the queue."),
            Start::CrossTown => ("Cross Town", "A fuller depot, and the bus you want is behind another."),
            Start::RushHour => ("Rush Hour", "Every colour there is. Plan a few buses ahead."),
            Start::LastBus => ("Last Bus Home", "A packed depot, and as hard as it gets."),
        };
        let plan = deal::plan(self.level());
        StartInfo { id: self.id(), name, blurb, level: self.level(), colours: plan.colours, buses: plan.buses }
    }
}
