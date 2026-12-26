//! The cube: arrows on a grid of squares that carries on round its edges,
//! and covering it with them so that it can be cleared.
//!
//! An arrow's body can bend over an edge from one face to the next, but its
//! way out is straight across the face its head's on, to that face's edge.
//!
//! Taking an arrow away only ever makes space, so no order of play can get
//! stuck on a cube that can be cleared at all.

use super::FACES;
use crate::rng::Rng;

/// (face, row, column), from the face's top left.
pub type Cell = (usize, usize, usize);

/// A way to go on a face, as (rows, columns).
pub type Dir = (isize, isize);

/// An arrow's squares, head first. Always two or more: the head points away
/// from the second.
pub type Squares = Vec<Cell>;

const DIRS: [Dir; 4] = [(-1, 0), (1, 0), (0, -1), (0, 1)];

/// Cubes to try, keeping the best.
const TRIES: usize = 40;

type Vec3 = [isize; 3];

/// Each face's normal, and which way is right and up on it: x right, y up, z
/// towards you. The app draws them the same way (CubeGeometry.swift).
const AXES: [(Vec3, Vec3, Vec3); FACES] = [
    ([0, 0, 1], [1, 0, 0], [0, 1, 0]),
    ([1, 0, 0], [0, 0, -1], [0, 1, 0]),
    ([0, 0, -1], [-1, 0, 0], [0, 1, 0]),
    ([-1, 0, 0], [0, 0, 1], [0, 1, 0]),
    ([0, 1, 0], [1, 0, 0], [0, 0, -1]),
    ([0, -1, 0], [1, 0, 0], [0, 0, 1]),
];

fn dot(a: Vec3, b: Vec3) -> isize {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}

fn sum(parts: [(Vec3, isize); 3]) -> Vec3 {
    std::array::from_fn(|i| parts.iter().map(|(v, k)| v[i] * k).sum())
}

/// The next square that way on the same face, unless that's off its edge.
fn along((f, r, c): Cell, (dr, dc): Dir, size: usize) -> Option<Cell> {
    let (r, c) = (r.checked_add_signed(dr)?, c.checked_add_signed(dc)?);
    (r < size && c < size).then_some((f, r, c))
}

/// The next square that way, round the edge if need be, and which way that's
/// going once there.
pub fn step(cell: Cell, dir: Dir, size: usize) -> (Cell, Dir) {
    if let Some(next) = along(cell, dir, size) {
        return (next, dir);
    }
    let (f, r, c) = cell;
    let (normal, right, up) = AXES[f];
    let heading = sum([(right, dir.1), (up, -dir.0), (normal, 0)]);
    // Over the edge, the way we were going is the new face's normal, and
    // we're going down the old one's. Places are in half squares from the
    // middle of the cube.
    let n = size as isize;
    let across = sum([(right, 2 * c as isize + 1 - n), (up, n - 1 - 2 * r as isize), (normal, n - 1)]);
    let face = AXES.iter().position(|a| a.0 == heading).expect("every way off a face is onto another");
    let (_, right, up) = AXES[face];
    let col = (dot(across, right) + n - 1) / 2;
    let row = (n - 1 - dot(across, up)) / 2;
    ((face, row as usize, col as usize), (dot(normal, up), -dot(normal, right)))
}

fn around(cell: Cell, size: usize) -> impl Iterator<Item = Cell> {
    DIRS.into_iter().map(move |d| step(cell, d, size).0)
}

/// The way an arrow points, on the face its head's on.
pub fn heading(arrow: &[Cell], size: usize) -> Dir {
    DIRS.into_iter()
        .map(|d| step(arrow[1], d, size))
        .find(|(cell, _)| *cell == arrow[0])
        .map_or((0, 1), |(_, dir)| dir)
}

/// The squares from (but not counting) `head` to the edge of its face.
fn ray(head: Cell, dir: Dir, size: usize) -> impl Iterator<Item = Cell> {
    std::iter::successors(along(head, dir, size), move |&at| along(at, dir, size))
}

/// The squares an arrow's head has to cross to reach the edge.
pub fn way_out(arrow: &[Cell], size: usize) -> Vec<Cell> {
    ray(arrow[0], heading(arrow, size), size).collect()
}

/// Which arrow's on each square.
struct Owners {
    size: usize,
    squares: Vec<Option<usize>>,
}

impl Owners {
    fn of(arrows: &[Squares], size: usize) -> Owners {
        let mut owners = Owners { size, squares: vec![None; FACES * size * size] };
        for (i, arrow) in arrows.iter().enumerate() {
            arrow.iter().for_each(|&cell| owners.set(cell, Some(i)));
        }
        owners
    }

    fn at(&self, (f, r, c): Cell) -> Option<usize> {
        self.squares[(f * self.size + r) * self.size + c]
    }

    fn set(&mut self, (f, r, c): Cell, to: Option<usize>) {
        self.squares[(f * self.size + r) * self.size + c] = to;
    }

    fn all_empty(&self, mut cells: impl Iterator<Item = Cell>) -> bool {
        cells.all(|cell| self.at(cell).is_none())
    }
}

/// A colour for each arrow, out of `count`: one no arrow beside it has, if it can.
pub fn inks(arrows: &[&Squares], size: usize, count: usize) -> Vec<usize> {
    let mut on = std::collections::HashMap::new();
    let mut inks = Vec::new();
    for (i, arrow) in arrows.iter().enumerate() {
        let mut beside = vec![0; count];
        for cell in arrow.iter().flat_map(|&cell| around(cell, size)) {
            if let Some(&ink) = on.get(&cell) {
                beside[ink] += 1;
            }
        }
        // Starting from a different one each time, so they're all used.
        let ink = (0..count).map(|k| (i + k) % count).min_by_key(|&ink| beside[ink]).unwrap_or(0);
        arrow.iter().for_each(|&cell| {
            on.insert(cell, ink);
        });
        inks.push(ink);
    }
    inks
}

/// Whether arrows can all be cleared, taking whichever's free each time.
pub fn clearable(arrows: &[Squares], size: usize) -> bool {
    let mut owners = Owners::of(arrows, size);
    let mut left: Vec<(&Squares, Vec<Cell>)> = arrows.iter().map(|a| (a, way_out(a, size))).collect();
    while !left.is_empty() {
        let before = left.len();
        left.retain(|(arrow, way)| {
            let free = owners.all_empty(way.iter().copied());
            if free {
                arrow.iter().for_each(|&cell| owners.set(cell, None));
            }
            !free
        });
        if left.len() == before {
            return false;
        }
    }
    true
}

/// Covers the cube with arrows of up to about `longest` squares that can all
/// be cleared: the fullest of a few tries, with the most round an edge and the
/// fewest free to go at once.
pub fn cover(size: usize, longest: usize, rng: &mut Rng) -> Vec<Squares> {
    (0..TRIES)
        .map(|_| {
            let mut arrows = lay(size, longest, rng);
            fill_gaps(&mut arrows, size);
            arrows
        })
        .min_by_key(|arrows| {
            let owners = Owners::of(arrows, size);
            let empty = owners.squares.iter().filter(|s| s.is_none()).count();
            let free = arrows.iter().filter(|a| owners.all_empty(way_out(a, size).into_iter())).count();
            let flat = arrows.iter().filter(|a| a.iter().all(|cell| cell.0 == a[0].0)).count();
            empty * 2 + free + flat
        })
        .unwrap_or_default()
}

/// Lays arrows one at a time, each with a clear way out past those already
/// down. So taking them up in the opposite order always works.
fn lay(size: usize, longest: usize, rng: &mut Rng) -> Vec<Squares> {
    let mut arrows: Vec<Squares> = Vec::new();
    let mut owners = Owners::of(&arrows, size);
    loop {
        // Heads with space behind them and a clear way out, and how far that is.
        let mut starts = Vec::new();
        for i in 0..FACES * size * size {
            let head = (i / size / size, i / size % size, i % size);
            for dir in DIRS {
                let (neck, _) = step(head, (-dir.0, -dir.1), size);
                if owners.all_empty([head, neck].into_iter().chain(ray(head, dir, size))) {
                    starts.push((head, neck, ray(head, dir, size).count()));
                }
            }
        }
        if starts.is_empty() {
            return arrows;
        }
        // The longer way out of two: more for later arrows to get in the way of.
        let (a, b) = (starts[rng.below(starts.len())], starts[rng.below(starts.len())]);
        let (head, neck, _) = if a.2 >= b.2 { a } else { b };
        let mut arrow = vec![head, neck];
        let own_way = way_out(&arrow, size);
        let length = 2 + rng.below(longest - 1);
        while arrow.len() < length {
            let open = |cell: &Cell| owners.at(*cell).is_none() && !arrow.contains(cell) && !own_way.contains(cell);
            let mut next: Vec<Cell> = around(arrow[arrow.len() - 1], size).filter(open).collect();
            rng.shuffle(&mut next);
            // Into the tightest corner, so as not to leave squares cut off,
            // but going round an edge counts for as much as two squares tighter.
            let face = arrow[arrow.len() - 1].0;
            let room = |&cell: &Cell| around(cell, size).filter(open).count() + if cell.0 == face { 2 } else { 0 };
            let Some(cell) = next.into_iter().min_by_key(room) else { break };
            arrow.push(cell);
        }
        arrow.iter().for_each(|&cell| owners.set(cell, Some(arrows.len())));
        arrows.push(arrow);
    }
}

/// Grows arrows' tails into empty squares, wherever the cube can still be cleared.
fn fill_gaps(arrows: &mut [Squares], size: usize) {
    let mut owners = Owners::of(arrows, size);
    loop {
        let mut grew = false;
        for i in 0..arrows.len() {
            let own_way = way_out(&arrows[i], size);
            for cell in around(arrows[i][arrows[i].len() - 1], size) {
                if owners.at(cell).is_some() || own_way.contains(&cell) {
                    continue;
                }
                arrows[i].push(cell);
                if clearable(arrows, size) {
                    owners.set(cell, Some(i));
                    grew = true;
                    break;
                }
                arrows[i].pop();
            }
        }
        if !grew {
            return;
        }
    }
}
