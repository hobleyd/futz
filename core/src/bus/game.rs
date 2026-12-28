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
    /// The yard before each bus sent this level, in order (undo goes back to
    /// the last). A new level starts it afresh.
    #[serde(default)]
    pub history: Vec<Yard>,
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
    pub can_undo: bool,
    pub over: bool,
}

impl Game {
    pub fn new(id: String, start: Start, rng: &mut Rng) -> Game {
        Game { id, start, level: start.level(), yard: deal(start.level(), rng), history: Vec::new(), carried: 0, over: false }
    }

    /// Sends bus `id` to a stop, and deals the next level if it was the
    /// last thing this one needed.
    pub fn send(&mut self, id: usize, rng: &mut Rng) -> Sent {
        if self.over {
            return Sent::default();
        }
        let before = self.yard.clone();
        let steps = self.yard.send(id);
        if !steps.is_empty() {
            self.history.push(before);
        }
        self.carried += steps.iter().filter(|s| matches!(s, Step::Boarded { .. })).count() as u32;
        let cleared = self.yard.done();
        if cleared {
            self.level += 1;
            self.yard = deal(self.level, rng);
            self.history.clear();
        }
        self.over = self.yard.stuck();
        Sent { steps, cleared }
    }

    /// Takes back the last bus sent, and everyone who boarded because of it.
    /// Only within a level, and not once the game's over.
    pub fn undo(&mut self) -> bool {
        if self.over {
            return false;
        }
        let Some(before) = self.history.pop() else { return false };
        self.carried -= (self.yard.boarded() - before.boarded()) as u32;
        self.yard = before;
        true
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
            can_undo: !self.over && !self.history.is_empty(),
            over: self.over,
        }
    }
}
