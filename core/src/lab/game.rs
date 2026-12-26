//! A rack in play: where it started, the pours made (to undo), and the hints
//! asked for. Saved as JSON after every pour.

use super::flasks::{self, complete, solve, solved, useful_pours, Flask, Solve};
use super::{Level, LevelInfo, CAPACITY, SPARES};
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

/// Positions the solver may look at when dealing a rack.
const DEAL_BUDGET: usize = 200_000;
/// Positions the solver may look at for a hint, from each position tried.
const HINT_BUDGET: usize = 100_000;
/// Racks to deal before settling for one the solver couldn't finish.
const DEAL_TRIES: usize = 20;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Pour {
    pub from: usize,
    pub to: usize,
    /// Layers it moved.
    pub count: usize,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    pub level: Level,
    /// The rack as dealt.
    pub start: Vec<Flask>,
    pub flasks: Vec<Flask>,
    /// Pours made, in order (undo takes the last one back).
    pub pours: Vec<Pour>,
    pub hints: u32,
    /// Moves that aren't in `pours`: each hint, each undo, and the pours
    /// undone. Undoing doesn't take a move off the count, it adds one.
    #[serde(default)]
    pub extra_moves: usize,
    pub solved: bool,
    /// The pours the last hint's solution has left, from `plan_at`. While
    /// the player follows it, hints keep to it, so following them can't go
    /// round in circles.
    #[serde(default)]
    pub plan: Vec<(usize, usize)>,
    #[serde(default)]
    pub plan_at: Vec<Flask>,
}

/// What the hint button says.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Hint {
    /// "pour": pour `from` into `to`. "undo": the rack can't be solved from
    /// here; take back `undo` pours. "unknown": the solver gave up.
    pub kind: &'static str,
    pub from: Option<usize>,
    pub to: Option<usize>,
    pub undo: Option<usize>,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub level: LevelInfo,
    /// Each flask's layers, bottom first, as reagent numbers.
    pub flasks: Vec<Flask>,
    pub capacity: usize,
    /// Flasks full of one reagent.
    pub complete: Vec<bool>,
    /// Pours, undos and hints, since the rack was dealt or restarted.
    pub moves: usize,
    pub hints: u32,
    pub can_undo: bool,
    pub solved: bool,
    /// No pour left that could help: undo or restart.
    pub stuck: bool,
}

impl Game {
    /// A new rack for `level`, one the solver can finish if it finds one.
    pub fn deal(id: String, level: Level, rng: &mut Rng) -> Game {
        let mut rack = flasks::deal(level.colours(), SPARES, rng);
        for _ in 0..DEAL_TRIES {
            if matches!(solve(&rack, DEAL_BUDGET), Solve::Solved(_)) {
                break;
            }
            rack = flasks::deal(level.colours(), SPARES, rng);
        }
        Game::from_rack(id, level, rack)
    }

    pub fn from_rack(id: String, level: Level, rack: Vec<Flask>) -> Game {
        Game {
            id,
            level,
            start: rack.clone(),
            flasks: rack,
            pours: Vec::new(),
            hints: 0,
            extra_moves: 0,
            solved: false,
            plan: Vec::new(),
            plan_at: Vec::new(),
        }
    }

    /// The rack as dealt, as text (what the results and dealt lists keep).
    pub fn puzzle(&self) -> String {
        flasks::encode(&self.start)
    }

    /// Pours `from` into `to`. Returns the layers moved: 0 if they can't
    /// be poured (an empty or sealed flask, a full one, another reagent on top).
    pub fn pour(&mut self, from: usize, to: usize) -> Result<usize> {
        if from >= self.flasks.len() || to >= self.flasks.len() {
            return Err(Error::new("There's no flask there."));
        }
        if self.solved {
            return Ok(0);
        }
        let on_plan = self.plan.first() == Some(&(from, to)) && self.plan_at == self.flasks;
        let count = flasks::pour(&mut self.flasks, from, to);
        if count > 0 {
            self.pours.push(Pour { from, to, count });
            self.solved = solved(&self.flasks);
            if on_plan {
                self.plan.remove(0);
                self.plan_at = self.flasks.clone();
            } else {
                self.plan.clear();
            }
        }
        Ok(count)
    }

    /// Every pour, undo and hint counts as a move.
    pub fn moves(&self) -> usize {
        self.pours.len() + self.extra_moves
    }

    fn count_hint(&mut self) {
        self.hints += 1;
        self.extra_moves += 1;
    }

    /// Takes the last pour back. That's another move, and the pour still counts.
    pub fn undo(&mut self) -> bool {
        if self.solved {
            return false;
        }
        let Some(p) = self.pours.pop() else { return false };
        flasks::move_layers(&mut self.flasks, p.to, p.from, p.count);
        self.extra_moves += 2;
        true
    }

    pub fn restart(&mut self) {
        if !self.solved {
            self.flasks = self.start.clone();
            self.pours.clear();
            self.extra_moves = 0;
        }
    }

    /// The next pour towards a solution; or, if there's none from here, how
    /// many pours to take back to where there is. Counts as a hint, and a
    /// move, unless the solver gave up.
    pub fn hint(&mut self) -> Hint {
        let none = Hint { kind: "unknown", from: None, to: None, undo: None };
        if self.solved {
            return none;
        }
        if let Some(&(from, to)) = self.plan.first().filter(|_| self.plan_at == self.flasks) {
            self.count_hint();
            return Hint { kind: "pour", from: Some(from), to: Some(to), undo: None };
        }
        let mut rack = self.flasks.clone();
        let mut back = 0;
        let hint = loop {
            match solve(&rack, HINT_BUDGET) {
                Solve::Solved(path) if back == 0 => match path.first() {
                    Some(&(from, to)) => {
                        self.plan = path;
                        self.plan_at = self.flasks.clone();
                        break Hint { kind: "pour", from: Some(from), to: Some(to), undo: None };
                    }
                    None => break none,
                },
                Solve::Solved(_) => break Hint { kind: "undo", from: None, to: None, undo: Some(back) },
                Solve::GaveUp => break none,
                Solve::Impossible => {
                    let Some(p) = self.pours.iter().rev().nth(back) else { break none };
                    flasks::move_layers(&mut rack, p.to, p.from, p.count);
                    back += 1;
                }
            }
        };
        if hint.kind != "unknown" {
            self.count_hint();
        }
        hint
    }

    pub fn view(&self) -> GameView {
        GameView {
            id: self.id.clone(),
            level: self.level.info(),
            flasks: self.flasks.clone(),
            capacity: CAPACITY,
            complete: self.flasks.iter().map(|f| complete(f)).collect(),
            moves: self.moves(),
            hints: self.hints,
            can_undo: !self.solved && !self.pours.is_empty(),
            solved: self.solved,
            stuck: !self.solved && useful_pours(&self.flasks).is_empty(),
        }
    }
}
