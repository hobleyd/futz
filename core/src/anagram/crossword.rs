//! Laying a puzzle's words out as a crossword: the longest word across, then
//! as many of the rest as fit in the space the page has, longest first.
//!
//! Words only meet where they cross. A letter a word adds can't touch another
//! word's side by side (that would spell something that isn't a word), and a
//! word can't run on into another in its own direction.

use crate::rng::Rng;
use serde::{Deserialize, Serialize};
use std::collections::BTreeMap;

/// The most cells the grid can be across and down.
#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
pub struct Limits {
    pub cols: usize,
    pub rows: usize,
}

impl Default for Limits {
    /// About what an iPhone has room for above the wheel.
    fn default() -> Limits {
        Limits { cols: 14, rows: 10 }
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Placement {
    pub word: String,
    /// The first letter's cell, from the top left.
    pub row: usize,
    pub col: usize,
    pub across: bool,
}

impl Placement {
    /// Each letter's (row, col).
    pub fn cells(&self) -> impl Iterator<Item = (usize, usize)> + '_ {
        let (dr, dc) = if self.across { (0, 1) } else { (1, 0) };
        (0..self.word.len()).map(move |k| (self.row + dr * k, self.col + dc * k))
    }
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize)]
pub struct Crossword {
    pub rows: usize,
    pub cols: usize,
    /// In the order they were laid.
    pub placements: Vec<Placement>,
}

impl Crossword {
    pub fn contains(&self, word: &str) -> bool {
        self.placements.iter().any(|p| p.word == word)
    }

    /// The letters placed, by number of letters, then words.
    fn size(&self) -> (usize, usize) {
        (self.placements.iter().map(|p| p.word.len()).sum(), self.placements.len())
    }
}

/// Roughly how many letter-by-letter checks to spend on extra attempts.
const BUDGET: usize = 30_000;
const MAX_TRIES: usize = 24;

/// The best of several layouts of `words`: the most letters in the grid, then
/// the most words. The first word across is a longest one. A grid is never
/// narrower than that word, whatever `limits` says.
pub fn lay_out(words: &[String], limits: Limits, rng: &mut Rng) -> Crossword {
    let longest = words.iter().map(String::len).max().unwrap_or(0);
    let limits = Limits { cols: limits.cols.max(longest), rows: limits.rows.max(1) };
    let tries = (BUDGET / words.len().max(1)).clamp(2, MAX_TRIES);
    let mut best = Crossword::default();
    for attempt in 0..tries {
        let grid = attempt_layout(words, limits, attempt, rng);
        if grid.size() > best.size() {
            best = grid;
        }
    }
    best
}

/// The letter in a cell, and whether a word runs through it across and down.
#[derive(Clone, Copy)]
struct Cell {
    letter: u8,
    across: bool,
    down: bool,
}

struct Board {
    cells: BTreeMap<(i32, i32), Cell>,
    /// (min row, min col, max row, max col) of the letters so far.
    bounds: Option<(i32, i32, i32, i32)>,
    placed: Vec<(String, i32, i32, bool)>,
}

impl Board {
    fn empty(&self, r: i32, c: i32) -> bool {
        !self.cells.contains_key(&(r, c))
    }

    /// How many letters `word` would share with the grid if laid at (r, c),
    /// or `None` if it can't go there.
    fn fits(&self, word: &[u8], r: i32, c: i32, across: bool, limits: Limits) -> Option<usize> {
        let (dr, dc) = if across { (0, 1) } else { (1, 0) };
        let n = word.len() as i32;
        if !self.empty(r - dr, c - dc) || !self.empty(r + dr * n, c + dc * n) {
            return None;
        }
        let (r0, c0, r1, c1) = self.bounds.unwrap_or((r, c, r, c));
        let (r0, c0) = (r0.min(r), c0.min(c));
        let (r1, c1) = (r1.max(r + dr * (n - 1)), c1.max(c + dc * (n - 1)));
        if (r1 - r0 + 1) as usize > limits.rows || (c1 - c0 + 1) as usize > limits.cols {
            return None;
        }
        let mut shared = 0;
        for (k, &ch) in word.iter().enumerate() {
            let (rr, cc) = (r + dr * k as i32, c + dc * k as i32);
            match self.cells.get(&(rr, cc)) {
                Some(cell) => {
                    let taken = if across { cell.across } else { cell.down };
                    if cell.letter != ch || taken {
                        return None;
                    }
                    shared += 1;
                }
                None => {
                    // A new letter mustn't sit beside another word's.
                    if !self.empty(rr - dc, cc - dr) || !self.empty(rr + dc, cc + dr) {
                        return None;
                    }
                }
            }
        }
        (self.placed.is_empty() || (shared > 0 && shared < word.len())).then_some(shared)
    }

    fn place(&mut self, word: &str, r: i32, c: i32, across: bool) {
        let (dr, dc) = if across { (0, 1) } else { (1, 0) };
        for (k, &ch) in word.as_bytes().iter().enumerate() {
            let at = (r + dr * k as i32, c + dc * k as i32);
            let cell = self.cells.entry(at).or_insert(Cell { letter: ch, across: false, down: false });
            if across {
                cell.across = true;
            } else {
                cell.down = true;
            }
            let (r0, c0, r1, c1) = self.bounds.unwrap_or((at.0, at.1, at.0, at.1));
            self.bounds = Some((r0.min(at.0), c0.min(at.1), r1.max(at.0), c1.max(at.1)));
        }
        self.placed.push((word.to_string(), r, c, across));
    }

    /// The best place for `word` crossing what's there: the most shared
    /// letters, then the smallest grid, then (after the first attempt) chance.
    fn best_spot(&self, word: &str, limits: Limits, jitter: bool, rng: &mut Rng) -> Option<(i32, i32, bool)> {
        let bytes = word.as_bytes();
        type Spot = (i32, i32, bool);
        let mut best: Option<((usize, i64, u64), Spot)> = None;
        for (&(r, c), cell) in &self.cells {
            for (i, &ch) in bytes.iter().enumerate() {
                if ch != cell.letter {
                    continue;
                }
                for across in [true, false] {
                    let taken = if across { cell.across } else { cell.down };
                    if taken {
                        continue;
                    }
                    let (sr, sc) = if across { (r, c - i as i32) } else { (r - i as i32, c) };
                    let Some(shared) = self.fits(bytes, sr, sc, across, limits) else { continue };
                    let area = self.area_with(bytes.len(), sr, sc, across);
                    let tie = if jitter { rng.next_u64() } else { 0 };
                    let key = (shared, -area, tie);
                    if best.as_ref().is_none_or(|(k, _)| key > *k) {
                        best = Some((key, (sr, sc, across)));
                    }
                }
            }
        }
        best.map(|(_, spot)| spot)
    }

    fn area_with(&self, len: usize, r: i32, c: i32, across: bool) -> i64 {
        let (dr, dc) = if across { (0, 1) } else { (1, 0) };
        let end = (r + dr * (len as i32 - 1), c + dc * (len as i32 - 1));
        let (r0, c0, r1, c1) = self.bounds.unwrap_or((r, c, r, c));
        let h = r1.max(end.0) - r0.min(r) + 1;
        let w = c1.max(end.1) - c0.min(c) + 1;
        i64::from(h) * i64::from(w)
    }

    fn into_crossword(self) -> Crossword {
        let Some((r0, c0, r1, c1)) = self.bounds else { return Crossword::default() };
        Crossword {
            rows: (r1 - r0 + 1) as usize,
            cols: (c1 - c0 + 1) as usize,
            placements: self
                .placed
                .into_iter()
                .map(|(word, r, c, across)| Placement { word, row: (r - r0) as usize, col: (c - c0) as usize, across })
                .collect(),
        }
    }
}

/// One layout. The first attempt takes the words longest first and
/// alphabetically; later ones shuffle each length and break ties by chance.
fn attempt_layout(words: &[String], limits: Limits, attempt: usize, rng: &mut Rng) -> Crossword {
    let jitter = attempt > 0;
    let mut order: Vec<&str> = words.iter().map(String::as_str).collect();
    if jitter {
        rng.shuffle(&mut order);
    } else {
        order.sort();
    }
    // Stable, so a length's words keep the order above.
    order.sort_by_key(|w| std::cmp::Reverse(w.len()));

    let mut board = Board { cells: BTreeMap::new(), bounds: None, placed: Vec::new() };
    let Some((first, rest)) = order.split_first() else { return Crossword::default() };
    board.place(first, 0, 0, true);

    // Keep going round while a word laid opens up a place for another.
    let mut left: Vec<&str> = rest.to_vec();
    loop {
        let before = left.len();
        left.retain(|word| match board.best_spot(word, limits, jitter, rng) {
            Some((r, c, across)) => {
                board.place(word, r, c, across);
                false
            }
            None => true,
        });
        if left.len() == before || left.is_empty() {
            break;
        }
    }
    board.into_crossword()
}
