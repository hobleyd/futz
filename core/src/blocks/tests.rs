use super::game::{can_place_all, Game};
use super::shapes::{all, of_kind, KINDS};
use super::{HAND, SIZE};
use crate::rng::Rng;

#[test]
fn every_piece_every_way_round() {
    let shapes = all();
    assert_eq!(shapes.len(), 36);
    let per_kind: Vec<usize> = (0..KINDS.len()).map(|k| of_kind(k).count()).collect();
    assert_eq!(per_kind, [2, 1, 4, 2, 2, 4, 4, 4, 2, 2, 2, 2, 1, 4], "I O T S Z J L, corner, lines of 5, 3, 2, diagonal, big square, big corner");
    let blocks: Vec<usize> = KINDS.iter().enumerate().map(|(k, _)| shapes[of_kind(k).next().unwrap()].cells.len()).collect();
    assert_eq!(blocks, [4, 4, 4, 4, 4, 4, 4, 3, 5, 3, 2, 2, 9, 5]);
    // The big corner: 3 × 3, all four ways round.
    let big: Vec<_> = of_kind(13).map(|i| &shapes[i]).collect();
    assert!(big.iter().all(|s| s.rows == 3 && s.cols == 3));
    assert!(big.iter().any(|s| s.cells == vec![(0, 0), (1, 0), (2, 0), (2, 1), (2, 2)]), "└");
    assert!(big.iter().any(|s| s.cells == vec![(0, 0), (0, 1), (0, 2), (1, 2), (2, 2)]), "┐");
    for s in shapes {
        assert!(s.cells.iter().any(|c| c.0 == 0) && s.cells.iter().any(|c| c.1 == 0), "normalised to the top-left");
    }
    // The diagonal pair: two blocks meeting only at a corner, both ways.
    let diagonal: Vec<_> = of_kind(11).map(|i| shapes[i].cells.clone()).collect();
    assert!(diagonal.contains(&vec![(0, 0), (1, 1)]) && diagonal.contains(&vec![(0, 1), (1, 0)]));
}

#[test]
fn the_big_square_scores_nine_and_can_clear_three_rows() {
    let big = shape("O3", 3, 3);
    let mut g = game_with(&[big]);
    // Rows 0–2 full but for their first three columns.
    for r in 0..3 {
        for c in 3..SIZE {
            g.board[r * SIZE + c] = Some(0);
        }
    }
    let p = g.place(0, 0, 0, &mut Rng::seeded(11)).unwrap();
    assert_eq!(p.rows, [0, 1, 2]);
    assert_eq!(p.multiplier, 3);
    assert_eq!(p.points, 9 + 3 * 10 * 3 + 100, "and it empties the board");
}

#[test]
fn a_piece_scores_a_point_a_block() {
    let five = shape("I5", 1, 5);
    let mut g = game_with(&[five, five]);
    let p = g.place(0, 3, 0, &mut Rng::seeded(10)).unwrap();
    assert!(p.placed);
    assert_eq!(p.points, 5);
    assert!(!g.place(1, 3, 4, &mut Rng::seeded(10)).unwrap().placed, "five wide from column 4 runs off the board");
}

/// A game with a chosen hand: shapes by index.
fn game_with(hand: &[usize]) -> Game {
    let mut g = Game::new("t".into(), &mut Rng::seeded(1));
    g.hand = hand.iter().map(|&i| Some(i)).collect();
    g
}

fn shape(code: &str, rows: usize, cols: usize) -> usize {
    let kind = KINDS.iter().position(|k| k.code == code).unwrap();
    of_kind(kind).find(|&i| all()[i].rows == rows && all()[i].cols == cols).unwrap()
}

#[test]
fn a_new_game_deals_a_hand_onto_an_empty_board() {
    let g = Game::new("t".into(), &mut Rng::seeded(7));
    assert_eq!(g.board.len(), SIZE * SIZE);
    assert!(g.board.iter().all(Option::is_none));
    assert_eq!(g.hand.iter().flatten().count(), HAND);
    assert!(!g.over);
}

#[test]
fn a_piece_that_doesnt_fit_changes_nothing() {
    let flat = shape("I", 1, 4);
    let mut g = game_with(&[flat, flat, flat]);
    let mut rng = Rng::seeded(2);
    assert!(!g.place(0, 0, 5, &mut rng).unwrap().placed, "off the edge");
    assert!(g.place(0, 0, 0, &mut rng).unwrap().placed);
    assert!(!g.place(1, 0, 2, &mut rng).unwrap().placed, "on top of another");
    assert_eq!(g.score, 4);
    assert!(g.place(0, 1, 0, &mut rng).is_err(), "that piece is gone");
}

#[test]
fn filling_a_row_clears_it_and_scores_it() {
    let flat = shape("I", 1, 4);
    let mut g = game_with(&[flat, flat, flat]);
    let mut rng = Rng::seeded(3);
    g.place(0, 7, 0, &mut rng).unwrap();
    let p = g.place(1, 7, 4, &mut rng).unwrap();
    assert_eq!(p.rows, [7]);
    assert!(p.cols.is_empty());
    assert_eq!(p.multiplier, 1);
    assert_eq!(p.points, 4 + 10 + 100, "the board's empty again");
    assert!(g.board.iter().all(Option::is_none), "the row's gone");
    assert_eq!((g.score, g.lines), (118, 1));
}

#[test]
fn clearing_lines_together_multiplies_them() {
    // Fill rows 0 and 1 but for their last two columns, then drop an O in.
    let mut g = game_with(&[shape("O", 2, 2)]);
    for r in 0..2 {
        for c in 0..SIZE - 2 {
            g.board[r * SIZE + c] = Some(0);
        }
    }
    let p = g.place(0, 0, SIZE - 2, &mut Rng::seeded(4)).unwrap();
    assert_eq!(p.rows, [0, 1]);
    assert_eq!(p.multiplier, 2);
    assert_eq!(p.points, 4 + 2 * 10 * 2 + 100, "and it empties the board");

    // A row and a column at once: an L whose corner completes both.
    let mut g = game_with(&[shape("L", 2, 3)]);
    for c in 0..SIZE - 3 {
        g.board[SIZE + c] = Some(0); // row 1, all but its last three
    }
    for r in 2..SIZE {
        g.board[r * SIZE + SIZE - 1] = Some(0); // the last column, below row 1
    }
    g.board[SIZE - 1] = None;
    // L as "..#" over "###": its top block at (0, last), the rest along row 1.
    let p = g.place(0, 0, SIZE - 3, &mut Rng::seeded(5)).unwrap();
    assert_eq!((p.rows.clone(), p.cols.clone()), (vec![1], vec![SIZE - 1]));
    assert_eq!(p.multiplier, 2);
    assert_eq!(p.points, 4 + 2 * 10 * 2 + 100);
    assert!(g.board.iter().all(Option::is_none));
}

#[test]
fn placing_the_last_piece_deals_a_new_hand() {
    let o = shape("O", 2, 2);
    let mut g = game_with(&[o, o, o]);
    let mut rng = Rng::seeded(6);
    g.place(0, 0, 0, &mut rng).unwrap();
    g.place(1, 0, 2, &mut rng).unwrap();
    assert_eq!(g.hand.iter().flatten().count(), 1);
    g.place(2, 0, 4, &mut rng).unwrap();
    assert_eq!(g.hand.iter().flatten().count(), HAND);
}

#[test]
fn the_game_ends_when_nothing_in_hand_fits() {
    // A checkerboard: no two empty squares side by side, so no piece fits.
    let o = shape("O", 2, 2);
    let mut g = game_with(&[o, o]);
    for r in 0..SIZE {
        for c in 0..SIZE {
            if (r + c) % 2 == 0 {
                g.board[r * SIZE + c] = Some(1);
            }
        }
    }
    // Leave room for exactly one O, which can't clear anything.
    for (r, c) in [(0, 0), (0, 1), (1, 0), (1, 1)] {
        g.board[r * SIZE + c] = None;
    }
    let p = g.place(0, 0, 0, &mut Rng::seeded(8)).unwrap();
    assert!(p.placed);
    assert!(g.over, "the other O has nowhere to go");
    assert!(!g.view().hand[1].as_ref().unwrap().fits);
}

#[test]
fn random_play_never_breaks_the_rules() {
    let mut rng = Rng::seeded(9);
    for game in 0..20 {
        let mut g = Game::new(format!("g{game}"), &mut rng);
        let mut moves = 0;
        while !g.over && moves < 500 {
            let slot = g.hand.iter().position(Option::is_some).unwrap();
            let s = &all()[g.hand[slot].unwrap()];
            let spot = (0..SIZE).flat_map(|r| (0..SIZE).map(move |c| (r, c))).find(|&(r, c)| g.fits_at(s, r, c));
            match spot {
                Some((r, c)) => assert!(g.place(slot, r, c, &mut rng).unwrap().placed),
                None => {
                    // This one doesn't fit; another in hand must, or it'd be over.
                    let other = g.hand.iter().enumerate().find(|(_, h)| h.is_some_and(|i| g.fits(&all()[i]))).unwrap().0;
                    let s = &all()[g.hand[other].unwrap()];
                    let (r, c) = (0..SIZE).flat_map(|r| (0..SIZE).map(move |c| (r, c))).find(|&(r, c)| g.fits_at(s, r, c)).unwrap();
                    assert!(g.place(other, r, c, &mut rng).unwrap().placed);
                }
            }
            moves += 1;
            // No full line is ever left on the board.
            for i in 0..SIZE {
                assert!(!(0..SIZE).all(|c| g.board[i * SIZE + c].is_some()));
                assert!(!(0..SIZE).all(|r| g.board[r * SIZE + i].is_some()));
            }
        }
        assert!(g.over, "a game ends");
        assert!(g.score >= g.pieces * 2, "a point a block, and every piece is two blocks or more");
    }
}

#[test]
fn emptying_the_board_scores_100_more_each_time() {
    let line = shape("I2", 1, 2);
    let mut g = game_with(&[line, line, line]);
    g.board = vec![None; SIZE * SIZE];
    let mut rng = Rng::seeded(12);
    for times in 1..=3 {
        // Row 0 full but for its first two cells: the piece empties the board.
        for c in 2..SIZE {
            g.board[c] = Some(0);
        }
        g.hand = vec![Some(line), Some(line), Some(line)];
        let p = g.place(0, 0, 0, &mut rng).unwrap();
        assert!(g.board.iter().all(Option::is_none));
        assert_eq!(p.bonus, 100 * times, "time {times}");
        assert_eq!(p.points, 2 + 10 + 100 * times);
        assert_eq!(g.board_clears, times);
    }

    // A clear that leaves blocks behind is no bonus.
    for c in 2..SIZE {
        g.board[c] = Some(0);
    }
    g.board[SIZE * 5] = Some(0);
    g.hand = vec![Some(line), Some(line), Some(line)];
    let p = g.place(0, 0, 0, &mut rng).unwrap();
    assert_eq!(p.bonus, 0);
    assert_eq!(g.board_clears, 3);
}

#[test]
fn small_pieces_are_dealt_more_often_than_big_ones() {
    let mut rng = Rng::seeded(13);
    let mut per_kind = [0usize; KINDS.len()];
    for n in 0..2000 {
        let g = Game::new(format!("g{n}"), &mut rng);
        for &i in g.hand.iter().flatten() {
            per_kind[all()[i].kind] += 1;
        }
    }
    let count = |code: &str| per_kind[KINDS.iter().position(|k| k.code == code).unwrap()];
    // 6000 pieces, a weight of 32 in all: a weight of 3 is about 560, of 1 about 190.
    for easy in ["I2", "I3", "V", "O", "T"] {
        for hard in ["O3", "V5", "I5", "X"] {
            assert!(count(easy) > 2 * count(hard), "{easy} {} against {hard} {}", count(easy), count(hard));
        }
    }
    assert!(per_kind.iter().all(|&n| n > 0), "every kind still comes up");
}

/// Row 0 empty, the rest a checkerboard: room only for flat pieces along
/// the top, and short upright ones dropping into the holes below.
fn tight_board() -> Vec<Option<u8>> {
    let mut board = vec![None; SIZE * SIZE];
    for r in 1..SIZE {
        for c in 0..SIZE {
            if (r + c) % 2 == 0 {
                board[r * SIZE + c] = Some(1);
            }
        }
    }
    board
}

#[test]
fn a_hand_can_be_played_only_if_some_order_gets_it_all_down() {
    let board = tight_board();
    let (five, three, big) = (shape("I5", 1, 5), shape("I3", 1, 3), shape("O3", 3, 3));
    assert!(can_place_all(&board, &[five]));
    assert!(!can_place_all(&board, &[big]));
    assert!(!can_place_all(&board, &[five, five]), "ten blocks won't go along a row of eight");
    assert!(can_place_all(&board, &[five, three]), "eight will, and clear it");
    // Clearing row 0 makes no room, but a line of five then a line of three
    // fill it, and the cleared row takes the next one.
    assert!(can_place_all(&board, &[five, three, five]));
    assert!(can_place_all(&board, &[three, five, five]), "whatever order they're in hand");
}

#[test]
fn every_hand_dealt_can_be_played() {
    let mut rng = Rng::seeded(14);
    for n in 0..200 {
        let mut g = game_with(&[]);
        g.board = tight_board();
        g.deal(&mut rng);
        let hand: Vec<usize> = g.hand.iter().flatten().copied().collect();
        assert_eq!(hand.len(), HAND);
        assert!(can_place_all(&g.board, &hand), "hand {n}: {:?}", hand.iter().map(|&i| KINDS[all()[i].kind].code).collect::<Vec<_>>());
    }
}

