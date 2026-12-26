use super::flasks::{can_pour, complete, deal, decode, encode, pour, solve, solved, top, Flask, Solve};
use super::game::Game;
use super::{Level, CAPACITY, SPARES};
use crate::rng::Rng;
use std::time::Instant;

/// Plays `pours` on `rack`, each of which must move something.
fn play(rack: &[Flask], pours: &[(usize, usize)]) -> Vec<Flask> {
    let mut rack = rack.to_vec();
    for &(from, to) in pours {
        assert!(pour(&mut rack, from, to) > 0, "{from}→{to} on {}", encode(&rack));
    }
    rack
}

#[test]
fn pouring_rules() {
    // flask 1 (cbb) has room for one more layer.
    let mut rack = decode("abb/cbb/a/");
    assert_eq!(can_pour(&rack, 0, 1), 1, "room for one");
    assert_eq!(can_pour(&rack, 0, 2), 0, "another reagent on top");
    assert_eq!(can_pour(&rack, 0, 3), 2, "the whole run into an empty flask");
    assert_eq!(can_pour(&rack, 3, 0), 0, "nothing to pour");
    assert_eq!(can_pour(&rack, 0, 0), 0);
    assert_eq!(pour(&mut rack, 0, 1), 1);
    assert_eq!(encode(&rack), "ab/cbbb/a/");
    assert_eq!(pour(&mut rack, 0, 2), 0, "a b doesn't go on an a");
    let mut rack = decode("bbbb/");
    assert!(complete(&rack[0]));
    assert_eq!(pour(&mut rack, 0, 1), 0, "a sealed flask stays sealed");
    assert!(solved(&rack));
}

#[test]
fn encode_and_decode_round_trip() {
    let mut rng = Rng::seeded(1);
    let rack = deal(6, SPARES, &mut rng);
    assert_eq!(decode(&encode(&rack)), rack);
}

#[test]
fn a_dealt_rack_has_every_reagent_once_per_layer() {
    let mut rng = Rng::seeded(7);
    for level in Level::ALL {
        let rack = deal(level.colours(), SPARES, &mut rng);
        assert_eq!(rack.len(), level.colours() + SPARES);
        assert_eq!(rack.iter().filter(|f| f.is_empty()).count(), SPARES);
        for c in 0..level.colours() as u8 {
            assert_eq!(rack.iter().flatten().filter(|&&x| x == c).count(), CAPACITY);
        }
        assert!(rack.iter().all(|f| f.is_empty() || (f.len() == CAPACITY && top(f).unwrap().1 < 3)));
    }
}

#[test]
fn the_solver_solves_what_it_can_and_says_when_it_cant() {
    let rack = decode("abab/baba/");
    match solve(&rack, 10_000) {
        Solve::Solved(path) => assert!(solved(&play(&rack, &path))),
        other => panic!("{other:?}"),
    }
    // Two full flasks, no room to move anything.
    assert_eq!(solve(&decode("abab/baba"), 10_000), Solve::Impossible);
    assert_eq!(solve(&decode("aaaa/"), 10), Solve::Solved(vec![]));
}

#[test]
fn every_level_deals_a_rack_the_solver_finishes_quickly() {
    let mut rng = Rng::seeded(11);
    for level in Level::ALL {
        for _ in 0..5 {
            let t = Instant::now();
            let game = Game::deal(String::new(), level, &mut rng);
            let took = t.elapsed();
            match solve(&game.start, 1_000_000) {
                Solve::Solved(path) => assert!(solved(&play(&game.start, &path))),
                other => panic!("{:?}: {} {other:?}", level, game.puzzle()),
            }
            assert!(took.as_secs_f64() < 1.0, "{level:?} took {took:?}");
        }
    }
}

#[test]
fn following_the_hints_solves_a_rack() {
    let mut rng = Rng::seeded(5);
    let mut game = Game::deal("g".into(), Level::Chemist, &mut rng);
    for _ in 0..500 {
        if game.solved {
            break;
        }
        let hint = game.hint();
        assert_eq!(hint.kind, "pour", "{}", encode(&game.flasks));
        assert!(game.pour(hint.from.unwrap(), hint.to.unwrap()).unwrap() > 0);
    }
    assert!(game.solved);
    assert!(game.hints > 0);
    assert!(!game.undo(), "a solved rack stays solved");
}

#[test]
fn a_dead_end_hint_says_how_far_to_undo() {
    // Pour at random until the rack can't be solved, then the hint must name
    // the fewest pours to take back.
    let mut rng = Rng::seeded(9);
    let mut found = 0;
    for _ in 0..40 {
        let mut game = Game::deal("g".into(), Level::Apprentice, &mut rng);
        for _ in 0..30 {
            let pours = super::flasks::useful_pours(&game.flasks);
            if pours.is_empty() {
                break;
            }
            let (from, to) = pours[rng.below(pours.len())];
            game.pour(from, to).unwrap();
            if game.solved || solve(&game.flasks, 100_000) == Solve::Impossible {
                break;
            }
        }
        if game.solved || solve(&game.flasks, 100_000) != Solve::Impossible {
            continue;
        }
        found += 1;
        let hint = game.hint();
        assert_eq!(hint.kind, "undo");
        let back = hint.undo.unwrap();
        assert!(back >= 1);
        for _ in 1..back {
            game.undo();
            assert_eq!(solve(&game.flasks, 100_000), Solve::Impossible, "fewest undos");
        }
        game.undo();
        assert!(matches!(solve(&game.flasks, 100_000), Solve::Solved(_)));
    }
    assert!(found > 0, "no dead ends to try");
    // A rack with nothing to pour says it's stuck.
    let stuck = Game::from_rack("s".into(), Level::Apprentice, decode("abab/baba"));
    assert!(stuck.view().stuck);
    assert!(!Game::from_rack("s".into(), Level::Apprentice, decode("abab/baba/")).view().stuck);
}

#[test]
fn undo_and_restart() {
    let mut game = Game::from_rack("g".into(), Level::Apprentice, decode("abb/cbb/a/"));
    assert_eq!(game.pour(0, 3).unwrap(), 2);
    assert_eq!(game.pour(2, 0).unwrap(), 1);
    assert_eq!(game.view().moves, 2);
    assert!(game.undo());
    assert_eq!(encode(&game.flasks), "a/cbb/a/bb");
    assert_eq!(game.view().moves, 3, "an undo is a move too");
    game.restart();
    assert_eq!(encode(&game.flasks), "abb/cbb/a/");
    assert_eq!(game.view().moves, 0);
    assert!(!game.view().can_undo);
    assert!(!game.undo());
    assert_eq!(game.view().moves, 0, "nothing undone, nothing counted");
    assert!(game.pour(9, 0).is_err());
}

#[test]
fn a_rack_saves_and_loads() {
    let mut rng = Rng::seeded(2);
    let mut game = Game::deal("g".into(), Level::Assistant, &mut rng);
    let hint = game.hint();
    assert_eq!((game.view().moves, game.hints), (1, 1), "a hint is a move");
    game.pour(hint.from.unwrap(), hint.to.unwrap()).unwrap();
    assert_eq!(game.view().moves, 2);
    let back: Game = serde_json::from_str(&serde_json::to_string(&game).unwrap()).unwrap();
    assert_eq!(back.flasks, game.flasks);
    assert_eq!(back.pours, game.pours);
    assert_eq!(back.moves(), 2);
    assert_eq!(back.level, Level::Assistant);
}
