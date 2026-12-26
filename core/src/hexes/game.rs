//! A board in play: where it started, the boards before each move (to
//! undo), and whether it's over. Saved as JSON after every move.

use super::board::{self, cells, neighbours, play, Cell, Move, Stack};
use super::{Level, LevelInfo, CLEAR_AT};
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    pub level: Level,
    /// The board as dealt.
    pub start: Vec<Stack>,
    pub stacks: Vec<Stack>,
    /// The board before each move, in order (undo goes back to the last).
    pub history: Vec<Vec<Stack>>,
    /// Moves that aren't in `history`: each undo, and the moves undone.
    /// Undoing doesn't take a move off the count, it adds one.
    #[serde(default)]
    pub extra_moves: usize,
    /// Ended by the player before the board was empty.
    pub finished: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub level: LevelInfo,
    /// Each cell's place, `[q, r]` in axial coordinates, row by row.
    pub cells: Vec<Cell>,
    /// Each cell's tiles, bottom first, as colour numbers.
    pub stacks: Vec<Stack>,
    pub clear_at: usize,
    /// Tiles that have flown away: a point each.
    pub score: usize,
    /// Tiles on the board as dealt: the score for emptying it.
    pub total: usize,
    /// Moves and undos, since the board was dealt or restarted.
    pub moves: usize,
    pub can_undo: bool,
    /// The board is empty.
    pub cleared: bool,
    /// Cleared, or ended by the player: recorded, nothing more to do.
    pub over: bool,
    /// No empty cell to move to: undo, restart or end it.
    pub stuck: bool,
}

fn tiles(stacks: &[Stack]) -> usize {
    stacks.iter().map(Vec::len).sum()
}

impl Game {
    pub fn deal(id: String, level: Level, rng: &mut Rng) -> Game {
        let mut stacks = board::deal(level.colours(), level.stacks(), cells(level.radius()).len(), level.longest_run(), rng);
        // Start settled: no two touching stacks with the same colour on top.
        board::settle(&mut stacks, &neighbours(&cells(level.radius())));
        Game::from_board(id, level, stacks)
    }

    pub fn from_board(id: String, level: Level, stacks: Vec<Stack>) -> Game {
        Game { id, level, start: stacks.clone(), stacks, history: Vec::new(), extra_moves: 0, finished: false }
    }

    /// The board as dealt, as text (what the results and dealt lists keep).
    pub fn puzzle(&self) -> String {
        board::encode(&self.start)
    }

    pub fn score(&self) -> usize {
        tiles(&self.start) - tiles(&self.stacks)
    }

    pub fn cleared(&self) -> bool {
        self.stacks.iter().all(Vec::is_empty)
    }

    pub fn over(&self) -> bool {
        self.finished || self.cleared()
    }

    pub fn stuck(&self) -> bool {
        !self.over() && self.stacks.iter().all(|s| !s.is_empty())
    }

    /// Moves the top run of `from` to the empty cell `to`. `None` if it
    /// can't go there (nothing changes).
    pub fn play(&mut self, from: usize, to: usize) -> Result<Option<Move>> {
        if from >= self.stacks.len() || to >= self.stacks.len() {
            return Err(Error::new("There's no cell there."));
        }
        if self.over() {
            return Ok(None);
        }
        let before = self.stacks.clone();
        let near = neighbours(&cells(self.level.radius()));
        let out = play(&mut self.stacks, &near, from, to);
        if out.is_some() {
            self.history.push(before);
        }
        Ok(out)
    }

    /// Every move and undo counts as a move.
    pub fn moves(&self) -> usize {
        self.history.len() + self.extra_moves
    }

    /// Takes the last move back. That's another move, and the one undone still counts.
    pub fn undo(&mut self) -> bool {
        if self.over() {
            return false;
        }
        let Some(before) = self.history.pop() else { return false };
        self.stacks = before;
        self.extra_moves += 2;
        true
    }

    pub fn restart(&mut self) {
        if !self.over() {
            self.stacks = self.start.clone();
            self.history.clear();
            self.extra_moves = 0;
        }
    }

    /// Ends the game where it stands, for the score so far.
    pub fn finish(&mut self) {
        self.finished = true;
    }

    pub fn view(&self) -> GameView {
        GameView {
            id: self.id.clone(),
            level: self.level.info(),
            cells: cells(self.level.radius()),
            stacks: self.stacks.clone(),
            clear_at: CLEAR_AT,
            score: self.score(),
            total: tiles(&self.start),
            moves: self.moves(),
            can_undo: !self.over() && !self.history.is_empty(),
            cleared: self.cleared(),
            over: self.over(),
            stuck: self.stuck(),
        }
    }
}
