//! The seven tetrominoes, each in every orientation it has: 19 shapes in all
//! (an O looks the same every way round; an I, S or Z two ways; the rest four).

use serde::Serialize;
use std::sync::OnceLock;

/// A tetromino's letter, which also picks its colour.
pub const KINDS: [char; 7] = ['I', 'O', 'T', 'S', 'Z', 'J', 'L'];

/// Each kind drawn one way, `#` for a block.
const BASE: [&[&str]; 7] = [
    &["####"],
    &["##", "##"],
    &["###", ".#."],
    &[".##", "##."],
    &["##.", ".##"],
    &["#..", "###"],
    &["..#", "###"],
];

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Shape {
    /// Index into `KINDS`.
    pub kind: usize,
    /// `(row, column)` of each block, from the top-left of its bounding box.
    pub cells: Vec<(usize, usize)>,
    pub rows: usize,
    pub cols: usize,
}

fn normalise(mut cells: Vec<(i32, i32)>) -> Vec<(usize, usize)> {
    let r0 = cells.iter().map(|c| c.0).min().unwrap_or(0);
    let c0 = cells.iter().map(|c| c.1).min().unwrap_or(0);
    for c in &mut cells {
        *c = (c.0 - r0, c.1 - c0);
    }
    cells.sort();
    cells.into_iter().map(|(r, c)| (r as usize, c as usize)).collect()
}

fn shape(kind: usize, cells: Vec<(usize, usize)>) -> Shape {
    let rows = cells.iter().map(|c| c.0).max().unwrap_or(0) + 1;
    let cols = cells.iter().map(|c| c.1).max().unwrap_or(0) + 1;
    Shape { kind, cells, rows, cols }
}

/// Every shape, kind by kind.
pub fn all() -> &'static [Shape] {
    static ALL: OnceLock<Vec<Shape>> = OnceLock::new();
    ALL.get_or_init(|| {
        let mut out: Vec<Shape> = Vec::new();
        for (kind, rows) in BASE.iter().enumerate() {
            let mut cells: Vec<(i32, i32)> = Vec::new();
            for (r, line) in rows.iter().enumerate() {
                for (c, ch) in line.chars().enumerate() {
                    if ch == '#' {
                        cells.push((r as i32, c as i32));
                    }
                }
            }
            for _ in 0..4 {
                let s = shape(kind, normalise(cells.clone()));
                if !out.contains(&s) {
                    out.push(s);
                }
                // A quarter turn clockwise.
                cells = cells.iter().map(|&(r, c)| (c, -r)).collect();
            }
        }
        out
    })
}

/// The shapes of one kind.
pub fn of_kind(kind: usize) -> impl Iterator<Item = usize> {
    all().iter().enumerate().filter(move |(_, s)| s.kind == kind).map(|(i, _)| i)
}
