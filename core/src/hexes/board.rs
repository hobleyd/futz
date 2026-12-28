//! The honeycomb: a hexagon of hexagonal cells, each empty or holding a stack
//! of tiles (bottom first, one colour per tile). A move takes the top run of
//! one colour off a stack and puts it on an empty cell; then the top run of
//! every stack touching that cell with the same colour on top piles on.
//! The new pile is all one colour (it started empty), and flies away once
//! it's `CLEAR_AT` tiles or more.
//!
//! Then the board settles: wherever touching stacks show the same colour on
//! top, the whole group's top runs gather into one pile, the best such group
//! first (see `best_gather`), until no two touching stacks match. A pile of
//! one colour that reaches `CLEAR_AT` flies away.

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
    /// The merges the board made by itself afterwards, in order.
    pub chain: Vec<Step>,
}

/// A merge the board made by itself as it settled.
#[derive(Debug, Clone, PartialEq, Eq, Serialize, Deserialize)]
pub struct Step {
    pub from: usize,
    pub to: usize,
    pub colour: u8,
    /// Tiles taken off `from`.
    pub count: usize,
    /// Tiles that then flew away from `to` (0 if none did).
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
    let cleared = clear(stacks, to);
    let chain = settle(stacks, neighbours);
    Some(Move { from, to, colour, moved, gathered, cleared, chain })
}

/// Clears a stack that's one colour and `CLEAR_AT` tiles or more; returns
/// the tiles cleared.
fn clear(stacks: &mut [Stack], cell: usize) -> usize {
    match top(&stacks[cell]) {
        Some((_, run)) if run == stacks[cell].len() && run >= CLEAR_AT => {
            stacks[cell].clear();
            run
        }
        _ => 0,
    }
}

/// Gathers each group of touching stacks with the same colour on top into
/// one pile, best first, until there are none. Each merge joins two runs into
/// one, so it ends.
pub fn settle(stacks: &mut [Stack], neighbours: &[Vec<usize>]) -> Vec<Step> {
    let mut steps = Vec::new();
    while let Some(merges) = best_gather(stacks, neighbours) {
        let last = merges.len() - 1;
        for (i, (from, to)) in merges.into_iter().enumerate() {
            let Some((colour, count)) = top(&stacks[from]) else { break };
            take(stacks, from, to, count);
            // Only the finished pile flies, so a stack passed through on the
            // way doesn't leave without the rest.
            let cleared = if i == last { clear(stacks, to) } else { 0 };
            steps.push(Step { from, to, colour, count, cleared });
        }
    }
    steps
}

/// The best gathering on the board, as merges `(from, to)` in order: a whole
/// group of touching stacks with the same colour on top, onto one of them.
/// The farthest go first, hopping stack to stack, so none is cut off when
/// one between it and the pile moves. In order of preference: a pile that
/// flies away; onto a stack of only that colour (so it stays pure, and can
/// fly); onto the stack the most others touch; and the biggest pile. `None`
/// if no two touching stacks match.
pub fn best_gather(stacks: &[Stack], neighbours: &[Vec<usize>]) -> Option<Vec<(usize, usize)>> {
    let mut best = None;
    for to in 0..stacks.len() {
        let Some((colour, onto)) = top(&stacks[to]) else { continue };
        let merges = paths(stacks, neighbours, to, colour);
        if merges.is_empty() {
            continue;
        }
        let pure = onto == stacks[to].len();
        let pile = onto + merges.iter().filter_map(|&(from, _)| top(&stacks[from])).map(|(_, run)| run).sum::<usize>();
        let touching = merges.iter().filter(|&&(_, onto)| onto == to).count();
        let worth = (pure && pile >= CLEAR_AT, pure, touching, pile);
        if best.as_ref().is_none_or(|(b, _)| worth > *b) {
            best = Some((worth, merges));
        }
    }
    best.map(|(_, merges)| merges)
}

/// The merges that bring every stack joined to `to` by touching stacks with
/// `colour` on top onto it, by the shortest ways, farthest first.
fn paths(stacks: &[Stack], neighbours: &[Vec<usize>], to: usize, colour: u8) -> Vec<(usize, usize)> {
    let mut seen = vec![false; stacks.len()];
    seen[to] = true;
    let mut found = vec![to];
    let mut merges = Vec::new();
    let mut next = 0;
    while next < found.len() {
        let at = found[next];
        next += 1;
        for &n in &neighbours[at] {
            if !seen[n] && top(&stacks[n]).is_some_and(|(c, _)| c == colour) {
                seen[n] = true;
                found.push(n);
                merges.push((n, at));
            }
        }
    }
    merges.reverse();
    merges
}

fn take(stacks: &mut [Stack], from: usize, to: usize, n: usize) {
    let keep = stacks[from].len() - n;
    let run: Vec<u8> = stacks[from].drain(keep..).collect();
    stacks[to].extend(run);
}

/// A fresh board: `CLEAR_AT` tiles of each of `colours` colours, in runs of
/// one to `longest`, made into `count` stacks (no stack with the same colour
/// twice in a row, so each run shows as its own), on random cells of a
/// board with `cells` cells.
pub fn deal(colours: usize, count: usize, cells: usize, longest: usize, rng: &mut Rng) -> Vec<Stack> {
    let mut runs: Vec<(u8, usize)> = Vec::new();
    for colour in 0..colours as u8 {
        let mut left = CLEAR_AT;
        while left > 0 {
            let n = (1 + rng.below(longest.max(1))).min(left);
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
