use super::face::{clearable, cover, heading, way_out};
use super::game::{Arrow, Game};
use super::{Level, FACES};
use crate::rng::Rng;

fn game(arrows: Vec<(usize, Vec<(usize, usize)>)>) -> Game {
    let arrows = arrows.into_iter().map(|(face, cells)| Arrow { face, cells, gone: false }).collect();
    Game { id: "a".into(), level: Level::Doodler, arrows, misses: 0 }
}

#[test]
fn an_arrow_points_away_from_its_neck() {
    let arrow = vec![(1, 1), (1, 0), (2, 0)];
    assert_eq!(heading(&arrow), (0, 1));
    assert_eq!(way_out(&arrow, 4), vec![(1, 2), (1, 3)]);
    assert!(way_out(&[(0, 2), (1, 2)], 4).is_empty(), "its head's at the edge already");
}

#[test]
fn a_free_arrow_goes_and_a_blocked_one_is_a_miss() {
    // 0 points right at 1, which points up off the cube.
    let mut g = game(vec![(0, vec![(1, 1), (1, 0)]), (0, vec![(1, 3), (2, 3)])]);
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
fn arrows_on_other_faces_arent_in_the_way() {
    let mut g = game(vec![(0, vec![(1, 1), (1, 0)]), (1, vec![(1, 3), (2, 3)])]);
    assert_eq!(g.tap(0).unwrap().hit, None);
}

#[test]
fn two_arrows_face_to_face_cant_be_cleared() {
    assert!(!clearable(&[vec![(0, 1), (0, 0)], vec![(0, 2), (0, 3)]], 4));
}

#[test]
fn every_face_is_well_covered_and_can_be_cleared() {
    let mut rng = Rng::seeded(11);
    for level in Level::ALL {
        let size = level.size();
        let (mut covered, mut free, mut count) = (0, 0, 0);
        const N: usize = 60;
        for _ in 0..N {
            let arrows = cover(size, level.longest(), &mut rng);
            assert!(clearable(&arrows, size));
            let mut seen = vec![vec![false; size]; size];
            for arrow in &arrows {
                assert!(arrow.len() >= 2);
                assert!(arrow.windows(2).all(|w| w[0].0.abs_diff(w[1].0) + w[0].1.abs_diff(w[1].1) == 1));
                assert!(way_out(arrow, size).iter().all(|c| !arrow.contains(c)), "it isn't in its own way");
                for &(r, c) in arrow {
                    assert!(!std::mem::replace(&mut seen[r][c], true), "two arrows on a square");
                }
            }
            covered += seen.iter().flatten().filter(|&&s| s).count();
            count += arrows.len();
            let blocked = |a: &Vec<(usize, usize)>| way_out(a, size).iter().any(|c| seen[c.0][c.1]);
            free += arrows.iter().filter(|a| !blocked(a)).count();
        }
        let filled = covered as f64 / (N * size * size) as f64;
        println!("{}: {:.0}% covered, {:.1} arrows a face, {:.1} free at first", level.name(), filled * 100.0, count as f64 / N as f64, free as f64 / N as f64);
        assert!(filled > 0.9, "{} is {filled:.2} covered", level.name());
    }
}

#[test]
fn a_dealt_cube_can_be_cleared_without_a_miss() {
    let mut rng = Rng::seeded(4);
    for level in Level::ALL {
        let mut g = Game::deal("a".into(), level, &mut rng);
        assert!((0..FACES).all(|f| g.arrows.iter().any(|a| a.face == f)));
        while !g.solved() {
            let free = (0..g.arrows.len()).find(|&i| !g.arrows[i].gone && g.clone().tap(i).unwrap().hit.is_none());
            g.tap(free.expect("something can always go")).unwrap();
        }
        assert_eq!(g.misses, 0);
    }
}
