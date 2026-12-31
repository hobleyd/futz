//! A puzzle being played: the player's digits and pencil marks, undo and
//! redo, and hints.
//!
//! A hint names the rule that makes progress from where the player is; it
//! never fills anything in. Asked again, the app reveals where to look, then
//! which digits the pattern is about, and that's all.

use super::board::Board;
use super::technique::{Info, Technique};
use super::techniques::next_step;
use super::{bit, col_of, digits, house_name, row_of, CELLS, PEERS};
use crate::error::{Error, Result};
use serde::{Deserialize, Serialize};

/// Undo steps kept.
const UNDO_LIMIT: usize = 300;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "snake_case")]
pub enum Source {
    /// From the bank.
    Bank,
    /// Made on the phone.
    Generated,
    /// Typed or pasted in by the player.
    Entered,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
struct Snapshot {
    values: Vec<u8>,
    notes: Vec<u16>,
}

#[derive(Debug, Clone, PartialEq, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    /// The givens, 81 characters with `.` for empty.
    pub puzzle: String,
    pub solution: String,
    /// The hardest rule it needs; `None` if more than the rules here.
    pub technique: Option<Technique>,
    /// Each rule the grader used, and how often.
    pub uses: Vec<(Technique, usize)>,
    pub source: Source,
    pub values: Vec<u8>,
    /// Pencil marks, as candidate masks.
    pub notes: Vec<u16>,
    /// Seconds played, as the app last reported.
    pub elapsed: f64,
    pub hints: u32,
    pub solved: bool,
    undo: Vec<Snapshot>,
    redo: Vec<Snapshot>,
}

#[derive(Debug, Clone, Serialize)]
pub struct CellView {
    pub value: u8,
    pub given: bool,
    pub notes: Vec<u8>,
    /// Shares its digit with a peer.
    pub conflict: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct UseView {
    pub technique: Info,
    pub count: usize,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub puzzle: String,
    pub technique: Option<Info>,
    pub uses: Vec<UseView>,
    pub source: Source,
    pub cells: Vec<CellView>,
    pub elapsed: f64,
    pub hints: u32,
    pub solved: bool,
    pub can_undo: bool,
    pub can_redo: bool,
    /// How many of each digit (1–9) are still to place.
    pub remaining: Vec<u8>,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "snake_case")]
pub enum HintKind {
    /// A rule makes progress.
    Technique,
    /// A digit the player entered is wrong.
    Mistake,
    /// The player's notes leave out the digit a cell needs.
    WrongNote,
    /// None of the rules gets further.
    Stuck,
    Solved,
}

/// What a hint says, from least to most revealing. The app shows `title`
/// and `message` first; `location` and `cells` when asked where; `digits_text`
/// (if any) when asked which digit.
#[derive(Debug, Clone, Serialize)]
pub struct Hint {
    pub kind: HintKind,
    pub technique: Option<Info>,
    pub title: String,
    pub message: String,
    pub location: String,
    pub cells: Vec<usize>,
    pub digits: Vec<u8>,
    pub digits_text: Option<String>,
}

fn parse81(s: &str) -> Vec<u8> {
    s.bytes().map(|b| if b.is_ascii_digit() { b - b'0' } else { 0 }).collect()
}

fn cell_name(c: usize) -> String {
    format!("row {}, column {}", row_of(c) + 1, col_of(c) + 1)
}

fn list_digits(ds: &[u8]) -> String {
    let words: Vec<String> = ds.iter().map(|d| d.to_string()).collect();
    match words.len() {
        0 => String::new(),
        1 => words[0].clone(),
        n => format!("{} and {}", words[..n - 1].join(", "), words[n - 1]),
    }
}

impl Game {
    pub fn new(
        id: String,
        puzzle: &[u8; 81],
        solution: &[u8; 81],
        technique: Option<Technique>,
        uses: Vec<(Technique, usize)>,
        source: Source,
    ) -> Game {
        Game {
            id,
            puzzle: super::format(puzzle),
            solution: super::format(solution),
            technique,
            uses,
            source,
            values: puzzle.to_vec(),
            notes: vec![0; CELLS],
            elapsed: 0.0,
            hints: 0,
            solved: false,
            undo: vec![],
            redo: vec![],
        }
    }

    fn givens(&self) -> Vec<u8> {
        parse81(&self.puzzle)
    }

    fn solution_values(&self) -> Vec<u8> {
        parse81(&self.solution)
    }

    fn is_given(&self, cell: usize) -> bool {
        self.puzzle.as_bytes()[cell] != b'.'
    }

    fn snapshot(&self) -> Snapshot {
        Snapshot { values: self.values.clone(), notes: self.notes.clone() }
    }

    fn restore(&mut self, s: Snapshot) {
        self.values = s.values;
        self.notes = s.notes;
    }

    /// Records the position before a change, for undo.
    fn checkpoint(&mut self) {
        self.undo.push(self.snapshot());
        if self.undo.len() > UNDO_LIMIT {
            self.undo.remove(0);
        }
        self.redo.clear();
    }

    fn editable(&self, cell: usize) -> Result<()> {
        if cell >= CELLS {
            return Err(Error::new(format!("no cell {cell}")));
        }
        if self.solved {
            return Err(Error::new("This puzzle is already solved."));
        }
        if self.is_given(cell) {
            return Err(Error::new("That cell is one of the puzzle's own digits."));
        }
        Ok(())
    }

    /// Puts `d` in `cell` (or takes it out, if it's already there). Placing a
    /// digit crosses it off the notes of every cell that sees it.
    pub fn place(&mut self, cell: usize, d: u8) -> Result<()> {
        self.editable(cell)?;
        if !(1..=9).contains(&d) {
            return Err(Error::new(format!("{d} isn't a sudoku digit")));
        }
        self.checkpoint();
        if self.values[cell] == d {
            self.values[cell] = 0;
        } else {
            self.values[cell] = d;
            self.notes[cell] = 0;
            for &p in &PEERS[cell] {
                self.notes[p] &= !bit(d);
            }
        }
        self.solved = self.values == self.solution_values();
        Ok(())
    }

    /// Turns pencil mark `d` on or off in an empty cell. One that clashes with
    /// a digit the cell sees doesn't go in, and leaves nothing to undo.
    pub fn toggle_note(&mut self, cell: usize, d: u8) -> Result<()> {
        self.editable(cell)?;
        if !(1..=9).contains(&d) {
            return Err(Error::new(format!("{d} isn't a sudoku digit")));
        }
        if self.values[cell] != 0 {
            return Ok(());
        }
        let clashes = PEERS[cell].iter().any(|&p| self.values[p] == d);
        if clashes && self.notes[cell] & bit(d) == 0 {
            return Ok(());
        }
        self.checkpoint();
        self.notes[cell] ^= bit(d);
        Ok(())
    }

    /// Clears a cell's digit, or if it has none, its notes.
    pub fn erase(&mut self, cell: usize) -> Result<()> {
        self.editable(cell)?;
        if self.values[cell] == 0 && self.notes[cell] == 0 {
            return Ok(());
        }
        self.checkpoint();
        if self.values[cell] != 0 {
            self.values[cell] = 0;
        } else {
            self.notes[cell] = 0;
        }
        Ok(())
    }

    /// Fills every empty cell's notes with each digit none of its peers has.
    pub fn auto_notes(&mut self) -> Result<()> {
        if self.solved {
            return Ok(());
        }
        self.checkpoint();
        let values: [u8; 81] = self.values.clone().try_into().unwrap();
        let board = Board::new(&values);
        self.notes = board.cands.to_vec();
        Ok(())
    }

    /// Clears every entry and note, back to the puzzle as dealt. The clock
    /// and hint count carry on, and Undo brings the position back.
    pub fn restart(&mut self) -> Result<()> {
        if self.solved {
            return Err(Error::new("This puzzle is already solved."));
        }
        let givens = self.givens();
        if self.values == givens && self.notes.iter().all(|&n| n == 0) {
            return Ok(());
        }
        self.checkpoint();
        self.values = givens;
        self.notes = vec![0; CELLS];
        Ok(())
    }

    pub fn undo(&mut self) -> bool {
        let Some(s) = self.undo.pop() else { return false };
        let now = self.snapshot();
        self.redo.push(now);
        self.restore(s);
        true
    }

    pub fn redo(&mut self) -> bool {
        let Some(s) = self.redo.pop() else { return false };
        let now = self.snapshot();
        self.undo.push(now);
        self.restore(s);
        true
    }

    /// The board as the player knows it: their (correct) digits, with each
    /// empty cell's candidates narrowed to its notes where it has any.
    fn player_board(&self) -> Board {
        let values: [u8; 81] = self.values.clone().try_into().unwrap();
        let mut board = Board::new(&values);
        for c in 0..CELLS {
            if board.values[c] == 0 && self.notes[c] != 0 {
                board.cands[c] &= self.notes[c];
            }
        }
        board
    }

    /// The next rule to use from here. Counts as a hint used.
    pub fn hint(&mut self) -> Hint {
        let hint = self.compute_hint();
        if hint.kind != HintKind::Solved {
            self.hints += 1;
        }
        hint
    }

    fn compute_hint(&self) -> Hint {
        let empty = |kind, title: &str, message: &str| Hint {
            kind,
            technique: None,
            title: title.into(),
            message: message.into(),
            location: String::new(),
            cells: vec![],
            digits: vec![],
            digits_text: None,
        };
        if self.solved {
            return empty(HintKind::Solved, "Solved", "Nothing left to find.");
        }
        let solution = self.solution_values();

        let wrong: Vec<usize> = (0..CELLS).filter(|&c| self.values[c] != 0 && self.values[c] != solution[c]).collect();
        if !wrong.is_empty() {
            let (title, message) = if wrong.len() == 1 {
                ("One of your digits is wrong", "A digit you've entered doesn't belong. Every rule after it would mislead you, so fix it first.")
            } else {
                ("Some of your digits are wrong", "Digits you've entered don't belong. Every rule after them would mislead you, so fix them first.")
            };
            let mut h = empty(HintKind::Mistake, title, message);
            h.location = if wrong.len() == 1 { format!("Look at {}.", cell_name(wrong[0])) } else { format!("Look at the {} highlighted cells.", wrong.len()) };
            h.cells = wrong;
            return h;
        }

        let bad_notes: Vec<usize> =
            (0..CELLS).filter(|&c| self.values[c] == 0 && self.notes[c] != 0 && self.notes[c] & bit(solution[c]) == 0).collect();
        if !bad_notes.is_empty() {
            let mut h = empty(
                HintKind::WrongNote,
                "A pencil mark is missing",
                "You've crossed off a digit that belongs in a cell, so its notes leave out the answer. Check what you've ruled out there.",
            );
            h.location =
                if bad_notes.len() == 1 { format!("Look at {}.", cell_name(bad_notes[0])) } else { format!("Look at the {} highlighted cells.", bad_notes.len()) };
            h.cells = bad_notes;
            return h;
        }

        let board = self.player_board();
        let Some(step) = next_step(&board) else {
            return empty(
                HintKind::Stuck,
                "Beyond these rules",
                "None of the rules here gets any further from this position. It needs a longer chain of reasoning, or trying a digit and seeing if it breaks.",
            );
        };
        let t = step.technique;
        let (location, cells) = if !step.houses.is_empty() {
            let names: Vec<String> = step.houses.iter().map(|&h| house_name(h)).collect();
            let cells = {
                let mut v: Vec<usize> = step.houses.iter().flat_map(|&h| super::HOUSES[h]).collect();
                v.sort_unstable();
                v.dedup();
                v
            };
            (format!("Look at {}.", join_and(&names)), cells)
        } else if t == Technique::NakedSingle {
            (format!("Look at {}.", cell_name(step.cells[0])), step.cells.clone())
        } else {
            ("Look at the highlighted cells.".to_string(), step.cells.clone())
        };
        // Naming the digit of a Full House or Naked Single, after its cell,
        // would be the answer.
        let digits_text = match t {
            Technique::FullHouse | Technique::NakedSingle => None,
            _ if step.digits.len() == 1 => Some(format!("It's about the {}s.", step.digits[0])),
            _ => Some(format!("It's about {}.", list_digits(&step.digits))),
        };
        Hint {
            kind: HintKind::Technique,
            technique: Some(t.info()),
            title: format!("Next rule: {}", t.name()),
            message: t.summary().to_string(),
            location,
            cells,
            digits: if digits_text.is_some() { step.digits.clone() } else { vec![] },
            digits_text,
        }
    }

    pub fn view(&self) -> GameView {
        let givens = self.givens();
        let mut remaining = vec![9u8; 9];
        for &v in &self.values {
            if v != 0 {
                remaining[v as usize - 1] = remaining[v as usize - 1].saturating_sub(1);
            }
        }
        let cells = (0..CELLS)
            .map(|c| {
                let v = self.values[c];
                CellView {
                    value: v,
                    given: givens[c] != 0,
                    notes: if v == 0 { digits(self.notes[c]).collect() } else { vec![] },
                    conflict: v != 0 && PEERS[c].iter().any(|&p| self.values[p] == v),
                }
            })
            .collect();
        GameView {
            id: self.id.clone(),
            puzzle: self.puzzle.clone(),
            technique: self.technique.map(Technique::info),
            uses: self.uses.iter().map(|&(t, count)| UseView { technique: t.info(), count }).collect(),
            source: self.source,
            cells,
            elapsed: self.elapsed,
            hints: self.hints,
            solved: self.solved,
            can_undo: !self.undo.is_empty() && !self.solved,
            can_redo: !self.redo.is_empty() && !self.solved,
            remaining,
        }
    }
}

fn join_and(items: &[String]) -> String {
    match items.len() {
        0 => String::new(),
        1 => items[0].clone(),
        n => format!("{} and {}", items[..n - 1].join(", "), items[n - 1]),
    }
}
