//! A cube in play: its arrows, which have gone, and the misses. Saved as JSON
//! after every tap.

use super::cube::{self, Cell, Dir};
use super::{Level, LevelInfo, INKS};
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
#[serde(from = "SavedArrow")]
pub struct Arrow {
    /// Its squares, head first.
    pub cells: Vec<Cell>,
    pub gone: bool,
}

/// An arrow as saved. In 0.6.0 each kept to one face, so its squares were
/// (row, column) and the face was on its own.
#[derive(Deserialize)]
struct SavedArrow {
    #[serde(default)]
    face: usize,
    cells: Vec<Vec<usize>>,
    gone: bool,
}

impl From<SavedArrow> for Arrow {
    fn from(saved: SavedArrow) -> Arrow {
        let cell = |c: &Vec<usize>| match c[..] {
            [face, row, col] => (face, row, col),
            [row, col] => (saved.face, row, col),
            _ => (0, 0, 0),
        };
        Arrow { cells: saved.cells.iter().map(cell).collect(), gone: saved.gone }
    }
}

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    pub level: Level,
    pub arrows: Vec<Arrow>,
    /// Taps on an arrow that hit another.
    pub misses: u32,
    /// Seconds played. None for a cube saved before there was a clock: part of it
    /// went untimed, so it can't set a best.
    #[serde(default)]
    pub elapsed: Option<f64>,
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
    pub cells: Vec<Cell>,
    /// The way it points, on the face its head's on.
    pub heading: Dir,
    /// Its colour, which only tells it from its neighbours. It keeps it as
    /// others go.
    pub ink: usize,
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
    pub elapsed: Option<f64>,
    pub solved: bool,
}

impl Game {
    pub fn deal(id: String, level: Level, rng: &mut Rng) -> Game {
        let mut arrows = cube::cover(level.size(), level.longest(), rng);
        // They're laid in an order that gives the answer away.
        rng.shuffle(&mut arrows);
        let arrows = arrows.into_iter().map(|cells| Arrow { cells, gone: false }).collect();
        Game { id, level, arrows, misses: 0, elapsed: Some(0.0) }
    }

    /// The cube as dealt, as text (what the results keep). Rows and columns are
    /// in hex, so they're one character each up to 16 squares a side.
    pub fn puzzle(&self) -> String {
        let arrow = |a: &Arrow| a.cells.iter().map(|(f, r, c)| format!("{f}{r:x}{c:x}")).collect::<Vec<_>>().join("-");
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
        for cell in cube::way_out(&arrow.cells, self.level.size()) {
            hit = self.arrows.iter().position(|a| !a.gone && a.cells.contains(&cell));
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
        self.elapsed = Some(0.0);
    }

    pub fn view(&self) -> GameView {
        let all: Vec<_> = self.arrows.iter().map(|a| &a.cells).collect();
        let inks = cube::inks(&all, self.level.size(), INKS);
        let left = self.arrows.iter().enumerate().filter(|(_, a)| !a.gone);
        GameView {
            id: self.id.clone(),
            level: self.level.info(),
            arrows: left.map(|(id, a)| ArrowView { id, cells: a.cells.clone(), heading: cube::heading(&a.cells, self.level.size()), ink: inks[id] }).collect(),
            total: self.arrows.len(),
            misses: self.misses,
            elapsed: self.elapsed,
            solved: self.solved(),
        }
    }
}
