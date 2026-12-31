use super::board::Board;
use super::game::{Game, HintKind, Source};
use super::generate::generate;
use super::grade::{check, grade};
use super::technique::{Step, Technique};
use super::techniques::{find, next_step};
use super::*;
use crate::rng::Rng;

/// A well-known puzzle (Project Euler 96, grid 1): singles only.
const EASY: &str = "003020600900305001001806400008102900700000008006708200002609500800203009005010300";

fn values(s: &str) -> [u8; 81] {
    parse(s).unwrap()
}

#[test]
fn geometry() {
    for c in 0..CELLS {
        let mut n = 0;
        for h in HOUSES.iter() {
            n += h.iter().filter(|&&x| x == c).count();
        }
        assert_eq!(n, 3, "cell {c} is in three houses");
        assert_eq!(PEERS[c].len(), 20);
        assert!(PEERS[c].iter().all(|&p| sees(c, p)));
        for h in houses_of(c) {
            assert!(HOUSES[h].contains(&c));
        }
    }
    assert_eq!(HOUSES[18 + 4], [30, 31, 32, 39, 40, 41, 48, 49, 50]);
    assert_eq!(house_name(0), "row 1");
    assert_eq!(house_name(9), "column 1");
    assert_eq!(house_name(26), "box 9");
}

#[test]
fn parse_accepts_dots_and_lines() {
    let dotted = EASY.replace('0', ".");
    assert_eq!(parse(&dotted).unwrap(), values(EASY));
    let lines: String = EASY.as_bytes().chunks(9).map(|r| format!("{}\n", std::str::from_utf8(r).unwrap())).collect();
    assert_eq!(parse(&lines).unwrap(), values(EASY));
    assert!(parse("123").is_err());
    assert!(parse(&EASY.replace('3', "x")).is_err());
    assert_eq!(format(&values(EASY)), dotted);
}

#[test]
fn solver_finds_the_one_solution() {
    let s = solver::unique_solution(&values(EASY)).unwrap();
    assert_eq!(&format(&s)[..9], "483921657");
    assert_eq!(solver::count(&[0; 81], 2).0, 2);
    let mut clash = values(EASY);
    clash[0] = 3; // 3 is already in row 1
    assert_eq!(solver::count(&clash, 2).0, 0);
}

#[test]
fn check_rejects_bad_puzzles() {
    assert!(check(&values(EASY)).is_ok());
    let mut few = [0u8; 81];
    few[0] = 1;
    assert!(check(&few).unwrap_err().message.contains("17"));
    let mut two = values(EASY);
    for c in 0..81 {
        if two[c] != 0 {
            two[c] = 0;
            if solver::count(&two, 2).0 > 1 {
                break;
            }
        }
    }
    assert!(check(&two).unwrap_err().message.contains("more than one"));
}

#[test]
fn easy_puzzle_needs_only_singles() {
    let g = grade(&values(EASY));
    assert!(g.solved);
    assert!(g.hardest.unwrap().rank() <= Technique::HiddenSingle.rank());
}

/// Checks a step against the solution: placements right, nothing crossed off
/// that belongs, and progress made.
fn assert_sound(step: &Step, board: &Board, solution: &[u8; 81]) {
    assert!(!step.placements.is_empty() || !step.eliminations.is_empty(), "{:?} made no progress", step.technique);
    for &(c, d) in &step.placements {
        assert_eq!(solution[c], d, "{:?} placed a wrong digit", step.technique);
    }
    for &(c, d) in &step.eliminations {
        assert_ne!(solution[c], d, "{:?} crossed off the answer at {c}", step.technique);
        assert!(board.has(c, d), "{:?} crossed off a candidate that wasn't there", step.technique);
    }
}

/// Every rule, tried at every position along many solving paths, only ever
/// does what the solution allows.
#[test]
fn every_rule_is_sound() {
    let mut rng = Rng::seeded(42);
    let mut fired = std::collections::HashSet::new();
    for _ in 0..150 {
        let g = generate(&mut rng);
        let mut board = Board::new(&g.puzzle);
        while !board.is_solved() {
            for t in Technique::ALL {
                if let Some(step) = find(t, &board) {
                    assert_eq!(step.technique, t);
                    assert_sound(&step, &board, &g.solution);
                    fired.insert(t);
                }
            }
            let Some(step) = next_step(&board) else { break };
            board.apply(&step);
            assert!(!board.is_broken());
        }
    }
    // Enough variety that the common rules were all exercised.
    for t in [Technique::NakedSingle, Technique::HiddenSingle, Technique::Pointing, Technique::Claiming, Technique::NakedPair, Technique::HiddenPair, Technique::XWing] {
        assert!(fired.contains(&t), "{t:?} never fired");
    }
}

/// A board where every empty cell starts with every candidate, so a rule can
/// be set up by hand.
fn open_board() -> Board {
    Board { values: [0; 81], cands: [ALL; 81] }
}

fn cell(r: usize, c: usize) -> usize {
    r * 9 + c
}

#[test]
fn x_wing_by_hand() {
    let mut b = open_board();
    // 5 only in columns 2 and 7 of rows 1 and 4.
    for r in [1, 4] {
        for c in 0..9 {
            if c != 2 && c != 7 {
                b.cands[cell(r, c)] &= !bit(5);
            }
        }
    }
    let step = find(Technique::XWing, &b).unwrap();
    assert_eq!(step.digits, vec![5]);
    assert_eq!(step.houses, vec![1, 4]);
    assert_eq!(step.eliminations.len(), 14); // 7 other rows × 2 columns
    assert!(step.eliminations.iter().all(|&(c, d)| d == 5 && (col_of(c) == 2 || col_of(c) == 7)));
}

#[test]
fn naked_and_hidden_pairs_by_hand() {
    let mut b = open_board();
    b.cands[cell(0, 0)] = bit(1) | bit(2);
    b.cands[cell(0, 5)] = bit(1) | bit(2);
    let step = find(Technique::NakedPair, &b).unwrap();
    assert!(step.eliminations.iter().all(|&(c, d)| row_of(c) == 0 && (d == 1 || d == 2)));
    assert_eq!(step.eliminations.len(), 14);

    let mut b = open_board();
    // 3 and 4 fit only in cells 0 and 1 of row 8.
    for c in 2..9 {
        b.cands[cell(8, c)] &= !(bit(3) | bit(4));
    }
    let step = find(Technique::HiddenPair, &b).unwrap();
    assert_eq!(step.digits, vec![3, 4]);
    assert_eq!(step.eliminations.len(), 14); // seven others from each cell
}

#[test]
fn xy_wing_by_hand() {
    let mut b = open_board();
    let (pivot, p1, p2) = (cell(0, 0), cell(0, 6), cell(6, 0));
    b.cands[pivot] = bit(1) | bit(2);
    b.cands[p1] = bit(1) | bit(3);
    b.cands[p2] = bit(2) | bit(3);
    let step = find(Technique::XyWing, &b).unwrap();
    assert_eq!(step.digits, vec![3]);
    assert_eq!(step.eliminations, vec![(cell(6, 6), 3)]);
}

#[test]
fn unique_rectangle_by_hand() {
    let mut b = open_board();
    let ab = bit(4) | bit(7);
    // Rows 0 and 3, columns 1 and 2: boxes 1 and 4.
    b.cands[cell(0, 1)] = ab;
    b.cands[cell(0, 2)] = ab;
    b.cands[cell(3, 1)] = ab;
    let step = find(Technique::UniqueRectangle, &b).unwrap();
    assert_eq!(step.eliminations, vec![(cell(3, 2), 4), (cell(3, 2), 7)]);
}

#[test]
fn skyscraper_by_hand() {
    let mut b = open_board();
    // 6 in row 0 only at columns 0 and 4; in row 5 only at columns 0 and 3.
    // Column 0 is shared, so (0,4) or (5,3) is a 6.
    for c in 0..9 {
        if c != 0 && c != 4 {
            b.cands[cell(0, c)] &= !bit(6);
        }
        if c != 0 && c != 3 {
            b.cands[cell(5, c)] &= !bit(6);
        }
    }
    let step = find(Technique::Skyscraper, &b).unwrap();
    // (1,3) and (2,3) see (0,4) through the box and (5,3) through the column;
    // (3,4) and (4,4) see (0,4) through the column and (5,3) through the box.
    assert_eq!(step.eliminations, vec![(cell(1, 3), 6), (cell(2, 3), 6), (cell(3, 4), 6), (cell(4, 4), 6)]);
}

#[test]
fn bank_is_graded_right() {
    let entries = bank::entries();
    assert!(entries.len() > 500, "the bank has {} puzzles", entries.len());
    let mut seen = std::collections::HashSet::new();
    for e in entries {
        assert!(seen.insert(e.puzzle.clone()), "{} is in the bank twice", e.puzzle);
        let v = values(&e.puzzle);
        assert!(solver::unique_solution(&v).is_some(), "{} doesn't have one solution", e.puzzle);
        assert_eq!(grade(&v).hardest, Some(e.technique), "{}", e.puzzle);
    }
    // Every rule has puzzles to play.
    for t in Technique::ALL {
        assert!(bank::for_technique(t).count() > 0, "no puzzles need {t:?}");
    }
}

fn bank_game(t: Technique) -> Game {
    let e = bank::for_technique(t).next().unwrap();
    let p = values(&e.puzzle);
    let s = solver::unique_solution(&p).unwrap();
    let g = grade(&p);
    Game::new("g".into(), &p, &s, g.hardest, g.uses, Source::Bank)
}

fn first_empty(game: &Game) -> usize {
    (0..81).find(|&c| game.values[c] == 0).unwrap()
}

#[test]
fn restarting_clears_entries_and_notes_and_can_be_undone() {
    let mut game = bank_game(Technique::HiddenSingle);
    let start = game.values.clone();
    let c = first_empty(&game);
    game.place(c, 5).unwrap();
    game.auto_notes().unwrap();
    game.restart().unwrap();
    assert_eq!(game.values, start);
    assert!(game.notes.iter().all(|&n| n == 0));
    assert!(game.undo());
    assert_eq!(game.values[c], 5);
    assert!(game.notes.iter().any(|&n| n != 0));
}

fn clashes(game: &Game, cell: usize, d: u8) -> bool {
    PEERS[cell].iter().any(|&p| game.values[p] == d)
}

#[test]
fn a_note_that_clashes_does_not_go_in() {
    let mut game = bank_game(Technique::HiddenSingle);
    let c = first_empty(&game);
    for d in 1..=9 {
        let clash = clashes(&game, c, d);
        game.toggle_note(c, d).unwrap();
        assert_eq!(game.notes[c] & bit(d) == 0, clash, "{d}");
        assert_eq!(game.view().can_undo, !clash, "a refused note leaves nothing to undo");
        if !clash {
            game.undo();
        }
    }
    // One that's there already, however it came to clash, can be taken out.
    let d = (1..=9).find(|&d| clashes(&game, c, d)).unwrap();
    game.notes[c] = bit(d);
    game.toggle_note(c, d).unwrap();
    assert_eq!(game.notes[c], 0);
}

#[test]
fn placing_undo_and_redo() {
    let mut game = bank_game(Technique::HiddenSingle);
    let c = first_empty(&game);
    let peer = PEERS[c].iter().copied().find(|&p| game.values[p] == 0 && !clashes(&game, p, 5)).unwrap();
    game.toggle_note(peer, 5).unwrap();
    game.place(c, 5).unwrap();
    assert_eq!(game.values[c], 5);
    assert_eq!(game.notes[peer] & bit(5), 0, "placing crosses the digit off peers' notes");
    assert!(game.undo());
    assert_eq!(game.values[c], 0);
    assert_ne!(game.notes[peer] & bit(5), 0);
    assert!(game.redo());
    assert_eq!(game.values[c], 5);
    // Placing the same digit again takes it out.
    game.place(c, 5).unwrap();
    assert_eq!(game.values[c], 0);
    // Givens can't change.
    let given = (0..81).find(|&c| game.values[c] != 0).unwrap();
    assert!(game.place(given, 1).is_err());
}

#[test]
fn conflicts_show_in_the_view() {
    let mut game = bank_game(Technique::NakedSingle);
    let c = first_empty(&game);
    let clash = PEERS[c].iter().map(|&p| game.values[p]).find(|&v| v != 0).unwrap();
    game.place(c, clash).unwrap();
    let view = game.view();
    assert!(view.cells[c].conflict);
}

#[test]
fn hint_points_out_a_mistake_first() {
    let mut game = bank_game(Technique::HiddenSingle);
    let solution = values(&game.solution);
    let c = first_empty(&game);
    let wrong = (1..=9).find(|&d| d != solution[c]).unwrap();
    game.place(c, wrong).unwrap();
    let h = game.hint();
    assert_eq!(h.kind, HintKind::Mistake);
    assert_eq!(h.cells, vec![c]);
    assert_eq!(game.hints, 1);
}

#[test]
fn hint_catches_a_note_that_leaves_out_the_answer() {
    let mut game = bank_game(Technique::HiddenSingle);
    let solution = values(&game.solution);
    let c = first_empty(&game);
    let other = (1..=9).find(|&d| d != solution[c] && !clashes(&game, c, d)).unwrap();
    game.toggle_note(c, other).unwrap();
    let h = game.hint();
    assert_eq!(h.kind, HintKind::WrongNote);
    assert_eq!(h.cells, vec![c]);
}

#[test]
fn hint_names_the_rule_without_the_answer() {
    let mut game = bank_game(Technique::NakedSingle);
    // Fill every hidden-single-free position until a Naked Single is next.
    let h = game.hint();
    assert_eq!(h.kind, HintKind::Technique);
    let info = h.technique.unwrap();
    assert!(h.title.contains(info.name));
    if info.id == "naked_single" || info.id == "full_house" {
        assert!(h.digits_text.is_none() && h.digits.is_empty(), "the digit would be the answer");
    }
    // The game itself is untouched.
    assert_eq!(game.values, values(&game.puzzle).to_vec());
}

/// Playing a puzzle by following the hints, with the player noting every
/// elimination, takes exactly the rules it was graded with.
#[test]
fn following_hints_solves_with_the_graded_rule() {
    for t in [Technique::Pointing, Technique::NakedPair, Technique::XWing, Technique::XyWing, Technique::Swordfish, Technique::UniqueRectangle] {
        let mut game = bank_game(t);
        game.auto_notes().unwrap();
        let mut hardest = Technique::FullHouse;
        let mut moves = 0;
        while !game.solved {
            moves += 1;
            assert!(moves < 500);
            let h = game.hint();
            assert_eq!(h.kind, HintKind::Technique, "{t:?}: {}", h.title);
            let named = Technique::from_id(h.technique.unwrap().id).unwrap();
            hardest = hardest.max(named);
            // Do what the rule says, as the player would.
            let values: [u8; 81] = game.values.clone().try_into().unwrap();
            let mut board = Board::new(&values);
            for c in 0..81 {
                if board.values[c] == 0 && game.notes[c] != 0 {
                    board.cands[c] &= game.notes[c];
                }
            }
            let step = next_step(&board).unwrap();
            assert_eq!(step.technique, named);
            for &(c, d) in &step.eliminations {
                game.toggle_note(c, d).unwrap();
            }
            for &(c, d) in &step.placements {
                game.place(c, d).unwrap();
            }
        }
        assert_eq!(hardest, t, "{t:?}");
        assert_eq!(game.hint().kind, HintKind::Solved);
    }
}

#[test]
fn game_round_trips_through_json() {
    let mut game = bank_game(Technique::Claiming);
    game.place(first_empty(&game), 1).unwrap();
    let text = serde_json::to_string(&game).unwrap();
    let back: Game = serde_json::from_str(&text).unwrap();
    assert_eq!(back, game);
    assert!(back.view().can_undo);
}
