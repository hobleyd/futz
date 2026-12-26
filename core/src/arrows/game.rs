//! A cube in play: its arrows, which have gone, and the misses. Saved as JSON
//! after every tap.

use super::face::{self, Cell};
use super::{Level, LevelInfo, FACES};
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Arrow {
    pub face: usize,
    /// Its squares, head first.
    pub cells: Vec<Cell>,
    pub gone: bool,
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    pub level: Level,
    pub arrows: Vec<Arrow>,
    /// Taps on an arrow that hit another.
    pub misses: u32,
}

/// What a tap did.
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Slide {
    pub arrow: usize,
    /// Empty squares its head crossed.
    pub clear: usize,
    /// The arrow it hit, if it didn't get to the edge.
    pub hit: Option<usize>,
}

#[derive(Debug, Clone, Serialize)]
pub struct ArrowView {
    pub id: usize,
    pub face: usize,
    pub cells: Vec<Cell>,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub level: LevelInfo,
    /// The arrows still on the cube.
    pub arrows: Vec<ArrowView>,
    /// How many there were.
    pub total: usize,
    pub misses: u32,
    pub solved: bool,
}

impl Game {
    pub fn deal(id: String, level: Level, rng: &mut Rng) -> Game {
        let arrows = (0..FACES)
            .flat_map(|face| {
                let mut arrows = face::cover(level.size(), level.longest(), rng);
                // They're laid in an order that gives the answer away.
                rng.shuffle(&mut arrows);
                arrows.into_iter().map(move |cells| Arrow { face, cells, gone: false })
            })
            .collect();
        Game { id, level, arrows, misses: 0 }
    }

    /// The cube as dealt, as text (what the results keep).
    pub fn puzzle(&self) -> String {
        let arrow = |a: &Arrow| {
            let cells: String = a.cells.iter().map(|(r, c)| format!("{r}{c}")).collect();
            format!("{}:{cells}", a.face)
        };
        self.arrows.iter().map(arrow).collect::<Vec<_>>().join(" ")
    }

    pub fn solved(&self) -> bool {
        self.arrows.iter().all(|a| a.gone)
    }

    /// Slides an arrow the way it points: off the cube, or into another
    /// (which is a miss, and leaves it where it was).
    pub fn tap(&mut self, id: usize) -> Result<Slide> {
        let arrow = self.arrows.get(id).filter(|a| !a.gone).ok_or_else(|| Error::new("There's no arrow there."))?;
        let mut clear = 0;
        let mut hit = None;
        for cell in face::way_out(&arrow.cells, self.level.size()) {
            hit = self.arrows.iter().position(|a| !a.gone && a.face == arrow.face && a.cells.contains(&cell));
            if hit.is_some() {
                break;
            }
            clear += 1;
        }
        if hit.is_some() {
            self.misses += 1;
        } else {
            self.arrows[id].gone = true;
        }
        Ok(Slide { arrow: id, clear, hit })
    }

    pub fn restart(&mut self) {
        self.arrows.iter_mut().for_each(|a| a.gone = false);
        self.misses = 0;
    }

    pub fn view(&self) -> GameView {
        let left = self.arrows.iter().enumerate().filter(|(_, a)| !a.gone);
        GameView {
            id: self.id.clone(),
            level: self.level.info(),
            arrows: left.map(|(id, a)| ArrowView { id, face: a.face, cells: a.cells.clone() }).collect(),
            total: self.arrows.len(),
            misses: self.misses,
            solved: self.solved(),
        }
    }
}
