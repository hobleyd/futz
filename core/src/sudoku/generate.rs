//! Making new puzzles: fill a random grid, then empty cells in symmetric pairs
//! (turned half a turn, the puzzle looks the same) while it keeps exactly one
//! solution. The result is graded to find which rule it needs.

use super::grade::{grade, Grade};
use super::solver;
use crate::rng::Rng;
use std::time::{Duration, Instant};

#[derive(Debug, Clone)]
pub struct Generated {
    pub puzzle: [u8; 81],
    pub solution: [u8; 81],
    pub grade: Grade,
}

/// A random puzzle with one solution, as few clues as the symmetric digging
/// allows.
pub fn generate(rng: &mut Rng) -> Generated {
    generate_with_floor(rng, 0)
}

/// Like `generate`, but stops emptying cells at `min_clues`. More clues make
/// an easier puzzle: puzzles needing nothing but Full Houses have 50 or so.
pub fn generate_with_floor(rng: &mut Rng, min_clues: usize) -> Generated {
    let solution = solver::random_grid(rng);
    let mut puzzle = solution;
    let mut order: Vec<usize> = (0..=40).collect();
    rng.shuffle(&mut order);
    let mut clues = 81;
    for c in order {
        if clues <= min_clues {
            break;
        }
        let mirror = 80 - c;
        let saved = (puzzle[c], puzzle[mirror]);
        puzzle[c] = 0;
        puzzle[mirror] = 0;
        if solver::count(&puzzle, 2).0 != 1 {
            puzzle[c] = saved.0;
            puzzle[mirror] = saved.1;
        } else {
            clues -= if c == mirror { 1 } else { 2 };
        }
    }
    let grade = grade(&puzzle);
    Generated { puzzle, solution, grade }
}

/// Keeps generating until `wanted` accepts a grade, or `budget` runs out.
pub fn generate_matching(rng: &mut Rng, budget: Duration, wanted: impl Fn(&Grade) -> bool) -> Option<Generated> {
    let start = Instant::now();
    while start.elapsed() < budget {
        let g = generate(rng);
        if wanted(&g.grade) {
            return Some(g);
        }
    }
    None
}
