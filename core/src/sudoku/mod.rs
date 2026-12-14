//! Sudoku.
//!
//! - `board`: digits plus each empty cell's candidates
//! - `solver`: brute force, for the solution and to check it is the only one
//! - `technique` + `techniques`: the rules a person solves with, and finders
//!   for each that report a `Step`
//! - `grade`: solving the way a person would, simplest rule first; a puzzle's
//!   category is the hardest rule that took
//! - `generate` + `bank`: new puzzles, and a graded bank of them per rule
//! - `game`: a puzzle being played: entries, notes, undo, hints
//! - `example`: a small worked example of each rule, for the rules page
//!
//! Cells are numbered 0..81 across the rows. Houses (the 27 rows, columns and
//! boxes that must each hold 1–9) are numbered rows 0..9, columns 9..18,
//! boxes 18..27. Digit `d` is bit `d` of a candidate mask.

pub mod bank;
pub mod board;
pub mod example;
pub mod game;
pub mod generate;
pub mod grade;
pub mod solver;
pub mod technique;
pub mod techniques;

#[cfg(test)]
mod tests;

pub const CELLS: usize = 81;
/// Every digit as a candidate mask.
pub const ALL: u16 = 0b11_1111_1110;

pub const fn row_of(cell: usize) -> usize {
    cell / 9
}

pub const fn col_of(cell: usize) -> usize {
    cell % 9
}

pub const fn box_of(cell: usize) -> usize {
    (cell / 27) * 3 + (cell % 9) / 3
}

pub const fn bit(d: u8) -> u16 {
    1 << d
}

const fn build_houses() -> [[usize; 9]; 27] {
    let mut houses = [[0usize; 9]; 27];
    let mut i = 0;
    while i < 9 {
        let mut j = 0;
        while j < 9 {
            houses[i][j] = i * 9 + j;
            houses[9 + i][j] = j * 9 + i;
            let (br, bc) = ((i / 3) * 3, (i % 3) * 3);
            houses[18 + i][j] = (br + j / 3) * 9 + bc + j % 3;
            j += 1;
        }
        i += 1;
    }
    houses
}

/// The cells of each house: rows 0..9, columns 9..18, boxes 18..27.
pub static HOUSES: [[usize; 9]; 27] = build_houses();

const fn build_peers() -> [[usize; 20]; 81] {
    let mut peers = [[0usize; 20]; 81];
    let mut c = 0;
    while c < 81 {
        let mut n = 0;
        let mut o = 0;
        while o < 81 {
            if o != c && (row_of(o) == row_of(c) || col_of(o) == col_of(c) || box_of(o) == box_of(c)) {
                peers[c][n] = o;
                n += 1;
            }
            o += 1;
        }
        c += 1;
    }
    peers
}

/// The 20 other cells that share a row, column or box with each cell.
pub static PEERS: [[usize; 20]; 81] = build_peers();

/// Whether two different cells share a house.
pub fn sees(a: usize, b: usize) -> bool {
    a != b && (row_of(a) == row_of(b) || col_of(a) == col_of(b) || box_of(a) == box_of(b))
}

/// The three houses a cell is in.
pub fn houses_of(cell: usize) -> [usize; 3] {
    [row_of(cell), 9 + col_of(cell), 18 + box_of(cell)]
}

/// "row 3", "column 7", "box 5" (counting from 1, as a person does).
pub fn house_name(house: usize) -> String {
    match house {
        0..=8 => format!("row {}", house + 1),
        9..=17 => format!("column {}", house - 8),
        _ => format!("box {}", house - 17),
    }
}

/// The digits in a candidate mask, in order.
pub fn digits(mask: u16) -> impl Iterator<Item = u8> {
    (1..=9u8).filter(move |&d| mask & bit(d) != 0)
}

/// The only digit in a single-candidate mask.
pub fn only_digit(mask: u16) -> u8 {
    mask.trailing_zeros() as u8
}

/// Every way of choosing `k` of `items`, in order.
pub fn combinations<T: Copy>(items: &[T], k: usize) -> Vec<Vec<T>> {
    fn go<T: Copy>(items: &[T], k: usize, start: usize, current: &mut Vec<T>, out: &mut Vec<Vec<T>>) {
        if current.len() == k {
            out.push(current.clone());
            return;
        }
        for i in start..items.len() {
            if items.len() - i < k - current.len() {
                break;
            }
            current.push(items[i]);
            go(items, k, i + 1, current, out);
            current.pop();
        }
    }
    let mut out = Vec::new();
    if k <= items.len() {
        go(items, k, 0, &mut Vec::with_capacity(k), &mut out);
    }
    out
}

/// Reads 81 cells as digits, with `0` or `.` for an empty cell. Whitespace is
/// ignored, so a grid pasted as nine lines reads too.
pub fn parse(text: &str) -> crate::error::Result<[u8; 81]> {
    let mut values = [0u8; 81];
    let mut n = 0;
    for ch in text.chars().filter(|c| !c.is_whitespace() && !matches!(c, '|' | '-' | '+')) {
        let v = match ch {
            '.' | '0' | '_' | '*' => 0,
            '1'..='9' => ch as u8 - b'0',
            _ => return Err(crate::error::Error::new(format!("“{ch}” isn't a digit or a dot"))),
        };
        if n == 81 {
            return Err(crate::error::Error::new("That's more than 81 cells."));
        }
        values[n] = v;
        n += 1;
    }
    if n != 81 {
        return Err(crate::error::Error::new(format!("A sudoku has 81 cells; that's {n}.")));
    }
    Ok(values)
}

/// 81 characters, `.` for an empty cell.
pub fn format(values: &[u8]) -> String {
    values.iter().map(|&v| if v == 0 { '.' } else { (b'0' + v) as char }).collect()
}
