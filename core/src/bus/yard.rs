//! A level part-way through: who's queueing, which buses are where, and what
//! happens when one's sent to a stop.

use super::{SEATS, STOPS};
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Bus {
    /// Unique within the level.
    pub id: usize,
    pub colour: u8,
    pub aboard: u8,
}

#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Queue {
    /// The colour each person's wearing, front first, including those gone.
    pub people: Vec<u8>,
    /// How many have boarded.
    pub gone: usize,
}

impl Queue {
    pub fn front(&self) -> Option<u8> {
        self.people.get(self.gone).copied()
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Hash, Serialize, Deserialize)]
pub struct Yard {
    pub queues: Vec<Queue>,
    /// The depot: buses one behind another in each lane, front first. Only
    /// the front one can leave.
    pub lanes: Vec<Vec<Bus>>,
    pub stops: Vec<Option<Bus>>,
    /// The free stops a bus has left, longest ago first. (A free stop that
    /// isn't here hasn't been used.)
    #[serde(default)]
    pub vacated: Vec<usize>,
}

/// One thing that happened after a bus was sent, in order, for the app to
/// play out.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(tag = "kind", rename_all = "snake_case")]
pub enum Step {
    /// The front bus of `lane` drove to `stop`.
    Sent { bus: usize, lane: usize, stop: usize },
    /// The front person of `queue` got on the bus at `stop`.
    Boarded { bus: usize, queue: usize, stop: usize },
    /// The bus at `stop` was full, and left.
    Left { bus: usize, stop: usize },
}

impl Yard {
    pub fn new(queues: Vec<Vec<u8>>, lanes: Vec<Vec<Bus>>) -> Yard {
        Yard {
            queues: queues.into_iter().map(|people| Queue { people, gone: 0 }).collect(),
            lanes,
            stops: vec![None; STOPS],
            vacated: Vec::new(),
        }
    }

    /// Sends bus `id` to a free stop (see `free_stop`), then lets people board until
    /// nobody at the front can. Does nothing (no steps) if the bus isn't at
    /// the front of its lane or every stop's taken.
    pub fn send(&mut self, id: usize) -> Vec<Step> {
        let Some(lane) = self.lanes.iter().position(|l| l.first().is_some_and(|b| b.id == id)) else { return Vec::new() };
        let Some(stop) = self.free_stop() else { return Vec::new() };
        self.vacated.retain(|&s| s != stop);
        self.stops[stop] = Some(self.lanes[lane].remove(0));
        let mut steps = vec![Step::Sent { bus: id, lane, stop }];
        self.board(&mut steps);
        steps
    }

    /// The free stop that's been empty longest, starting with any not used
    /// yet. The app is still showing the last few buses load and leave when
    /// the next is sent; they leave in this order there too, so if any free
    /// stop looks empty, this one does, and the bus needn't wait for it.
    fn free_stop(&self) -> Option<usize> {
        (0..self.stops.len())
            .filter(|&s| self.stops[s].is_none())
            .min_by_key(|s| self.vacated.iter().position(|v| v == s))
    }

    /// The same position whichever stop each bus is at, which makes no
    /// difference to how it can be played.
    pub(crate) fn position(&self) -> Yard {
        let mut yard = self.clone();
        yard.stops.sort_by_key(|s| s.as_ref().map(|b| b.id));
        yard.vacated.clear();
        yard
    }

    /// The queues take turns, a person at a time, till neither can go.
    fn board(&mut self, steps: &mut Vec<Step>) {
        loop {
            let mut moved = false;
            for queue in 0..self.queues.len() {
                let Some(stop) = self.queues[queue].front().and_then(|c| self.stop_for(c)) else { continue };
                let Some(bus) = self.stops[stop].as_mut() else { continue };
                moved = true;
                self.queues[queue].gone += 1;
                bus.aboard += 1;
                let id = bus.id;
                steps.push(Step::Boarded { bus: id, queue, stop });
                if bus.aboard >= SEATS {
                    self.stops[stop] = None;
                    self.vacated.push(stop);
                    steps.push(Step::Left { bus: id, stop });
                }
            }
            if !moved {
                return;
            }
        }
    }

    /// The stop whose bus takes someone in `colour`: the fullest, if there
    /// are two, since it'll leave soonest.
    fn stop_for(&self, colour: u8) -> Option<usize> {
        let mut best: Option<(u8, usize)> = None;
        for (i, bus) in self.stops.iter().enumerate() {
            if let Some(bus) = bus.as_ref().filter(|b| b.colour == colour) {
                if best.is_none_or(|(aboard, _)| bus.aboard > aboard) {
                    best = Some((bus.aboard, i));
                }
            }
        }
        best.map(|(_, i)| i)
    }

    /// People who've boarded, this level.
    pub fn boarded(&self) -> usize {
        self.queues.iter().map(|q| q.gone).sum()
    }

    /// Every bus has left.
    pub fn done(&self) -> bool {
        self.buses_left() == 0
    }

    pub fn buses_left(&self) -> usize {
        self.lanes.iter().map(Vec::len).sum::<usize>() + self.stops.iter().flatten().count()
    }

    /// Every stop's taken, by buses of the wrong colour for both queues.
    /// (Boarding has already happened, so anyone who could go has gone.)
    /// With a stop free there's always a bus to send to it: a level has a
    /// seat for each person, so if every bus were out, the front would match.
    pub fn stuck(&self) -> bool {
        self.stops.iter().all(Option::is_some)
            && !self.queues.iter().filter_map(Queue::front).any(|c| self.stop_for(c).is_some())
    }
}
