//! Brute-force solving: depth-first, always trying the cell with fewest
//! options. Used for a puzzle's solution, to check it has only one, and
//! (shuffled) to make random full grids. Not how a person solves; see `grade`.

use super::{bit, box_of, col_of, row_of, ALL, CELLS};
use crate::rng::Rng;

struct Search<'a> {
    values: [u8; 81],
    rows: [u16; 9],
    cols: [u16; 9],
    boxes: [u16; 9],
    found: usize,
    limit: usize,
    first: Option<[u8; 81]>,
    rng: Option<&'a mut Rng>,
}

impl Search<'_> {
    fn options(&self, c: usize) -> u16 {
        ALL & !(self.rows[row_of(c)] | self.cols[col_of(c)] | self.boxes[box_of(c)])
    }

    fn set(&mut self, c: usize, d: u8, on: bool) {
        let b = bit(d);
        if on {
            self.values[c] = d;
            self.rows[row_of(c)] |= b;
            self.cols[col_of(c)] |= b;
            self.boxes[box_of(c)] |= b;
        } else {
            self.values[c] = 0;
            self.rows[row_of(c)] &= !b;
            self.cols[col_of(c)] &= !b;
            self.boxes[box_of(c)] &= !b;
        }
    }

    fn run(&mut self) {
        if self.found >= self.limit {
            return;
        }
        // The empty cell with fewest options.
        let mut best = None;
        let mut best_count = 10;
        for c in 0..CELLS {
            if self.values[c] == 0 {
                let n = self.options(c).count_ones();
                if n < best_count {
                    best_count = n;
                    best = Some(c);
                    if n <= 1 {
                        break;
                    }
                }
            }
        }
        let Some(c) = best else {
            self.found += 1;
            if self.first.is_none() {
                self.first = Some(self.values);
            }
            return;
        };
        let opts = self.options(c);
        let mut order: Vec<u8> = super::digits(opts).collect();
        if let Some(rng) = self.rng.as_deref_mut() {
            rng.shuffle(&mut order);
        }
        for d in order {
            self.set(c, d, true);
            self.run();
            self.set(c, d, false);
            if self.found >= self.limit {
                return;
            }
        }
    }
}

fn search(values: &[u8; 81], limit: usize, rng: Option<&mut Rng>) -> (usize, Option<[u8; 81]>) {
    let mut s = Search { values: [0; 81], rows: [0; 9], cols: [0; 9], boxes: [0; 9], found: 0, limit, first: None, rng };
    for c in 0..CELLS {
        let d = values[c];
        if d != 0 {
            if s.options(c) & bit(d) == 0 {
                return (0, None); // the givens already clash
            }
            s.set(c, d, true);
        }
    }
    s.run();
    (s.found, s.first)
}

/// How many solutions the puzzle has, counting no further than `limit`, and
/// the first one found.
pub fn count(values: &[u8; 81], limit: usize) -> (usize, Option<[u8; 81]>) {
    search(values, limit, None)
}

/// The solution, if there is exactly one.
pub fn unique_solution(values: &[u8; 81]) -> Option<[u8; 81]> {
    match count(values, 2) {
        (1, s) => s,
        _ => None,
    }
}

/// A random completed grid.
pub fn random_grid(rng: &mut Rng) -> [u8; 81] {
    search(&[0; 81], 1, Some(rng)).1.expect("an empty grid has solutions")
}
