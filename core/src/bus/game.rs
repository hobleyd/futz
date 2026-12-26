//! A game in play: the level, how it stands, and how many have been carried.
//! Saved as JSON after every bus.

use super::deal::deal;
use super::yard::{Bus, Step, Yard};
use super::{Start, StartInfo, SEATS};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    /// Where it began. (Games saved before there was a choice began at level 1.)
    #[serde(default)]
    pub start: Start,
    /// From 1.
    pub level: u32,
    pub yard: Yard,
    /// People who've boarded, over the whole game.
    pub carried: u32,
    pub over: bool,
}

/// What sending a bus did.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct Sent {
    /// In order; empty if the bus couldn't go.
    pub steps: Vec<Step>,
    /// It finished the level, and the game's now at the start of the next.
    pub cleared: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct QueueView {
    /// The colours still queueing, front first.
    pub people: Vec<u8>,
    /// How many have boarded from this queue this level.
    pub gone: usize,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub start: StartInfo,
    pub level: u32,
    pub seats: u8,
    pub queues: Vec<QueueView>,
    pub lanes: Vec<Vec<Bus>>,
    pub stops: Vec<Option<Bus>>,
    pub carried: u32,
    pub over: bool,
}

impl Game {
    pub fn new(id: String, start: Start, rng: &mut Rng) -> Game {
        Game { id, start, level: start.level(), yard: deal(start.level(), rng), carried: 0, over: false }
    }

    /// Sends bus `id` to a stop, and deals the next level if it was the
    /// last thing this one needed.
    pub fn send(&mut self, id: usize, rng: &mut Rng) -> Sent {
        if self.over {
            return Sent::default();
        }
        let steps = self.yard.send(id);
        self.carried += steps.iter().filter(|s| matches!(s, Step::Boarded { .. })).count() as u32;
        let cleared = self.yard.done();
        if cleared {
            self.level += 1;
            self.yard = deal(self.level, rng);
        }
        self.over = self.yard.stuck();
        Sent { steps, cleared }
    }

    pub fn view(&self) -> GameView {
        GameView {
            id: self.id.clone(),
            start: self.start.info(),
            level: self.level,
            seats: SEATS,
            queues: self.yard.queues.iter().map(|q| QueueView { people: q.people[q.gone..].to_vec(), gone: q.gone }).collect(),
            lanes: self.yard.lanes.clone(),
            stops: self.yard.stops.clone(),
            carried: self.carried,
            over: self.over,
        }
    }
}
