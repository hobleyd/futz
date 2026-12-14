//! A rack of flasks, each a stack of layers (bottom first), one reagent per
//! layer. A pour moves the top run of one reagent into another flask that's
//! empty or has that reagent on top, as much of it as fits.

use super::CAPACITY;
use crate::rng::Rng;
use std::collections::HashSet;

pub type Flask = Vec<u8>;

/// The top reagent and how many layers of it are on top.
pub fn top(flask: &[u8]) -> Option<(u8, usize)> {
    let &colour = flask.last()?;
    let run = flask.iter().rev().take_while(|&&c| c == colour).count();
    Some((colour, run))
}

/// Full of one reagent: done, and sealed.
pub fn complete(flask: &[u8]) -> bool {
    flask.len() == CAPACITY && flask.iter().all(|&c| c == flask[0])
}

/// Every flask complete or empty.
pub fn solved(flasks: &[Flask]) -> bool {
    flasks.iter().all(|f| f.is_empty() || complete(f))
}

/// How many layers a pour from `from` to `to` would move: 0 if it can't.
pub fn can_pour(flasks: &[Flask], from: usize, to: usize) -> usize {
    if from == to || from >= flasks.len() || to >= flasks.len() || complete(&flasks[from]) {
        return 0;
    }
    let Some((colour, run)) = top(&flasks[from]) else { return 0 };
    let target = &flasks[to];
    let room = CAPACITY.saturating_sub(target.len());
    if room == 0 || target.last().is_some_and(|&c| c != colour) {
        return 0;
    }
    run.min(room)
}

/// Pours from `from` to `to`; returns how many layers moved (0: none could).
pub fn pour(flasks: &mut [Flask], from: usize, to: usize) -> usize {
    let n = can_pour(flasks, from, to);
    move_layers(flasks, from, to, n);
    n
}

/// Moves the top `n` layers of `from` onto `to`, whatever they are (for undo).
pub fn move_layers(flasks: &mut [Flask], from: usize, to: usize, n: usize) {
    let keep = flasks[from].len() - n;
    let moved: Vec<u8> = flasks[from].drain(keep..).collect();
    flasks[to].extend(moved);
}

/// The pours worth trying, best first: a whole run onto its own reagent,
/// then part of one, then into an empty flask. Leaves out
/// pours that can't help: emptying a flask of one reagent into an empty
/// one, and pouring into a second empty flask when one has been tried.
pub fn useful_pours(flasks: &[Flask]) -> Vec<(usize, usize)> {
    let mut merges = Vec::new();
    let mut into_empty = Vec::new();
    for from in 0..flasks.len() {
        let Some((_, run)) = top(&flasks[from]) else { continue };
        if complete(&flasks[from]) {
            continue;
        }
        let uniform = run == flasks[from].len();
        let mut tried_empty = false;
        for to in 0..flasks.len() {
            if can_pour(flasks, from, to) == 0 {
                continue;
            }
            if flasks[to].is_empty() {
                if uniform || tried_empty {
                    continue;
                }
                tried_empty = true;
                into_empty.push((from, to));
            } else {
                merges.push((from, to));
            }
        }
    }
    // Stable, so flasks keep their order within each kind.
    merges.sort_by_key(|&(from, to)| can_pour(flasks, from, to) < top(&flasks[from]).map_or(0, |t| t.1));
    merges.extend(into_empty);
    merges
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub enum Solve {
    /// The pours that solve it, in order.
    Solved(Vec<(usize, usize)>),
    /// No sequence of pours solves it.
    Impossible,
    /// Ran out of `budget` before finding out.
    GaveUp,
}

/// The rack with its flasks in a fixed order, so racks that differ only by
/// where the flasks stand count as one.
fn key(flasks: &[Flask]) -> Vec<u8> {
    let mut sorted: Vec<&Flask> = flasks.iter().collect();
    sorted.sort();
    let mut out = Vec::with_capacity(flasks.len() * (CAPACITY + 1));
    for f in sorted {
        out.extend_from_slice(f);
        out.push(u8::MAX);
    }
    out
}

/// Finds pours that solve the rack (not the fewest), trying at most
/// `budget` positions. A depth-first search kept on the heap: a path can be
/// thousands of pours long, and the app calls this off the main thread,
/// where the stack is small.
pub fn solve(flasks: &[Flask], budget: usize) -> Solve {
    /// A position on the path: the pours left to try from it, and the pour
    /// that led away from it (with how many layers it moved), to take back.
    struct Frame {
        pours: Vec<(usize, usize)>,
        next: usize,
        taken: Option<(usize, usize, usize)>,
    }
    let mut rack = flasks.to_vec();
    if solved(&rack) {
        return Solve::Solved(Vec::new());
    }
    let mut seen = HashSet::from([key(&rack)]);
    let mut stack = vec![Frame { pours: useful_pours(&rack), next: 0, taken: None }];
    while let Some(frame) = stack.last_mut() {
        if let Some((from, to, n)) = frame.taken.take() {
            move_layers(&mut rack, to, from, n);
        }
        let Some(&(from, to)) = frame.pours.get(frame.next) else {
            stack.pop();
            continue;
        };
        frame.next += 1;
        let n = pour(&mut rack, from, to);
        frame.taken = Some((from, to, n));
        if solved(&rack) {
            return Solve::Solved(stack.iter().filter_map(|f| f.taken.map(|(a, b, _)| (a, b))).collect());
        }
        if !seen.insert(key(&rack)) {
            continue;
        }
        if seen.len() > budget {
            return Solve::GaveUp;
        }
        stack.push(Frame { pours: useful_pours(&rack), next: 0, taken: None });
    }
    Solve::Impossible
}

/// A shuffled rack: `colours` flasks of mixed reagents, `CAPACITY` layers of
/// each, then `spares` empty flasks. No flask starts with three or more of
/// one reagent on top, so none is nearly done already.
pub fn deal(colours: usize, spares: usize, rng: &mut Rng) -> Vec<Flask> {
    let mut layers: Vec<u8> = (0..colours as u8).flat_map(|c| std::iter::repeat_n(c, CAPACITY)).collect();
    loop {
        rng.shuffle(&mut layers);
        let flasks: Vec<Flask> = layers.chunks(CAPACITY).map(<[u8]>::to_vec).collect();
        if flasks.iter().all(|f| top(f).is_some_and(|(_, run)| run < 3)) {
            return flasks.into_iter().chain(std::iter::repeat_n(Vec::new(), spares)).collect();
        }
    }
}

/// The rack as text: each flask's layers as letters, bottom first,
/// separated by `/` (e.g. "abca/dd/").
pub fn encode(flasks: &[Flask]) -> String {
    flasks.iter().map(|f| f.iter().map(|&c| (b'a' + c) as char).collect::<String>()).collect::<Vec<_>>().join("/")
}

pub fn decode(text: &str) -> Vec<Flask> {
    text.split('/').map(|f| f.bytes().map(|b| b - b'a').collect()).collect()
}
