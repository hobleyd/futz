//! One face of the cube: arrows on a square grid, and covering a face with
//! them so that it can be cleared.
//!
//! Taking an arrow away only ever makes space, so no order of play can get
//! stuck on a face that can be cleared at all.

use crate::rng::Rng;

/// (row, column), from the top left.
pub type Cell = (usize, usize);

/// An arrow's squares, head first. Always two or more: the head points away
/// from the second.
pub type Arrow = Vec<Cell>;

/// Faces to try, keeping the best.
const TRIES: usize = 40;

/// The way an arrow points, as (rows, columns).
pub fn heading(arrow: &[Cell]) -> (isize, isize) {
    let ((r0, c0), (r1, c1)) = (arrow[0], arrow[1]);
    (r0 as isize - r1 as isize, c0 as isize - c1 as isize)
}

fn step((r, c): Cell, (dr, dc): (isize, isize), size: usize) -> Option<Cell> {
    let (r, c) = (r.checked_add_signed(dr)?, c.checked_add_signed(dc)?);
    (r < size && c < size).then_some((r, c))
}

/// The squares from (but not counting) `head` to the edge.
fn ray(head: Cell, dir: (isize, isize), size: usize) -> impl Iterator<Item = Cell> {
    std::iter::successors(step(head, dir, size), move |&at| step(at, dir, size))
}

/// The squares an arrow's head has to cross to reach the edge.
pub fn way_out(arrow: &[Cell], size: usize) -> Vec<Cell> {
    ray(arrow[0], heading(arrow), size).collect()
}

/// Whether arrows can all be cleared, taking whichever's free each time.
pub fn clearable(arrows: &[Arrow], size: usize) -> bool {
    let mut left: Vec<&Arrow> = arrows.iter().collect();
    while !left.is_empty() {
        let free: Vec<bool> = left.iter().map(|a| is_free(a, &left, size)).collect();
        if !free.contains(&true) {
            return false;
        }
        let mut free = free.into_iter();
        left.retain(|_| !free.next().unwrap());
    }
    true
}

fn is_free(arrow: &Arrow, all: &[&Arrow], size: usize) -> bool {
    way_out(arrow, size).iter().all(|cell| !all.iter().any(|a| a.contains(cell)))
}

/// Covers a face with arrows of up to about `longest` squares that can all be
/// cleared: the fullest of a few tries, with the fewest free to go at once.
pub fn cover(size: usize, longest: usize, rng: &mut Rng) -> Vec<Arrow> {
    (0..TRIES)
        .map(|_| {
            let mut arrows = lay(size, longest, rng);
            fill_gaps(&mut arrows, size);
            arrows
        })
        .min_by_key(|arrows| {
            let all: Vec<&Arrow> = arrows.iter().collect();
            let covered: usize = arrows.iter().map(Vec::len).sum();
            let free = arrows.iter().filter(|a| is_free(a, &all, size)).count();
            (size * size - covered) * 2 + free
        })
        .unwrap_or_default()
}

/// Lays arrows one at a time, each with a clear way out past those already
/// down. So taking them up in the opposite order always works.
fn lay(size: usize, longest: usize, rng: &mut Rng) -> Vec<Arrow> {
    let mut taken = vec![vec![false; size]; size];
    let mut arrows = Vec::new();
    loop {
        let mut starts = Vec::new();
        for r in 0..size {
            for c in 0..size {
                for (dr, dc) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let Some(neck) = step((r, c), (-dr, -dc), size) else { continue };
                    if !taken[r][c] && !taken[neck.0][neck.1] && ray((r, c), (dr, dc), size).all(|(r, c)| !taken[r][c]) {
                        starts.push(((r, c), neck, ray((r, c), (dr, dc), size).count()));
                    }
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
            let tail = arrow[arrow.len() - 1];
            let open = |cell: &Cell, arrow: &Arrow| !taken[cell.0][cell.1] && !arrow.contains(cell) && !own_way.contains(cell);
            let mut next: Vec<Cell> = around(tail, size).filter(|cell| open(cell, &arrow)).collect();
            rng.shuffle(&mut next);
            // Into the tightest corner, so as not to leave squares cut off.
            let Some(cell) = next.into_iter().min_by_key(|&cell| around(cell, size).filter(|n| open(n, &arrow)).count()) else { break };
            arrow.push(cell);
        }
        for &(r, c) in &arrow {
            taken[r][c] = true;
        }
        arrows.push(arrow);
    }
}

fn around(cell: Cell, size: usize) -> impl Iterator<Item = Cell> {
    [(-1, 0), (1, 0), (0, -1), (0, 1)].into_iter().filter_map(move |d| step(cell, d, size))
}

/// Grows arrows' tails into empty squares, wherever the face can still be cleared.
fn fill_gaps(arrows: &mut [Arrow], size: usize) {
    loop {
        let mut grew = false;
        for i in 0..arrows.len() {
            let tail = arrows[i][arrows[i].len() - 1];
            let own_way = way_out(&arrows[i], size);
            for cell in around(tail, size) {
                if own_way.contains(&cell) || arrows.iter().any(|a| a.contains(&cell)) {
                    continue;
                }
                arrows[i].push(cell);
                if clearable(arrows, size) {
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
