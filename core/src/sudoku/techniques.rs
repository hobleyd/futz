//! A finder for each rule. Each looks at a board and returns the first place
//! the rule makes progress (a digit placed, or at least one candidate crossed
//! off), or `None`. Finders never guess, so a step is always sound.

use super::board::Board;
use super::technique::{Step, Technique};
use super::{bit, box_of, col_of, combinations, digits, only_digit, row_of, sees, CELLS, HOUSES};

/// Finds a step for `technique`.
pub fn find(technique: Technique, b: &Board) -> Option<Step> {
    use Technique::*;
    match technique {
        FullHouse => full_house(b),
        NakedSingle => naked_single(b),
        HiddenSingle => hidden_single(b),
        Pointing => pointing(b),
        Claiming => claiming(b),
        NakedPair => naked_subset(b, 2, NakedPair),
        HiddenPair => hidden_subset(b, 2, HiddenPair),
        NakedTriple => naked_subset(b, 3, NakedTriple),
        HiddenTriple => hidden_subset(b, 3, HiddenTriple),
        XWing => fish(b, 2, XWing),
        Skyscraper => skyscraper(b),
        TwoStringKite => two_string_kite(b),
        XyWing => xy_wing(b),
        XyzWing => xyz_wing(b),
        Swordfish => fish(b, 3, Swordfish),
        UniqueRectangle => unique_rectangle(b),
        NakedQuad => naked_subset(b, 4, NakedQuad),
        HiddenQuad => hidden_subset(b, 4, HiddenQuad),
        Jellyfish => fish(b, 4, Jellyfish),
    }
}

/// The easiest step available, trying each rule in turn.
pub fn next_step(b: &Board) -> Option<Step> {
    Technique::ALL.iter().find_map(|&t| find(t, b))
}

/// Houses in the order a person scans for singles: boxes, then rows, then columns.
const SCAN: [usize; 27] = {
    let mut order = [0usize; 27];
    let mut i = 0;
    while i < 27 {
        order[i] = (i + 18) % 27;
        i += 1;
    }
    order
};

fn empties(b: &Board, house: usize) -> Vec<usize> {
    HOUSES[house].iter().copied().filter(|&c| b.values[c] == 0).collect()
}

/// Every empty cell with `d` that sees all of `cells` (and isn't one of them).
fn seeing_all(b: &Board, d: u8, cells: &[usize]) -> Vec<(usize, u8)> {
    (0..CELLS)
        .filter(|&c| b.has(c, d) && !cells.contains(&c) && cells.iter().all(|&p| sees(c, p)))
        .map(|c| (c, d))
        .collect()
}

fn full_house(b: &Board) -> Option<Step> {
    for h in SCAN {
        let e = empties(b, h);
        if e.len() == 1 && b.cands[e[0]].count_ones() == 1 {
            let d = only_digit(b.cands[e[0]]);
            return Some(Step::place(Technique::FullHouse, e[0], d).houses(vec![h]));
        }
    }
    None
}

fn naked_single(b: &Board) -> Option<Step> {
    (0..CELLS)
        .find(|&c| b.values[c] == 0 && b.cands[c].count_ones() == 1)
        .map(|c| Step::place(Technique::NakedSingle, c, only_digit(b.cands[c])))
}

fn hidden_single(b: &Board) -> Option<Step> {
    for h in SCAN {
        for d in 1..=9 {
            let p = b.positions(h, d);
            if p.len() == 1 && !b.placed_in(h, d) {
                return Some(Step::place(Technique::HiddenSingle, p[0], d).houses(vec![h]));
            }
        }
    }
    None
}

fn pointing(b: &Board) -> Option<Step> {
    for bx in 18..27 {
        for d in 1..=9 {
            let p = b.positions(bx, d);
            if p.len() < 2 {
                continue;
            }
            for line in [row_of(p[0]), 9 + col_of(p[0])] {
                if !p.iter().all(|&c| HOUSES[line].contains(&c)) {
                    continue;
                }
                let elims: Vec<_> = HOUSES[line].iter().copied().filter(|&c| box_of(c) + 18 != bx && b.has(c, d)).map(|c| (c, d)).collect();
                if !elims.is_empty() {
                    return Some(Step::eliminate(Technique::Pointing, elims).houses(vec![bx, line]).cells(p).digits(vec![d]));
                }
            }
        }
    }
    None
}

fn claiming(b: &Board) -> Option<Step> {
    for line in 0..18 {
        for d in 1..=9 {
            let p = b.positions(line, d);
            if p.len() < 2 {
                continue;
            }
            let bx = 18 + box_of(p[0]);
            if !p.iter().all(|&c| box_of(c) + 18 == bx) {
                continue;
            }
            let elims: Vec<_> = HOUSES[bx].iter().copied().filter(|&c| !HOUSES[line].contains(&c) && b.has(c, d)).map(|c| (c, d)).collect();
            if !elims.is_empty() {
                return Some(Step::eliminate(Technique::Claiming, elims).houses(vec![line, bx]).cells(p).digits(vec![d]));
            }
        }
    }
    None
}

fn naked_subset(b: &Board, n: usize, technique: Technique) -> Option<Step> {
    for h in SCAN {
        let e = empties(b, h);
        if e.len() <= n {
            continue;
        }
        let small: Vec<usize> = e.iter().copied().filter(|&c| (2..=n as u32).contains(&b.cands[c].count_ones())).collect();
        for set in combinations(&small, n) {
            let mask = set.iter().fold(0u16, |m, &c| m | b.cands[c]);
            if mask.count_ones() as usize != n {
                continue;
            }
            let elims: Vec<_> = e
                .iter()
                .filter(|c| !set.contains(c))
                .flat_map(|&c| digits(b.cands[c] & mask).map(move |d| (c, d)))
                .collect();
            if !elims.is_empty() {
                return Some(Step::eliminate(technique, elims).houses(vec![h]).cells(set).digits(digits(mask).collect()));
            }
        }
    }
    None
}

fn hidden_subset(b: &Board, n: usize, technique: Technique) -> Option<Step> {
    for h in SCAN {
        let e = empties(b, h);
        if e.len() <= n {
            continue;
        }
        // Digits still to place here, with their positions as a mask over e.
        let mut where_: Vec<(u8, u16)> = Vec::new();
        for d in 1..=9 {
            let m = e.iter().enumerate().filter(|(_, &c)| b.has(c, d)).fold(0u16, |m, (i, _)| m | (1 << i));
            if (2..=n as u32).contains(&m.count_ones()) {
                where_.push((d, m));
            }
        }
        for set in combinations(&where_, n) {
            let cells_mask = set.iter().fold(0u16, |m, &(_, p)| m | p);
            if cells_mask.count_ones() as usize != n {
                continue;
            }
            let keep = set.iter().fold(0u16, |m, &(d, _)| m | bit(d));
            let cells: Vec<usize> = (0..e.len()).filter(|i| cells_mask & (1 << i) != 0).map(|i| e[i]).collect();
            let elims: Vec<_> = cells.iter().flat_map(|&c| digits(b.cands[c] & !keep).map(move |d| (c, d))).collect();
            if !elims.is_empty() {
                return Some(Step::eliminate(technique, elims).houses(vec![h]).cells(cells).digits(digits(keep).collect()));
            }
        }
    }
    None
}

/// The cell where line `i` meets cross-line `j`; rows cross columns when
/// `by_rows`, columns cross rows otherwise.
fn at(by_rows: bool, i: usize, j: usize) -> usize {
    if by_rows {
        i * 9 + j
    } else {
        j * 9 + i
    }
}

/// Where `d` can go along line `i`, as a mask of cross-line indices.
fn line_mask(b: &Board, by_rows: bool, i: usize, d: u8) -> u16 {
    (0..9).filter(|&j| b.has(at(by_rows, i, j), d)).fold(0, |m, j| m | (1 << j))
}

/// X-Wing (2), Swordfish (3), Jellyfish (4).
fn fish(b: &Board, n: usize, technique: Technique) -> Option<Step> {
    for d in 1..=9 {
        for by_rows in [true, false] {
            let lines: Vec<(usize, u16)> = (0..9)
                .map(|i| (i, line_mask(b, by_rows, i, d)))
                .filter(|&(_, m)| (2..=n as u32).contains(&m.count_ones()))
                .collect();
            for set in combinations(&lines, n) {
                let cover = set.iter().fold(0u16, |m, &(_, p)| m | p);
                if cover.count_ones() as usize != n {
                    continue;
                }
                let base: Vec<usize> = set.iter().map(|&(i, _)| i).collect();
                let mut elims = Vec::new();
                for j in (0..9).filter(|j| cover & (1 << j) != 0) {
                    for i in (0..9).filter(|i| !base.contains(i)) {
                        let c = at(by_rows, i, j);
                        if b.has(c, d) {
                            elims.push((c, d));
                        }
                    }
                }
                if !elims.is_empty() {
                    let houses = base.iter().map(|&i| if by_rows { i } else { 9 + i }).collect();
                    let cells = base
                        .iter()
                        .flat_map(|&i| (0..9).map(move |j| at(by_rows, i, j)))
                        .filter(|&c| b.has(c, d))
                        .collect();
                    return Some(Step::eliminate(technique, elims).houses(houses).cells(cells).digits(vec![d]));
                }
            }
        }
    }
    None
}

/// Lines (as `(line index, its two cells)`) where `d` has exactly two places.
fn conjugate_lines(b: &Board, by_rows: bool, d: u8) -> Vec<(usize, [usize; 2])> {
    (0..9)
        .filter_map(|i| {
            let cells: Vec<usize> = (0..9).map(|j| at(by_rows, i, j)).filter(|&c| b.has(c, d)).collect();
            (cells.len() == 2).then(|| (i, [cells[0], cells[1]]))
        })
        .collect()
}

fn skyscraper(b: &Board) -> Option<Step> {
    for d in 1..=9 {
        for by_rows in [true, false] {
            let cross = |c: usize| if by_rows { col_of(c) } else { row_of(c) };
            let lines = conjugate_lines(b, by_rows, d);
            for pair in combinations(&lines, 2) {
                let (a, bb) = (pair[0].1, pair[1].1);
                for (ai, bi) in [(0, 0), (0, 1), (1, 0), (1, 1)] {
                    // a[ai] and bb[bi] share a cross-line; the other two are the ends.
                    let (ea, eb) = (a[1 - ai], bb[1 - bi]);
                    if cross(a[ai]) != cross(bb[bi]) || cross(ea) == cross(eb) {
                        continue;
                    }
                    let elims = seeing_all(b, d, &[ea, eb]);
                    if !elims.is_empty() {
                        let houses = vec![if by_rows { pair[0].0 } else { 9 + pair[0].0 }, if by_rows { pair[1].0 } else { 9 + pair[1].0 }];
                        return Some(Step::eliminate(Technique::Skyscraper, elims).houses(houses).cells(vec![a[0], a[1], bb[0], bb[1]]).digits(vec![d]));
                    }
                }
            }
        }
    }
    None
}

fn two_string_kite(b: &Board) -> Option<Step> {
    for d in 1..=9 {
        let rows = conjugate_lines(b, true, d);
        let cols = conjugate_lines(b, false, d);
        for &(r, rc) in &rows {
            for &(c, cc) in &cols {
                if rc.iter().any(|x| cc.contains(x)) {
                    continue;
                }
                for ri in 0..2 {
                    for ci in 0..2 {
                        if box_of(rc[ri]) != box_of(cc[ci]) {
                            continue;
                        }
                        let (er, ec) = (rc[1 - ri], cc[1 - ci]);
                        let elims = seeing_all(b, d, &[er, ec]);
                        if !elims.is_empty() {
                            return Some(
                                Step::eliminate(Technique::TwoStringKite, elims)
                                    .houses(vec![r, 9 + c])
                                    .cells(vec![rc[0], rc[1], cc[0], cc[1]])
                                    .digits(vec![d]),
                            );
                        }
                    }
                }
            }
        }
    }
    None
}

fn xy_wing(b: &Board) -> Option<Step> {
    let bivalue: Vec<usize> = (0..CELLS).filter(|&c| b.cands[c].count_ones() == 2).collect();
    for &pivot in &bivalue {
        let pm = b.cands[pivot];
        let wings: Vec<usize> = bivalue.iter().copied().filter(|&c| sees(c, pivot) && (b.cands[c] & pm).count_ones() == 1).collect();
        for pair in combinations(&wings, 2) {
            let (p1, p2) = (pair[0], pair[1]);
            let (m1, m2) = (b.cands[p1], b.cands[p2]);
            let z = m1 & m2;
            if z.count_ones() != 1 || z & pm != 0 || (m1 & pm) == (m2 & pm) {
                continue;
            }
            let zd = only_digit(z);
            let elims = seeing_all(b, zd, &[p1, p2]);
            if !elims.is_empty() {
                return Some(Step::eliminate(Technique::XyWing, elims).cells(vec![pivot, p1, p2]).digits(vec![zd]));
            }
        }
    }
    None
}

fn xyz_wing(b: &Board) -> Option<Step> {
    for pivot in (0..CELLS).filter(|&c| b.cands[c].count_ones() == 3) {
        let pm = b.cands[pivot];
        let wings: Vec<usize> =
            (0..CELLS).filter(|&c| sees(c, pivot) && b.cands[c].count_ones() == 2 && b.cands[c] & !pm == 0).collect();
        for pair in combinations(&wings, 2) {
            let (p1, p2) = (pair[0], pair[1]);
            let (m1, m2) = (b.cands[p1], b.cands[p2]);
            let z = m1 & m2;
            if m1 == m2 || z.count_ones() != 1 {
                continue;
            }
            let zd = only_digit(z);
            let elims = seeing_all(b, zd, &[pivot, p1, p2]);
            if !elims.is_empty() {
                return Some(Step::eliminate(Technique::XyzWing, elims).cells(vec![pivot, p1, p2]).digits(vec![zd]));
            }
        }
    }
    None
}

/// Type 1: three corners with just {A, B}, the fourth with more.
fn unique_rectangle(b: &Board) -> Option<Step> {
    for r1 in 0..9 {
        for r2 in r1 + 1..9 {
            for c1 in 0..9 {
                for c2 in c1 + 1..9 {
                    // Exactly two boxes: same band or same stack, not both.
                    if (r1 / 3 == r2 / 3) == (c1 / 3 == c2 / 3) {
                        continue;
                    }
                    let corners = [r1 * 9 + c1, r1 * 9 + c2, r2 * 9 + c1, r2 * 9 + c2];
                    if corners.iter().any(|&c| b.values[c] != 0) {
                        continue;
                    }
                    for odd in 0..4 {
                        let others: Vec<usize> = (0..4).filter(|&i| i != odd).map(|i| corners[i]).collect();
                        let m = b.cands[others[0]];
                        if m.count_ones() != 2 || others.iter().any(|&c| b.cands[c] != m) {
                            continue;
                        }
                        let fourth = corners[odd];
                        if b.cands[fourth] & m != m || b.cands[fourth] == m {
                            continue;
                        }
                        let elims = digits(m).map(|d| (fourth, d)).collect();
                        return Some(Step::eliminate(Technique::UniqueRectangle, elims).cells(corners.to_vec()).digits(digits(m).collect()));
                    }
                }
            }
        }
    }
    None
}
