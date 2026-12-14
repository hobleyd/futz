//! The board a solver (or a hint) works on: the digits placed, and for each
//! empty cell the candidates still possible.

use super::technique::Step;
use super::{bit, CELLS, ALL, HOUSES, PEERS};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Board {
    pub values: [u8; 81],
    /// Candidates of each empty cell; 0 for a filled one.
    pub cands: [u16; 81],
}

impl Board {
    /// The board for these digits, every empty cell having each digit none of
    /// its peers has.
    pub fn new(values: &[u8; 81]) -> Board {
        let mut board = Board { values: *values, cands: [0; 81] };
        for c in 0..CELLS {
            if values[c] == 0 {
                let mut m = ALL;
                for &p in &PEERS[c] {
                    if values[p] != 0 {
                        m &= !bit(values[p]);
                    }
                }
                board.cands[c] = m;
            }
        }
        board
    }

    pub fn place(&mut self, cell: usize, d: u8) {
        self.values[cell] = d;
        self.cands[cell] = 0;
        for &p in &PEERS[cell] {
            self.cands[p] &= !bit(d);
        }
    }

    pub fn has(&self, cell: usize, d: u8) -> bool {
        self.cands[cell] & bit(d) != 0
    }

    /// Applies a step's placements and eliminations.
    pub fn apply(&mut self, step: &Step) {
        for &(c, d) in &step.eliminations {
            self.cands[c] &= !bit(d);
        }
        for &(c, d) in &step.placements {
            self.place(c, d);
        }
    }

    pub fn is_solved(&self) -> bool {
        self.values.iter().all(|&v| v != 0)
    }

    pub fn empty_count(&self) -> usize {
        self.values.iter().filter(|&&v| v == 0).count()
    }

    /// Whether the board has gone wrong: an empty cell with no candidates, a
    /// digit placed twice in a house, or a digit with nowhere left in a house.
    pub fn is_broken(&self) -> bool {
        if (0..CELLS).any(|c| self.values[c] == 0 && self.cands[c] == 0) {
            return true;
        }
        HOUSES.iter().any(|house| {
            let mut placed = 0u16;
            let mut possible = 0u16;
            for &c in house {
                let v = self.values[c];
                if v != 0 {
                    if placed & bit(v) != 0 {
                        return true;
                    }
                    placed |= bit(v);
                } else {
                    possible |= self.cands[c];
                }
            }
            (placed | possible) != ALL
        })
    }

    /// The cells of `house` that are empty and still have `d`.
    pub fn positions(&self, house: usize, d: u8) -> Vec<usize> {
        HOUSES[house].iter().copied().filter(|&c| self.cands[c] & bit(d) != 0).collect()
    }

    /// Whether `d` is already placed in `house`.
    pub fn placed_in(&self, house: usize, d: u8) -> bool {
        HOUSES[house].iter().any(|&c| self.values[c] == d)
    }
}
