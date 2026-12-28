use super::cube::{clearable, cover, heading, inks, step, way_out, Cell};
use super::game::{Arrow, Game};
use super::{Level, FACES, INKS};
use crate::rng::Rng;
use std::collections::HashSet;

fn game(arrows: &[&[Cell]]) -> Game {
    let arrows = arrows.iter().map(|cells| Arrow { cells: cells.to_vec(), gone: false }).collect();
    Game { id: "a".into(), level: Level::Doodler, arrows, misses: 0, elapsed: Some(0.0) }
}

#[test]
fn the_faces_join_up() {
    // Off the front's right edge onto the right face, at the same height.
    assert_eq!(step((0, 1, 3), (0, 1), 4), ((1, 1, 0), (0, 1)));
    // Off the front's top onto the bottom of the top face, still going up it.
    assert_eq!(step((0, 0, 1), (-1, 0), 4), ((4, 3, 1), (-1, 0)));
    // Off the right face's top: in from the top face's right, going left.
    assert_eq!(step((1, 0, 0), (-1, 0), 4), ((4, 3, 3), (0, -1)));
    for i in 0..FACES * 16 {
        let start = (i / 16, i / 4 % 4, i % 4);
        for dir in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
            // Turning round comes straight back, and carrying on goes round
            // four faces to the same place.
            let (next, on) = step(start, dir, 4);
            assert_eq!(step(next, (-on.0, -on.1), 4), (start, (-dir.0, -dir.1)));
            let round = (0..16).fold((start, dir), |(cell, dir), _| step(cell, dir, 4));
            assert_eq!(round, (start, dir));
        }
    }
}

#[test]
fn an_arrow_points_away_from_its_neck() {
    let arrow = [(0, 1, 1), (0, 1, 0), (0, 2, 0)];
    assert_eq!(heading(&arrow, 4), (0, 1));
    assert_eq!(way_out(&arrow, 4), vec![(0, 1, 2), (0, 1, 3)]);
    assert!(way_out(&[(0, 0, 2), (0, 1, 2)], 4).is_empty(), "its head's at the edge already");
    // Its neck's round the corner: the way out's across the face its head's on.
    let bent = [(4, 3, 3), (1, 0, 0)];
    assert_eq!(heading(&bent, 4), (0, -1));
    assert_eq!(way_out(&bent, 4), vec![(4, 3, 2), (4, 3, 1), (4, 3, 0)]);
}

#[test]
fn a_free_arrow_goes_and_a_blocked_one_is_a_miss() {
    // 0 points right at 1, which points up off the front.
    let mut g = game(&[&[(0, 1, 1), (0, 1, 0)], &[(0, 1, 3), (0, 2, 3)]]);
    let slide = g.tap(0).unwrap();
    assert_eq!((slide.clear, slide.hit), (1, Some(1)));
    assert_eq!((g.misses, g.view().arrows.len()), (1, 2), "it stays put");
    let slide = g.tap(1).unwrap();
    assert_eq!((slide.clear, slide.hit), (1, None));
    assert!(g.tap(1).is_err(), "it's gone");
    assert_eq!(g.tap(0).unwrap().hit, None, "nothing in the way now");
    assert!(g.solved());
    assert_eq!(g.misses, 1);
    g.restart();
    assert_eq!((g.misses, g.view().arrows.len()), (0, 2));
}

#[test]
fn a_tail_from_the_next_face_gets_in_the_way() {
    // 1's head is on the right face, but its tail's on the front.
    let mut g = game(&[&[(0, 1, 1), (0, 1, 0)], &[(1, 1, 0), (0, 1, 3)]]);
    assert_eq!(g.tap(0).unwrap().hit, Some(1));
    // Not if it doesn't reach the front.
    let mut g = game(&[&[(0, 1, 1), (0, 1, 0)], &[(1, 1, 1), (1, 1, 0)]]);
    assert_eq!(g.tap(0).unwrap().hit, None);
}

#[test]
fn two_arrows_face_to_face_cant_be_cleared() {
    assert!(!clearable(&[vec![(0, 0, 1), (0, 0, 0)], vec![(0, 0, 2), (0, 0, 3)]], 4));
}

#[test]
fn a_cube_saved_before_arrows_bent_still_opens() {
    let old = r#"{"id":"a","level":"doodler","arrows":[{"face":2,"cells":[[1,1],[1,0]],"gone":true}],"misses":3}"#;
    let g: Game = serde_json::from_str(old).unwrap();
    assert_eq!((g.arrows[0].cells.clone(), g.arrows[0].gone, g.misses), (vec![(2, 1, 1), (2, 1, 0)], true, 3));
    assert_eq!(g.elapsed, None, "nobody timed it");
    let again: Game = serde_json::from_str(&serde_json::to_string(&g).unwrap()).unwrap();
    assert_eq!(again.arrows[0].cells, g.arrows[0].cells);
}

#[test]
fn the_puzzle_text_keeps_big_faces_squares_apart() {
    let text = |cells: &[Cell]| game(&[cells]).puzzle();
    assert_eq!(text(&[(0, 1, 3), (0, 2, 3)]), "013-023");
    assert_eq!(text(&[(0, 1, 11), (0, 1, 12)]), "01b-01c");
    assert_eq!(text(&[(0, 11, 1), (0, 12, 1)]), "0b1-0c1");
    assert!(Level::ALL.iter().all(|l| l.size() <= 16), "a hex digit each");
}

#[test]
fn every_cube_is_well_covered_and_can_be_cleared() {
    let mut rng = Rng::seeded(11);
    for level in Level::ALL {
        let size = level.size();
        let (mut covered, mut free, mut count, mut bent, mut longest) = (0, 0, 0, 0, 0);
        const N: usize = 20;
        let (mut pairs, mut alike) = (0, 0);
        let started = std::time::Instant::now();
        for _ in 0..N {
            let arrows = cover(size, level.longest(), &mut rng);
            assert!(clearable(&arrows, size));
            let mut seen = HashSet::new();
            for arrow in &arrows {
                assert!(arrow.len() >= 2);
                for pair in arrow.windows(2) {
                    let next = [(-1, 0), (1, 0), (0, -1), (0, 1)].map(|d| step(pair[0], d, size).0);
                    assert!(next.contains(&pair[1]), "in one piece");
                }
                assert!(way_out(arrow, size).iter().all(|c| !arrow.contains(c)), "it isn't in its own way");
                assert!(arrow.iter().all(|&c| seen.insert(c)), "two arrows on a square");
                bent += usize::from(arrow.iter().any(|c| c.0 != arrow[0].0));
                longest = longest.max(arrow.len());
            }
            let inks = inks(&arrows.iter().collect::<Vec<_>>(), size, INKS);
            let ink = |cell: &Cell| arrows.iter().position(|a| a.contains(cell)).map(|i| (i, inks[i]));
            for cell in &seen {
                let (i, own) = ink(cell).unwrap();
                for d in [(0, 1), (1, 0)] {
                    pairs += 1;
                    alike += usize::from(ink(&step(*cell, d, size).0).is_some_and(|(j, other)| i != j && own == other));
                }
            }
            covered += seen.len();
            count += arrows.len();
            free += arrows.iter().filter(|a| way_out(a, size).iter().all(|c| !seen.contains(c))).count();
        }
        let filled = covered as f64 / (N * FACES * size * size) as f64;
        let each = |n: usize| n as f64 / N as f64;
        println!(
            "{}: {:.1}% covered, {:.1} arrows, {:.1} round an edge, {:.1} free at first, longest {longest}, {:?} each",
            level.name(), filled * 100.0, each(count), each(bent), each(free), started.elapsed() / N as u32
        );
        assert!(filled > 0.95, "{} is {filled:.2} covered", level.name());
        assert!(alike * 50 < pairs, "{alike} of {pairs} neighbours the same colour");
        assert!(bent * 4 > count, "plenty go round an edge");
    }
}

#[test]
fn a_dealt_cube_can_be_cleared_without_a_miss() {
    let mut rng = Rng::seeded(4);
    for level in Level::ALL {
        let mut g = Game::deal("a".into(), level, &mut rng);
        while !g.solved() {
            let free = (0..g.arrows.len()).find(|&i| !g.arrows[i].gone && g.clone().tap(i).unwrap().hit.is_none());
            g.tap(free.expect("something can always go")).unwrap();
        }
        assert_eq!(g.misses, 0);
    }
}
