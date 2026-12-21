//! A game in play: the board, the pieces in hand, the score. Saved as JSON
//! after every move.

use super::shapes::{all, of_kind, Shape, KINDS};
use super::{BLOCK_POINTS, CLEAR_BONUS, HAND, LINE_POINTS, SIZE};
use crate::error::{Error, Result};
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

#[derive(Debug, Clone, Serialize, Deserialize)]
pub struct Game {
    pub id: String,
    /// Row by row; each cell the kind of the block there (index into
    /// `KINDS`), or `None`.
    pub board: Vec<Option<u8>>,
    /// The pieces in hand, as indexes into `shapes::all()`; `None` once placed.
    pub hand: Vec<Option<usize>>,
    pub score: u32,
    /// Rows and columns cleared.
    pub lines: u32,
    /// The most cleared by one piece.
    pub best_clear: u32,
    pub pieces: u32,
    pub over: bool,
    /// Times the board's been emptied.
    #[serde(default)]
    pub board_clears: u32,
    /// In a match, what every hand is drawn from (with the number of pieces
    /// placed so far), so both phones draw the same hands while they can.
    #[serde(default)]
    pub seed: Option<u64>,
}

/// What placing a piece did.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize)]
pub struct Placement {
    /// False if the piece didn't fit there (nothing changed).
    pub placed: bool,
    pub rows: Vec<usize>,
    pub cols: Vec<usize>,
    /// The lines cleared at once: what the lines' points were multiplied by.
    pub multiplier: u32,
    /// For emptying the board (0 if it didn't): `CLEAR_BONUS` times how
    /// many times it's been emptied this game.
    pub bonus: u32,
    /// Everything this piece scored.
    pub points: u32,
}

#[derive(Debug, Clone, Serialize)]
pub struct ShapeView {
    pub kind: usize,
    pub code: &'static str,
    pub name: &'static str,
    pub cells: Vec<(usize, usize)>,
    pub rows: usize,
    pub cols: usize,
}

#[derive(Debug, Clone, Serialize)]
pub struct HandView {
    pub shape: ShapeView,
    /// Whether it fits anywhere on the board.
    pub fits: bool,
}

#[derive(Debug, Clone, Serialize)]
pub struct GameView {
    pub id: String,
    pub size: usize,
    pub board: Vec<Option<u8>>,
    /// The pieces in hand; null where one's been placed.
    pub hand: Vec<Option<HandView>>,
    pub score: u32,
    pub lines: u32,
    pub best_clear: u32,
    pub pieces: u32,
    pub over: bool,
    pub board_clears: u32,
}

fn view_shape(s: &Shape) -> ShapeView {
    ShapeView { kind: s.kind, code: KINDS[s.kind].code, name: KINDS[s.kind].name, cells: s.cells.clone(), rows: s.rows, cols: s.cols }
}

/// Draws for each piece in a hand, looking for one that leaves the hand
/// playable.
const DRAWS: usize = 30;
/// Hands started, looking for one that can all be played.
const HANDS: usize = 5;

/// A piece at random: a kind by `Kind::weight`, turned a random way.
fn random_shape(rng: &mut Rng) -> usize {
    let mut pick = rng.below(KINDS.iter().map(|k| k.weight).sum());
    let kind = KINDS
        .iter()
        .position(|k| {
            if pick < k.weight {
                return true;
            }
            pick -= k.weight;
            false
        })
        .unwrap_or(0);
    let shapes: Vec<usize> = of_kind(kind).collect();
    shapes[rng.below(shapes.len())]
}

/// Whether `shape` fits on `board` with its top-left at `(row, col)`.
fn fits_on(board: &[Option<u8>], shape: &Shape, row: usize, col: usize) -> bool {
    shape.cells.iter().all(|&(r, c)| {
        let (r, c) = (row + r, col + c);
        r < SIZE && c < SIZE && board[r * SIZE + c].is_none()
    })
}

/// Clears every full row and column on `board`, and says which they were.
/// Rows and columns clear together, so a block in both counts once.
fn settle(board: &mut [Option<u8>]) -> (Vec<usize>, Vec<usize>) {
    let rows: Vec<usize> = (0..SIZE).filter(|&r| (0..SIZE).all(|c| board[r * SIZE + c].is_some())).collect();
    let cols: Vec<usize> = (0..SIZE).filter(|&c| (0..SIZE).all(|r| board[r * SIZE + c].is_some())).collect();
    for &r in &rows {
        for c in 0..SIZE {
            board[r * SIZE + c] = None;
        }
    }
    for &c in &cols {
        for r in 0..SIZE {
            board[r * SIZE + c] = None;
        }
    }
    (rows, cols)
}

/// Whether every piece in `pieces` (indexes into `shapes::all()`) can go
/// onto `board` in some order, counting the lines each one clears.
pub(crate) fn can_place_all(board: &[Option<u8>], pieces: &[usize]) -> bool {
    if pieces.is_empty() {
        return true;
    }
    for (i, &piece) in pieces.iter().enumerate() {
        // Two of the same piece: trying the second first is no different.
        if pieces[..i].contains(&piece) {
            continue;
        }
        let shape = &all()[piece];
        let rest: Vec<usize> = pieces.iter().enumerate().filter(|&(j, _)| j != i).map(|(_, &p)| p).collect();
        for row in 0..=SIZE.saturating_sub(shape.rows) {
            for col in 0..=SIZE.saturating_sub(shape.cols) {
                if !fits_on(board, shape, row, col) {
                    continue;
                }
                let mut next = board.to_vec();
                for &(r, c) in &shape.cells {
                    next[(row + r) * SIZE + col + c] = Some(0);
                }
                settle(&mut next);
                if can_place_all(&next, &rest) {
                    return true;
                }
            }
        }
    }
    false
}

impl Game {
    pub fn new(id: String, rng: &mut Rng) -> Game {
        let mut game = Game {
            id,
            board: vec![None; SIZE * SIZE],
            hand: Vec::new(),
            score: 0,
            lines: 0,
            best_clear: 0,
            pieces: 0,
            over: false,
            board_clears: 0,
            seed: None,
        };
        game.deal(rng);
        game
    }

    /// A game for a match: the first hand, and each after it, drawn from
    /// `seed`.
    pub fn seeded(id: String, seed: u64) -> Game {
        let mut game = Game::new(id, &mut Rng::seeded(seed));
        game.seed = Some(seed);
        game
    }

    /// In a match, what the next piece placed draws a new hand from, if it
    /// empties the hand: the seed and how many pieces have been placed.
    pub fn hand_rng(&self) -> Option<Rng> {
        self.seed.map(|seed| Rng::seeded(seed ^ u64::from(self.pieces + 1).wrapping_mul(0x9E37_79B9_7F4A_7C15)))
    }

    /// A fresh hand that can all be played: each piece a random kind
    /// (weighted by `Kind::weight`), turned a random way. Piece by piece, a
    /// draw is kept only if there's still some order that gets the hand so
    /// far onto the board as it stands; a piece that can't be found in
    /// `DRAWS` draws starts the hand again, `HANDS` times at most. After
    /// that the last hand stands, and the game may end.
    pub(crate) fn deal(&mut self, rng: &mut Rng) {
        let mut hand: Vec<usize> = Vec::new();
        'hands: for _ in 0..HANDS {
            hand.clear();
            while hand.len() < HAND {
                let found = (0..DRAWS).any(|_| {
                    hand.push(random_shape(rng));
                    can_place_all(&self.board, &hand) || {
                        hand.pop();
                        false
                    }
                });
                if !found {
                    continue 'hands;
                }
            }
            break;
        }
        while hand.len() < HAND {
            hand.push(random_shape(rng));
        }
        self.hand = hand.into_iter().map(Some).collect();
    }

    /// Whether `shape` fits with its top-left at `(row, col)`.
    pub fn fits_at(&self, shape: &Shape, row: usize, col: usize) -> bool {
        fits_on(&self.board, shape, row, col)
    }

    /// Whether `shape` fits anywhere.
    pub fn fits(&self, shape: &Shape) -> bool {
        (0..=SIZE.saturating_sub(shape.rows))
            .any(|row| (0..=SIZE.saturating_sub(shape.cols)).any(|col| self.fits_at(shape, row, col)))
    }

    /// Places the piece in hand `slot` with its top-left at `(row, col)`,
    /// clears any rows and columns it fills, scores it, deals a new hand if
    /// that was the last piece, and ends the game if nothing left fits.
    pub fn place(&mut self, slot: usize, row: usize, col: usize, rng: &mut Rng) -> Result<Placement> {
        if self.over {
            return Ok(Placement::default());
        }
        let index = self.hand.get(slot).copied().flatten().ok_or_else(|| Error::new("There's no piece there."))?;
        let shape = &all()[index];
        if !self.fits_at(shape, row, col) {
            return Ok(Placement::default());
        }
        for &(r, c) in &shape.cells {
            self.board[(row + r) * SIZE + col + c] = Some(shape.kind as u8);
        }
        self.hand[slot] = None;
        self.pieces += 1;

        let (rows, cols) = settle(&mut self.board);

        let cleared = (rows.len() + cols.len()) as u32;
        let multiplier = cleared.max(1);
        let emptied = cleared > 0 && self.board.iter().all(Option::is_none);
        let bonus = if emptied {
            self.board_clears += 1;
            CLEAR_BONUS * self.board_clears
        } else {
            0
        };
        let points = shape.cells.len() as u32 * BLOCK_POINTS + cleared * LINE_POINTS * multiplier + bonus;
        self.score += points;
        self.lines += cleared;
        self.best_clear = self.best_clear.max(cleared);

        if self.hand.iter().all(Option::is_none) {
            self.deal(rng);
        }
        self.over = !self.hand.iter().flatten().any(|&i| self.fits(&all()[i]));
        Ok(Placement { placed: true, rows, cols, multiplier: if cleared > 0 { multiplier } else { 0 }, bonus, points })
    }

    pub fn view(&self) -> GameView {
        GameView {
            id: self.id.clone(),
            size: SIZE,
            board: self.board.clone(),
            hand: self
                .hand
                .iter()
                .map(|slot| slot.map(|i| HandView { shape: view_shape(&all()[i]), fits: self.fits(&all()[i]) }))
                .collect(),
            score: self.score,
            lines: self.lines,
            best_clear: self.best_clear,
            pieces: self.pieces,
            over: self.over,
            board_clears: self.board_clears,
        }
    }
}
