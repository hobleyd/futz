//! Grading: solve the way a person would, always using the easiest rule that
//! makes progress, and note which rules it took. A puzzle's category is the
//! hardest rule it needed. Puzzles these rules can't finish are "beyond".

use super::board::Board;
use super::technique::Technique;
use super::techniques::next_step;
use super::solver;
use crate::error::{Error, Result};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Grade {
    /// The hardest rule used, if the rules solved it. `None` with
    /// `solved == false` means it needs more than these rules.
    pub hardest: Option<Technique>,
    pub solved: bool,
    /// How many times each rule was used, easiest first.
    pub uses: Vec<(Technique, usize)>,
    pub clues: usize,
}

/// Grades a puzzle that has one solution (check with `solver` first).
pub fn grade(values: &[u8; 81]) -> Grade {
    let mut board = Board::new(values);
    let mut counts = [0usize; Technique::ALL.len()];
    while !board.is_solved() {
        let Some(step) = next_step(&board) else { break };
        counts[step.technique.rank()] += 1;
        board.apply(&step);
    }
    let solved = board.is_solved();
    let uses: Vec<_> = Technique::ALL.iter().zip(counts).filter(|(_, n)| *n > 0).map(|(&t, n)| (t, n)).collect();
    Grade {
        hardest: if solved { uses.last().map(|&(t, _)| t) } else { None },
        solved,
        uses,
        clues: values.iter().filter(|&&v| v != 0).count(),
    }
}

/// Checks a puzzle someone has typed in: it must not clash, and must have
/// exactly one solution. Returns that solution.
pub fn check(values: &[u8; 81]) -> Result<[u8; 81]> {
    let clues = values.iter().filter(|&&v| v != 0).count();
    if clues < 17 {
        return Err(Error::new(format!("That has {clues} clues; a sudoku with one solution needs at least 17.")));
    }
    match solver::count(values, 2) {
        (0, _) => Err(Error::new("That puzzle can't be solved: some of its digits clash.")),
        (1, Some(s)) => Ok(s),
        _ => Err(Error::new("That puzzle has more than one solution, so it can't be solved by reasoning alone.")),
    }
}
