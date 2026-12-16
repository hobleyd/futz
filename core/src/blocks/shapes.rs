//! The pieces, each in every orientation it has: the seven tetrominoes (19
//! ways round: an O looks the same every way, an I, S or Z two ways, the rest
//! four), and some smaller and bigger ones: a three-block corner (4), lines of
//! five, three and two (2 each), two blocks touching at a corner (2), a 3 × 3
//! square (1), and a big corner, three blocks along each side (4). 36 shapes in
//! all.

use serde::Serialize;
use std::sync::OnceLock;

/// A kind of piece. Its index in `KINDS` picks its colour.
pub struct Kind {
    /// A short code: a tetromino's letter, or one of the others'.
    pub code: &'static str,
    pub name: &'static str,
    /// Drawn one way round, `#` for a block.
    pub base: &'static [&'static str],
}

pub const KINDS: [Kind; 14] = [
    Kind { code: "I", name: "I", base: &["####"] },
    Kind { code: "O", name: "O", base: &["##", "##"] },
    Kind { code: "T", name: "T", base: &["###", ".#."] },
    Kind { code: "S", name: "S", base: &[".##", "##."] },
    Kind { code: "Z", name: "Z", base: &["##.", ".##"] },
    Kind { code: "J", name: "J", base: &["#..", "###"] },
    Kind { code: "L", name: "L", base: &["..#", "###"] },
    Kind { code: "V", name: "corner", base: &["#.", "##"] },
    Kind { code: "I5", name: "line of five", base: &["#####"] },
    Kind { code: "I3", name: "line of three", base: &["###"] },
    Kind { code: "I2", name: "line of two", base: &["##"] },
    Kind { code: "X", name: "diagonal pair", base: &["#.", ".#"] },
    Kind { code: "O3", name: "big square", base: &["###", "###", "###"] },
    Kind { code: "V5", name: "big corner", base: &["#..", "#..", "###"] },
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
        for (kind, k) in KINDS.iter().enumerate() {
            let mut cells: Vec<(i32, i32)> = Vec::new();
            for (r, line) in k.base.iter().enumerate() {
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
