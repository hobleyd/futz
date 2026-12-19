//! The honeycomb: a hexagon of hexagonal cells, each empty or holding a stack
//! of tiles (bottom first, one colour per tile). A move takes the top run of
//! one colour off a stack and puts it on an empty cell; then the top run of
//! every stack touching that cell with the same colour on top piles on.
//! The new pile is all one colour (it started empty), and flies away once
//! it's `CLEAR_AT` tiles or more.

use super::CLEAR_AT;
use crate::rng::Rng;
use serde::{Deserialize, Serialize};

pub type Stack = Vec<u8>;

/// A cell's place, in axial coordinates: `q` along a row, `r` the row
/// (pointy-topped hexagons, so each row sits half a cell along from the last).
pub type Cell = (i32, i32);

/// The six directions to a neighbouring cell.
const DIRECTIONS: [Cell; 6] = [(1, 0), (1, -1), (0, -1), (-1, 0), (-1, 1), (0, 1)];

/// Every cell of a hexagonal board `radius` cells from centre to edge, row
/// by row from the top, left to right.
pub fn cells(radius: usize) -> Vec<Cell> {
    let n = radius as i32;
    (-n..=n).flat_map(|r| (-n..=n).filter(move |q| (q + r).abs() <= n).map(move |q| (q, r))).collect()
}

/// Each cell's neighbours, as indexes into `cells`.
pub fn neighbours(cells: &[Cell]) -> Vec<Vec<usize>> {
    cells
        .iter()
        .map(|&(q, r)| {
            DIRECTIONS.iter().filter_map(|&(dq, dr)| cells.iter().position(|&c| c == (q + dq, r + dr))).collect()
        })
        .collect()
}

/// The top colour and how many tiles of it are on top.
pub fn top(stack: &[u8]) -> Option<(u8, usize)> {
    let &colour = stack.last()?;
    Some((colour, stack.iter().rev().take_while(|&&c| c == colour).count()))
}

/// A top run that piled onto the new stack.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Gather {
    pub from: usize,
    pub count: usize,
}

/// What a move did.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Move {
    pub from: usize,
    pub to: usize,
    pub colour: u8,
    /// Tiles taken off `from`.
    pub moved: usize,
    /// The stacks touching `to` that piled on, in the order they did.
    pub gathered: Vec<Gather>,
    /// Tiles that flew away from `to` (0 if it didn't reach `CLEAR_AT`).
    pub cleared: usize,
}

/// Whether moving from `from` to `to` is allowed: a stack onto an empty cell.
pub fn can_move(stacks: &[Stack], from: usize, to: usize) -> bool {
    from != to && from < stacks.len() && to < stacks.len() && !stacks[from].is_empty() && stacks[to].is_empty()
}

/// Moves the top run of `from` onto the empty cell `to`, piles on the
/// matching runs around it, and clears it if it's big enough. `None` if the
/// move isn't allowed (nothing changes).
pub fn play(stacks: &mut [Stack], neighbours: &[Vec<usize>], from: usize, to: usize) -> Option<Move> {
    if !can_move(stacks, from, to) {
        return None;
    }
    let (colour, moved) = top(&stacks[from])?;
    take(stacks, from, to, moved);
    let mut gathered = Vec::new();
    for &n in &neighbours[to] {
        if let Some((c, run)) = top(&stacks[n]) {
            if c == colour {
                take(stacks, n, to, run);
                gathered.push(Gather { from: n, count: run });
            }
        }
    }
    let cleared = if stacks[to].len() >= CLEAR_AT {
        let n = stacks[to].len();
        stacks[to].clear();
        n
    } else {
        0
    };
    Some(Move { from, to, colour, moved, gathered, cleared })
}

fn take(stacks: &mut [Stack], from: usize, to: usize, n: usize) {
    let keep = stacks[from].len() - n;
    let run: Vec<u8> = stacks[from].drain(keep..).collect();
    stacks[to].extend(run);
}

/// A fresh board: `CLEAR_AT` tiles of each of `colours` colours, in runs of
/// one to three, made into `count` stacks (no stack with the same colour
/// twice in a row, so each run shows as its own), on random cells of a
/// board with `cells` cells.
pub fn deal(colours: usize, count: usize, cells: usize, rng: &mut Rng) -> Vec<Stack> {
    let mut runs: Vec<(u8, usize)> = Vec::new();
    for colour in 0..colours as u8 {
        let mut left = CLEAR_AT;
        while left > 0 {
            let n = (1 + rng.below(3)).min(left);
            runs.push((colour, n));
            left -= n;
        }
    }
    rng.shuffle(&mut runs);
    let mut stacks: Vec<Stack> = vec![Vec::new(); count];
    for (colour, n) in runs {
        // The shortest stack without this colour on top; any shortest if
        // every stack has it on top.
        let mut pick = |allowed: &dyn Fn(&Stack) -> bool| -> Option<usize> {
            let shortest = stacks.iter().filter(|s| allowed(s)).map(Vec::len).min()?;
            let choices: Vec<usize> = (0..count).filter(|&i| allowed(&stacks[i]) && stacks[i].len() == shortest).collect();
            Some(choices[rng.below(choices.len())])
        };
        let i = pick(&|s: &Stack| s.last() != Some(&colour)).or_else(|| pick(&|_: &Stack| true)).unwrap_or(0);
        stacks[i].extend(std::iter::repeat_n(colour, n));
    }
    let mut board: Vec<Stack> = stacks.into_iter().chain(std::iter::repeat_n(Vec::new(), cells.saturating_sub(count))).collect();
    rng.shuffle(&mut board);
    board
}

/// The board as text: each stack's tiles as letters, bottom first,
/// separated by `/` (e.g. "abba//c").
pub fn encode(stacks: &[Stack]) -> String {
    stacks.iter().map(|s| s.iter().map(|&c| (b'a' + c) as char).collect::<String>()).collect::<Vec<_>>().join("/")
}

pub fn decode(text: &str) -> Vec<Stack> {
    text.split('/').map(|s| s.bytes().map(|b| b - b'a').collect()).collect()
}
