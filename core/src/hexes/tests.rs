use super::board::{best_gather, cells, decode, deal, encode, neighbours, play, settle, top, Gather, Stack, Step};
use super::game::Game;
use super::{Level, CLEAR_AT};
use crate::rng::Rng;

#[test]
fn the_honeycomb() {
    let small = cells(2);
    assert_eq!(small.len(), 19);
    assert_eq!(cells(3).len(), 37);
    assert_eq!(small[0], (0, -2), "row by row from the top, left to right");
    assert_eq!(small[9], (0, 0), "the centre");
    let near = neighbours(&small);
    assert_eq!(near[9].len(), 6);
    assert_eq!(near[0].len(), 3, "a corner");
    assert_eq!(near[1].len(), 4, "an edge");
    for (i, ns) in near.iter().enumerate() {
        assert!(ns.iter().all(|&n| near[n].contains(&i)), "touching goes both ways");
    }
}

#[test]
fn a_deal_has_ten_of_each_colour() {
    for level in Level::ALL {
        for seed in 0..20 {
            let board = deal(level.colours(), level.stacks(), cells(level.radius()).len(), level.longest_run(), &mut Rng::seeded(seed));
            assert_eq!(board.len(), cells(level.radius()).len());
            assert_eq!(board.iter().filter(|s| !s.is_empty()).count(), level.stacks());
            for colour in 0..level.colours() as u8 {
                assert_eq!(board.iter().flatten().filter(|&&c| c == colour).count(), CLEAR_AT);
            }
            assert!(board.iter().all(|s| top(s).is_none_or(|(_, run)| run < CLEAR_AT)));
            assert_eq!(decode(&encode(&board)), board);
        }
    }
}

/// A small board (`cells(2)`): the stacks on the cells given, bottom first,
/// the rest empty. Cell 9 is the centre; it touches 10, 5, 4, 8, 13 and 14
/// (in that order).
fn board(stacks: &[(usize, &str)]) -> Vec<Stack> {
    let mut board = vec![Vec::new(); 19];
    for &(cell, text) in stacks {
        board[cell] = decode(text).remove(0);
    }
    board
}

#[test]
fn the_top_run_moves_and_its_colour_piles_on() {
    let near = neighbours(&cells(2));
    let mut stacks = board(&[(0, "aab"), (4, "abb"), (5, "cab"), (8, "b"), (10, "cb"), (13, "ba")]);
    let m = play(&mut stacks, &near, 4, 9).expect("onto an empty cell");
    assert_eq!((m.colour, m.moved), (1, 2), "the two b's on top of cell 4");
    assert_eq!(m.gathered, vec![Gather { from: 10, count: 1 }, Gather { from: 5, count: 1 }, Gather { from: 8, count: 1 }]);
    assert_eq!(stacks[9], vec![1; 5]);
    // Moving the b's showed an a on 4, touching the a on top of 5: 5's goes
    // onto 4, which is all a's. That shows 5's c, touching the c left on 10.
    assert_eq!(m.chain, vec![
        Step { from: 5, to: 4, colour: 0, count: 1, cleared: 0 },
        Step { from: 10, to: 5, colour: 2, count: 1, cleared: 0 },
    ]);
    assert_eq!(stacks[4], vec![0, 0]);
    assert_eq!(stacks[5], vec![2, 2]);
    assert!(stacks[8].is_empty());
    assert!(stacks[10].is_empty());
    assert_eq!(stacks[13], vec![1, 0], "a on top");
    assert_eq!(stacks[0], vec![0, 0, 1], "not touching");
    assert_eq!(m.cleared, 0);
}

#[test]
fn what_a_move_shows_merges_by_itself_and_can_fly() {
    let near = neighbours(&cells(2));
    // Moving 9's b off shows a's on 9; 10 has eight a's on top of a c.
    // 9 (one a, pure) is the better place for them than 10 (on a c), and
    // nine plus 10's eight is enough to fly.
    let mut stacks = board(&[(9, "aaaaaaaaab"), (10, "caaaaaaaa")]);
    let m = play(&mut stacks, &near, 9, 0).unwrap();
    assert_eq!(m.moved, 1);
    assert_eq!(m.chain, vec![Step { from: 10, to: 9, colour: 0, count: 8, cleared: 17 }]);
    assert!(stacks[9].is_empty());
    assert_eq!(stacks[10], vec![2]);
}

#[test]
fn merges_choose_the_pure_stack_then_follow_on() {
    let near = neighbours(&cells(2));
    // 9 shows an a once its b goes. 10 (a's on a c) and 4 (all a's) touch it.
    let mut stacks = board(&[(9, "ab"), (10, "caa"), (4, "aaa"), (17, "b")]);
    let m = play(&mut stacks, &near, 9, 18).unwrap();
    // Both 9 and 4 are all a's, but 9 also touches 10's a's: 4's go to 9
    // (emptying 4), then 10's follow (onto a pure stack, not 9's onto c).
    assert_eq!(m.chain, vec![
        Step { from: 4, to: 9, colour: 0, count: 3, cleared: 0 },
        Step { from: 10, to: 9, colour: 0, count: 2, cleared: 0 },
    ]);
    assert_eq!(stacks[9], vec![0; 6]);
    assert_eq!(stacks[10], vec![2]);
    assert_eq!(stacks[18], vec![1, 1], "17's b piled onto the moved one");
    assert!(best_gather(&stacks, &near).is_none(), "settled");
}

#[test]
fn three_in_a_line_make_one_pile() {
    let near = neighbours(&cells(2));
    // 8, 9 and 10 in a row, a's on top: 8 is all a's, the others aren't.
    // 9's mustn't go to 8 on their own, leaving 10's behind.
    let mut stacks = board(&[(8, "a"), (9, "baa"), (10, "caaa")]);
    assert_eq!(settle(&mut stacks, &near), vec![
        Step { from: 10, to: 9, colour: 0, count: 3, cleared: 0 },
        Step { from: 9, to: 8, colour: 0, count: 5, cleared: 0 },
    ]);
    assert_eq!(stacks, board(&[(8, "aaaaaa"), (9, "b"), (10, "c")]));
}

#[test]
fn a_pile_flies_only_once_it_is_all_there() {
    let near = neighbours(&cells(2));
    // 9 is all a's and has ten once 10's arrive, but 8's belong with them.
    let mut stacks = board(&[(8, "aa"), (9, "aaaaa"), (10, "caaaaa")]);
    let steps = settle(&mut stacks, &near);
    assert_eq!(steps.iter().map(|s| s.cleared).collect::<Vec<_>>(), vec![0, 12]);
    assert_eq!(stacks, board(&[(10, "c")]));
}

#[test]
fn a_new_board_starts_settled() {
    for level in Level::ALL {
        for seed in 0..20 {
            let g = Game::deal("t".into(), level, &mut Rng::seeded(seed));
            assert!(best_gather(&g.stacks, &neighbours(&cells(level.radius()))).is_none());
        }
    }
}

#[test]
fn only_onto_an_empty_cell() {
    let near = neighbours(&cells(2));
    let start = board(&[(0, "ab"), (1, "b")]);
    let mut stacks = start.clone();
    assert!(play(&mut stacks, &near, 0, 1).is_none(), "onto its own colour, but not empty");
    assert!(play(&mut stacks, &near, 2, 3).is_none(), "nothing to move");
    assert!(play(&mut stacks, &near, 0, 0).is_none());
    assert_eq!(stacks, start);
}

#[test]
fn ten_of_one_colour_fly_away() {
    let near = neighbours(&cells(2));
    let mut stacks = board(&[(4, "aaaaa"), (5, "aaaa"), (10, "baa")]);
    let m = play(&mut stacks, &near, 4, 9).unwrap();
    assert_eq!(m.cleared, 5 + 4 + 2);
    assert!(stacks[9].is_empty());
    assert_eq!(stacks[10], vec![1]);
}

#[test]
fn more_than_ten_all_fly_away() {
    let near = neighbours(&cells(2));
    let mut stacks = board(&[(4, "aaaaaaa"), (5, "aaaaaa")]);
    let m = play(&mut stacks, &near, 4, 9).unwrap();
    assert_eq!(m.cleared, 13);
}

#[test]
fn a_game_scores_a_point_a_tile_and_undoes() {
    let stacks = board(&[(0, "b"), (4, "aaaaa"), (5, "aaaaa"), (16, "bbbbbbbbb")]);
    let mut g = Game::from_board("t".into(), Level::Novice, stacks.clone());
    assert_eq!(g.view().total, 20);
    let m = g.play(4, 9).unwrap().unwrap();
    assert_eq!(m.cleared, 10);
    assert_eq!(g.score(), 10);
    assert!(g.undo());
    assert_eq!(g.stacks, stacks);
    assert_eq!(g.score(), 0);
    assert!(!g.undo(), "nothing left to undo");
    assert_eq!(g.view().moves, 2, "the move and the undo");

    g.play(4, 9).unwrap();
    assert!(g.play(4, 9).unwrap().is_none(), "nothing there now");
    g.restart();
    assert_eq!(g.stacks, stacks);
    assert_eq!(g.view().moves, 0);
}

#[test]
fn emptying_the_board_ends_it() {
    let mut g = Game::from_board("t".into(), Level::Novice, board(&[(4, "aaaaa"), (5, "aaaaa")]));
    g.play(4, 9).unwrap();
    let v = g.view();
    assert!(v.cleared && v.over && !v.can_undo);
    assert_eq!(v.score, 10);
    assert!(g.play(5, 9).unwrap().is_none());
}

#[test]
fn a_full_board_is_stuck_until_it_ends() {
    let full: Vec<Stack> = (0..19).map(|i| vec![(i % 3) as u8]).collect();
    let mut g = Game::from_board("t".into(), Level::Novice, full);
    assert!(g.stuck());
    g.finish();
    assert!(g.over() && !g.stuck());
    assert_eq!(g.view().score, 0);
}

/// A player who takes whichever move clears the most, else makes the
/// biggest pile, keeping as many cells free as they can. Returns the tiles
/// left on the board when they stop.
fn greedy(level: Level, seed: u64) -> usize {
    let g = Game::deal("t".into(), level, &mut Rng::seeded(seed));
    greedy_stacks(g.stacks, &neighbours(&cells(level.radius())))
}

fn greedy_stacks(stacks: Vec<Stack>, near: &[Vec<usize>]) -> usize {
    let mut g = Game::from_board("t".into(), Level::Novice, stacks);
    for _ in 0..400 {
        if g.over() || g.stuck() {
            break;
        }
        let mut best: Option<(i64, usize, usize)> = None;
        for from in 0..g.stacks.len() {
            for to in 0..g.stacks.len() {
                let mut trial = g.stacks.clone();
                let Some(m) = play(&mut trial, near, from, to) else { continue };
                let pile = trial[to].len() as i64;
                let free = trial.iter().filter(|s| s.is_empty()).count() as i64;
                let worth = m.cleared as i64 * 100 + pile * 4 + free * 6 + m.gathered.len() as i64 * 3;
                if best.is_none_or(|b| worth > b.0) {
                    best = Some((worth, from, to));
                }
            }
        }
        let Some((_, from, to)) = best else { break };
        g.history.push(g.stacks.clone());
        play(&mut g.stacks, near, from, to);
    }
    g.stacks.iter().map(Vec::len).sum()
}

#[test]
fn a_greedy_player_clears_most_easy_boards() {
    let cleared = (0..40).filter(|&s| greedy(Level::Novice, s) == 0).count();
    assert!(cleared >= 30, "cleared {cleared} of 40");
}

/// How often the greedy player clears each level (for tuning the levels):
/// `cargo test --release greedy_rates -- --ignored --nocapture`
#[test]
#[ignore]
fn greedy_rates() {
    for level in Level::ALL {
        let left: Vec<usize> = (0..100).map(|s| greedy(level, s)).collect();
        let cleared = left.iter().filter(|&&l| l == 0).count();
        let mean = left.iter().sum::<usize>() as f64 / left.len() as f64;
        println!("{:12} cleared {cleared:3}/100, {mean:.1} tiles left on average", level.name());
    }
}

/// A beam search for a way to empty the board: from each layer of boards,
/// every move, keeping the `width` best boards (fewest tiles left, then most
/// free cells and longest runs on top). Returns the fewest tiles it left.
fn beam(level: Level, seed: u64, width: usize) -> usize {
    let g = Game::deal("t".into(), level, &mut Rng::seeded(seed));
    beam_stacks(g.stacks, &neighbours(&cells(level.radius())), width)
}

fn beam_stacks(stacks: Vec<Stack>, near: &[Vec<usize>], width: usize) -> usize {
    use std::collections::HashSet;
    let value = |s: &Vec<Stack>| -> i64 {
        let free = s.iter().filter(|x| x.is_empty()).count() as i64;
        let left = s.iter().map(Vec::len).sum::<usize>() as i64;
        // Tiles sitting in a run on top, in big runs: squared run lengths.
        let runs: i64 = s.iter().filter_map(|x| top(x)).map(|(_, r)| (r * r) as i64).sum();
        let pure = s.iter().filter(|x| !x.is_empty() && top(x).unwrap().1 == x.len()).count() as i64;
        -left * 20 + free * 8 + runs + pure * 2
    };
    let mut layer = vec![stacks];
    let mut seen = HashSet::new();
    let mut best_left = usize::MAX;
    for _ in 0..300 {
        let mut next = Vec::new();
        for s in &layer {
            for from in 0..s.len() {
                for to in 0..s.len() {
                    let mut t = s.clone();
                    if play(&mut t, near, from, to).is_none() {
                        continue;
                    }
                    let left = t.iter().map(Vec::len).sum::<usize>();
                    best_left = best_left.min(left);
                    if left == 0 {
                        return 0;
                    }
                    if seen.insert(encode(&t)) {
                        next.push(t);
                    }
                }
            }
        }
        if next.is_empty() {
            break;
        }
        next.sort_by_key(|t| -value(t));
        next.truncate(width);
        layer = next;
    }
    best_left
}

#[test]
fn every_level_can_be_emptied() {
    for level in Level::ALL {
        for seed in 0..3 {
            assert_eq!(beam(level, seed, 20), 0, "{} board {seed}", level.name());
        }
    }
}

/// Greedy and beam clear rates for a made-up level (for tuning):
/// `HEXES_TRY="radius colours stacks longest_run" cargo test --release try_level -- --ignored --nocapture`
#[test]
#[ignore]
fn try_level() {
    let Ok(spec) = std::env::var("HEXES_TRY") else { return };
    let v: Vec<usize> = spec.split_whitespace().map(|x| x.parse().unwrap()).collect();
    let (radius, colours, count, longest) = (v[0], v[1], v[2], v[3]);
    let near = neighbours(&cells(radius));
    let mut greedy_cleared = 0;
    let mut beam_cleared = 0;
    for seed in 0..60 {
        let mut stacks = super::board::deal(colours, count, cells(radius).len(), longest, &mut Rng::seeded(seed));
        super::board::settle(&mut stacks, &near);
        if greedy_stacks(stacks.clone(), &near) == 0 {
            greedy_cleared += 1;
        }
        if seed < std::env::var("HEXES_BEAM").map_or(20, |v| v.parse().unwrap()) && beam_stacks(stacks, &near, 20) == 0 {
            beam_cleared += 1;
        }
    }
    println!("{spec}: greedy {greedy_cleared}/60, beam cleared {beam_cleared}");
}
