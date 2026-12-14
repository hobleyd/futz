//! A small worked example of each rule, for the rules page: a board with
//! just the digits and candidates that matter, and the step the rule's own
//! finder takes on it. The finder picks out the pattern and what it places or
//! crosses off, so the picture always agrees with what the rule does.
//!
//! A board is nine rows of nine tokens: a digit is a given, `.` an empty
//! cell whose candidates aren't shown, and `[37]` an empty cell with
//! candidates 3 and 7. `|` is ignored, for readability.

use super::board::Board;
use super::game::CellView;
use super::technique::{Info, Technique};
use super::techniques::find;
use super::{bit, digits, CELLS};
use serde::Serialize;

#[derive(Debug, Clone, Serialize)]
pub struct StepView {
    pub placements: Vec<(usize, u8)>,
    pub eliminations: Vec<(usize, u8)>,
    pub digits: Vec<u8>,
    pub houses: Vec<usize>,
    pub cells: Vec<usize>,
}

#[derive(Debug, Clone, Serialize)]
pub struct Example {
    pub technique: Info,
    pub cells: Vec<CellView>,
    pub step: StepView,
    /// What the example shows, in words.
    pub caption: &'static str,
}

/// The example for `technique`.
pub fn example(technique: Technique) -> Example {
    let (grid, caption) = source(technique);
    let board = parse(grid);
    let step = find(technique, &board).unwrap_or_else(|| panic!("{} example has no step", technique.name()));
    let cells = (0..CELLS)
        .map(|c| CellView {
            value: board.values[c],
            given: board.values[c] != 0,
            notes: digits(board.cands[c]).collect(),
            conflict: false,
        })
        .collect();
    Example {
        technique: technique.info(),
        cells,
        step: StepView {
            placements: step.placements,
            eliminations: step.eliminations,
            digits: step.digits,
            houses: step.houses,
            cells: step.cells,
        },
        caption,
    }
}

/// Reads an example board. Panics on a malformed one (they're fixed text,
/// checked by the tests).
pub(crate) fn parse(grid: &str) -> Board {
    let mut board = Board { values: [0; 81], cands: [0; 81] };
    let mut n = 0;
    let mut chars = grid.chars().filter(|c| !c.is_whitespace() && *c != '|');
    while let Some(ch) = chars.next() {
        assert!(n < CELLS, "example board too long");
        match ch {
            '.' => {}
            '1'..='9' => board.values[n] = ch as u8 - b'0',
            '[' => {
                for d in chars.by_ref().take_while(|&c| c != ']') {
                    board.cands[n] |= bit(d.to_digit(10).expect("candidate digit") as u8);
                }
            }
            _ => panic!("bad example token {ch}"),
        }
        n += 1;
    }
    assert_eq!(n, CELLS, "example board too short");
    board
}

fn source(technique: Technique) -> (&'static str, &'static str) {
    use Technique::*;
    match technique {
        FullHouse => (
            "
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            9  2  [4] | 7  5  1   | 6  3  8
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            ",
            "Row 5 has eight of its nine digits. The one missing is 4, so 4 goes in the empty cell.",
        ),
        NakedSingle => (
            "
            .  .  .   | .  2  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | 4  .  .   | .  .  .
            1  3  .   | .  [5] .  | .  .  8
            .  .  .   | .  .  7   | .  .  .
            .  .  .   | .  .  .   | .  .  .
            .  .  .   | .  6  .   | .  .  .
            .  .  .   | .  9  .   | .  .  .
            ",
            "The middle cell's row, column and box hold every digit but 5 between them, so 5 goes there.",
        ),
        HiddenSingle => (
            "
            [7] .  .  | .  .  .   | .  .  .
            3   .  .  | .  7  .   | .  .  .
            .   .  9  | .  .  .   | .  7  .
            .   .  .  | .  .  .   | .  .  .
            .   .  .  | .  .  .   | .  .  .
            .   7  .  | .  .  .   | .  .  .
            .   .  .  | .  .  .   | .  .  .
            .   .  7  | .  .  .   | .  .  .
            .   .  .  | .  .  .   | .  .  .
            ",
            "Box 1 needs a 7. The 7s in rows 2 and 3 and in columns 2 and 3 rule out every cell but one, so 7 goes there.",
        ),
        Pointing => (
            "
            [23] 8  [34] | .  .  .   | [37] .  [35]
            5    9  1    | .  .  .   | .    .  .
            .    6  .    | .  3  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            .    .  .    | .  .  .   | .    .  .
            ",
            "In box 1, 3 can only go in row 1: the 3 in row 3 rules out the box's bottom row. Wherever 3 goes in the box it's in row 1, so cross 3 off the rest of row 1.",
        ),
        Claiming => (
            "
            [45] [57] [47] | 1  2  3   | 6  8  9
            [35] .    .    | .  .  .   | .  .  .
            .    [59] .    | .  .  .   | .  .  .
            .    .    .    | .  .  .   | .  .  .
            .    .    .    | .  .  .   | .  .  .
            .    .    5    | .  .  .   | .  .  .
            .    .    .    | .  .  .   | .  .  .
            .    .    .    | .  .  .   | .  .  .
            .    .    .    | .  .  .   | .  .  .
            ",
            "Row 1 needs a 5, and the 5 in column 3 leaves it only two places, both in box 1. Wherever 5 goes in the row it's in box 1, so cross 5 off the box's other cells.",
        ),
        NakedPair => (
            "
            [135] [38] 4  | [38] 6  [578] | 2  [17] 9
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            .     .    .  | .    .  .     | .  .    .
            ",
            "Two cells in row 1 can each be only 3 or 8. They'll take 3 and 8 between them, so cross 3 and 8 off the rest of the row.",
        ),
        HiddenPair => (
            "
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            .  .      .     | .     .  .      | .     .  .
            5  [2347] [368] | [346] 9  [2678] | [468] 1  [34]
            ",
            "In row 9, 2 and 7 each fit in only the same two cells. Those cells must be 2 and 7, so cross off their other candidates.",
        ),
        NakedTriple => (
            "
            .  .  .  | .  [14]  .  | .  .  .
            .  .  .  | .  [127] .  | .  .  .
            .  .  .  | .  9     .  | .  .  .
            .  .  .  | .  [46]  .  | .  .  .
            .  .  .  | .  3     .  | .  .  .
            .  .  .  | .  8     .  | .  .  .
            .  .  .  | .  [2467] . | .  .  .
            .  .  .  | .  [16]  .  | .  .  .
            .  .  .  | .  5     .  | .  .  .
            ",
            "In column 5, three cells hold only 1, 4 and 6 between them (each has two of them). They'll take all three, so cross 1, 4 and 6 off the column's other cells.",
        ),
        HiddenTriple => (
            "
            .  .  .  | .     .      .     | .  .  .
            .  .  .  | .     .      .     | .  .  .
            .  .  .  | .     .      .     | .  .  .
            .  .  .  | [135] 7      [14]  | .  .  .
            .  .  .  | 2     [4589] [49]  | .  .  .
            .  .  .  | [19]  [389]  6     | .  .  .
            .  .  .  | .     .      .     | .  .  .
            .  .  .  | .     .      .     | .  .  .
            .  .  .  | .     .      .     | .  .  .
            ",
            "In box 5, 3, 5 and 8 fit in only the same three cells. Those cells hold 3, 5 and 8, so cross their other candidates off.",
        ),
        XWing => (
            "
            .  .  .     | .  .  .  | .     .  .
            .  .  [46]  | .  .  .  | [14]  .  .
            .  .  .     | .  .  .  | .     .  .
            .  .  [24]  | .  .  .  | .     .  .
            .  .  .     | .  .  .  | [45]  .  .
            .  .  .     | .  .  .  | .     .  .
            .  .  [48]  | .  .  .  | [49]  .  .
            .  .  .     | .  .  .  | .     .  .
            .  .  .     | .  .  .  | [34]  .  .
            ",
            "In rows 2 and 7, 4 fits only in columns 3 and 7. Either way round, the two rows put a 4 in both columns, so cross 4 off the rest of columns 3 and 7.",
        ),
        Skyscraper => (
            "
            .     .  .  | .     .  [69] | .  .  .
            [68]  .  .  | [36]  .  .    | .  .  .
            .     .  .  | .     .  .    | .  .  .
            .     .  .  | .     .  .    | .  .  .
            .     .  .  | .     .  .    | .  .  .
            .     .  .  | .     .  .    | .  .  .
            [56]  .  .  | .     .  [67] | .  .  .
            .     .  .  | [26]  .  .    | .  .  .
            .     .  .  | .     .  .    | .  .  .
            ",
            "Rows 2 and 7 each have two places for 6, one of them in column 1. Only one row can use column 1, so one of the other ends is 6. A cell that sees both of those ends can't be 6.",
        ),
        TwoStringKite => (
            "
            [27] .     .  | .  .  .  | .     .  .
            .    .     .  | .  .  .  | .     .  .
            .    [24]  .  | .  .  .  | [29]  .  .
            .    .     .  | .  .  .  | .     .  .
            .    .     .  | .  .  .  | .     .  .
            .    .     .  | .  .  .  | .     .  .
            .    .     .  | .  .  .  | .     .  .
            [23] .     .  | .  .  .  | [25]  .  .
            .    .     .  | .  .  .  | .     .  .
            ",
            "2 has two places in row 3 and two in column 1, and one of each is in box 1. They can't both be 2, so one of the far ends is. The cell that sees both far ends can't be 2.",
        ),
        XyWing => (
            "
            .  .     .  | .  .  .  | .      .  .
            .  [37]  .  | .  .  .  | [35]   .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  [57]  .  | .  .  .  | [458]  .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            ",
            "The pivot is 3 or 7. If it's 3, the pincer in its row is 5; if it's 7, the pincer in its column is 5. Either way one pincer is 5, so the cell that sees both can't be.",
        ),
        XyzWing => (
            "
            [37]  .      .     | .  .  .     | .  .  .
            .     [357]  [17]  | .  .  [57]  | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            .     .      .     | .  .  .     | .  .  .
            ",
            "The pivot is 3, 5 or 7. If it's 3, the pincer in its box is 7; if it's 5, the pincer in its row is 7; otherwise it's 7 itself. A cell that sees all three can't be 7.",
        ),
        Swordfish => (
            "
            .  [19]  .  | .  [59]  .  | .  .     .
            .  .     .  | .  .     .  | .  .     .
            .  [49]  .  | .  .     .  | .  .     .
            .  .     .  | .  .     .  | .  .     .
            .  .     .  | .  [39]  .  | .  [79]  .
            .  .     .  | .  .     .  | .  .     .
            .  .     .  | .  .     .  | .  .     .
            .  [69]  .  | .  .     .  | .  [29]  .
            .  .     .  | .  [89]  .  | .  .     .
            ",
            "In rows 1, 5 and 8, 9 fits only within columns 2, 5 and 8. The three rows put a 9 in each of those columns, so cross 9 off the rest of them.",
        ),
        UniqueRectangle => (
            "
            .  [48]  .  | .  .  .  | [48]   .  .
            .  .     .  | .  .  .  | .      .  .
            .  [48]  .  | .  .  .  | [148]  .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            .  .     .  | .  .  .  | .      .  .
            ",
            "Three corners can each be only 4 or 8. If the fourth were 4 or 8 too, the 4s and 8s could swap round the rectangle and the puzzle would have two solutions. So the fourth corner is neither.",
        ),
        NakedQuad => (
            "
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            [23]  [124]  5  | [36]  [347]  [68]  | 9  [1678]  [28]
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            .     .      .  | .     .      .     | .  .       .
            ",
            "In row 4, four cells hold only 2, 3, 6 and 8 between them. They'll take all four, so cross 2, 3, 6 and 8 off the row's other cells.",
        ),
        HiddenQuad => (
            "
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            [124]  9  [347]  | [13]  [1678]  [36]  | [16]  5  [238]
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            .      .  .      | .     .       .     | .     .  .
            ",
            "In row 6, 2, 4, 7 and 8 fit in only the same four cells. Those cells hold those four digits, so cross their other candidates off.",
        ),
        Jellyfish => (
            "
            .  [56]  .  | [25]  .  .  | .     .  .
            .  .     .  | .     .  .  | .     .  .
            .  .     .  | [59]  .  .  | [45]  .  .
            .  [59]  .  | .     .  .  | .     .  .
            .  .     .  | [56]  .  .  | .     .  .
            .  .     .  | .     .  .  | [57]  .  [15]
            .  .     .  | .     .  .  | .     .  .
            .  [35]  .  | .     .  .  | .     .  [58]
            .  .     .  | .     .  .  | [25]  .  .
            ",
            "In rows 1, 3, 6 and 8, 5 fits only within columns 2, 4, 7 and 9. The four rows put a 5 in each of those columns, so cross 5 off the rest of them.",
        ),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Each example shows its rule doing something: a digit placed, or a
    /// candidate crossed off.
    #[test]
    fn every_rule_has_a_working_example() {
        for t in Technique::ALL {
            let e = example(t);
            assert!(!e.step.placements.is_empty() || !e.step.eliminations.is_empty(), "{}", t.name());
            assert_eq!(e.cells.len(), CELLS);
        }
    }

    /// The board never contradicts itself: no digit twice in a house, and no
    /// candidate a given in the same house rules out.
    #[test]
    fn examples_are_consistent() {
        use super::super::{HOUSES, PEERS};
        for t in Technique::ALL {
            let b = parse(source(t).0);
            for house in HOUSES.iter() {
                let mut seen = 0u16;
                for &c in house {
                    let v = b.values[c];
                    if v != 0 {
                        assert_eq!(seen & bit(v), 0, "{}: {v} twice in a house", t.name());
                        seen |= bit(v);
                    }
                }
            }
            for c in 0..CELLS {
                for &p in &PEERS[c] {
                    if b.values[p] != 0 {
                        assert!(!b.has(c, b.values[p]), "{}: cell {c} has candidate {} a peer holds", t.name(), b.values[p]);
                    }
                }
            }
        }
    }

    /// The step each example shows (what a reader is told).
    #[test]
    fn examples_show_what_their_captions_say() {
        let rc = |r: usize, c: usize| (r - 1) * 9 + (c - 1);
        let check = |t: Technique, placements: Vec<(usize, u8)>, eliminations: Vec<(usize, u8)>| {
            let e = example(t);
            let mut got = e.step.eliminations.clone();
            got.sort();
            let mut want = eliminations;
            want.sort();
            assert_eq!(e.step.placements, placements, "{} placements", t.name());
            assert_eq!(got, want, "{} eliminations", t.name());
        };
        use Technique::*;
        check(FullHouse, vec![(rc(5, 3), 4)], vec![]);
        check(NakedSingle, vec![(rc(5, 5), 5)], vec![]);
        check(HiddenSingle, vec![(rc(1, 1), 7)], vec![]);
        check(Pointing, vec![], vec![(rc(1, 7), 3), (rc(1, 9), 3)]);
        check(Claiming, vec![], vec![(rc(2, 1), 5), (rc(3, 2), 5)]);
        check(NakedPair, vec![], vec![(rc(1, 1), 3), (rc(1, 6), 8)]);
        check(HiddenPair, vec![], vec![(rc(9, 2), 3), (rc(9, 2), 4), (rc(9, 6), 6), (rc(9, 6), 8)]);
        check(NakedTriple, vec![], vec![(rc(2, 5), 1), (rc(7, 5), 4), (rc(7, 5), 6)]);
        check(HiddenTriple, vec![], vec![(rc(4, 4), 1), (rc(5, 5), 4), (rc(5, 5), 9), (rc(6, 5), 9)]);
        check(XWing, vec![], vec![(rc(4, 3), 4), (rc(5, 7), 4), (rc(9, 7), 4)]);
        check(Skyscraper, vec![], vec![(rc(1, 6), 6), (rc(8, 4), 6)]);
        check(TwoStringKite, vec![], vec![(rc(8, 7), 2)]);
        check(XyWing, vec![], vec![(rc(6, 7), 5)]);
        check(XyzWing, vec![], vec![(rc(2, 3), 7)]);
        check(Swordfish, vec![], vec![(rc(3, 2), 9), (rc(9, 5), 9)]);
        check(UniqueRectangle, vec![], vec![(rc(3, 7), 4), (rc(3, 7), 8)]);
        check(NakedQuad, vec![], vec![(rc(4, 2), 2), (rc(4, 5), 3), (rc(4, 8), 6), (rc(4, 8), 8)]);
        check(HiddenQuad, vec![], vec![(rc(6, 1), 1), (rc(6, 3), 3), (rc(6, 5), 1), (rc(6, 5), 6), (rc(6, 9), 3)]);
        check(Jellyfish, vec![], vec![(rc(4, 2), 5), (rc(5, 4), 5), (rc(9, 7), 5)]);
    }
}
