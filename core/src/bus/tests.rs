use super::deal::{deal, draw, plan, solve};
use super::game::Game;
use super::yard::{Bus, Step, Yard};
use super::{Start, COLOURS, LANE_DEPTH, SEATS, STOPS};
use crate::rng::Rng;

/// A yard with one bus of each of `lanes`' colours, numbered in order.
fn yard(queues: [&[u8]; 2], lanes: &[&[u8]]) -> Yard {
    let mut id = 0;
    let lanes = lanes
        .iter()
        .map(|lane| {
            lane.iter()
                .map(|&colour| {
                    id += 1;
                    Bus { id: id - 1, colour, aboard: 0 }
                })
                .collect()
        })
        .collect();
    Yard::new(queues.iter().map(|q| q.to_vec()).collect(), lanes)
}

#[test]
fn only_matching_colours_board_and_a_full_bus_leaves() {
    let mut y = yard([&[0, 0, 1, 0], &[0, 1, 1, 1]], &[&[0], &[1]]);
    let steps = y.send(0);
    assert_eq!(steps[0], Step::Sent { bus: 0, lane: 0, stop: 0 });
    // Two from the first queue, one from the second, then both fronts are 1s.
    assert_eq!(y.queues.iter().map(|q| q.gone).collect::<Vec<_>>(), [2, 1]);
    assert_eq!(y.stops[0].as_ref().unwrap().aboard, 3);
    assert!(!y.stuck(), "there are stops free");
    let steps = y.send(1);
    assert!(steps.contains(&Step::Left { bus: 0, stop: 0 }) && steps.contains(&Step::Left { bus: 1, stop: 1 }));
    assert!(y.done());
}

#[test]
fn the_wrong_colours_at_every_stop_is_stuck() {
    let mut y = yard([&[3, 3, 3, 3, 0, 0, 0, 0], &[1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4]], &[&[0], &[2], &[4], &[3], &[1]]);
    y.send(0);
    y.send(1);
    assert!(!y.stuck(), "a stop's still free");
    y.send(2);
    assert!(y.stuck());
    assert!(y.send(3).is_empty(), "nowhere to send it");
}

#[test]
fn a_bus_behind_another_cant_go() {
    let mut y = yard([&[0; 4], &[1; 4]], &[&[0, 1]]);
    let before = y.clone();
    assert!(y.send(1).is_empty());
    assert!(y.send(99).is_empty());
    assert_eq!(y, before);
}

#[test]
fn two_buses_of_a_colour_fill_the_fuller_first() {
    let mut y = yard([&[0, 0, 0, 1, 1, 1, 0], &[1, 0, 0, 0, 0]], &[&[0], &[0], &[1]]);
    y.send(0);
    y.send(1);
    assert_eq!(y.stops[0].as_ref().unwrap().aboard, 3);
    let steps = y.send(2);
    let left: Vec<usize> = steps.iter().filter_map(|s| if let Step::Left { bus, .. } = s { Some(*bus) } else { None }).collect();
    assert_eq!(left, [0, 2, 1], "the one with three on fills with the next person; the empty one waits for four");
}

#[test]
fn a_bus_goes_to_the_stop_thats_been_empty_longest() {
    let stop = |steps: &[Step]| steps.iter().find_map(|s| if let Step::Sent { stop, .. } = s { Some(*stop) } else { None });
    // Each bus fills at once and leaves, so every stop's free each time.
    let people: Vec<u8> = (0..5).flat_map(|c| [c; 4]).collect();
    let mut y = yard([&people, &[]], &[&[0], &[1], &[2], &[3], &[4]]);
    let stops: Vec<_> = (0..5).map(|id| stop(&y.send(id)).unwrap()).collect();
    assert_eq!(stops, [0, 1, 2, 0, 1], "not back to one that's only just emptied");

    // Bus 0 stays at its stop, so the others take turns at the rest.
    let mut y = yard([&people[4..], &[]], &[&[0], &[1], &[2], &[3], &[4]]);
    let stops: Vec<_> = (0..5).map(|id| stop(&y.send(id)).unwrap()).collect();
    assert_eq!(stops, [0, 1, 2, 1, 2]);
}

#[test]
fn every_level_has_a_seat_for_each_person_and_a_way_through() {
    let mut rng = Rng::seeded(7);
    for level in 1..=30 {
        let p = plan(level);
        for _ in 0..10 {
            let y = deal(level, &mut rng);
            assert_eq!(y.buses_left(), p.buses);
            assert!(y.lanes.iter().all(|l| l.len() <= LANE_DEPTH));
            for colour in 0..COLOURS as u8 {
                let people = y.queues.iter().flat_map(|q| &q.people).filter(|&&c| c == colour).count();
                let buses = y.lanes.iter().flatten().filter(|b| b.colour == colour).count();
                assert_eq!(people, buses * SEATS as usize);
            }
            let mut played = y.clone();
            for id in solve(&y).expect("it can be finished") {
                assert!(!played.stuck());
                played.send(id);
            }
            assert!(played.done());
        }
    }
}

#[test]
fn nearly_every_draw_can_be_finished() {
    let mut rng = Rng::seeded(8);
    for level in [1, 4, 8, 12, 17, 25] {
        let ok = (0..60).filter(|_| solve(&draw(plan(level), &mut rng)).is_some()).count();
        assert!(ok >= 45, "level {level}: {ok} of 60");
    }
}

/// Whether a player who takes whichever bus suits someone at the front (any
/// bus, if none does) finishes the level.
fn careless(mut y: Yard, rng: &mut Rng) -> bool {
    while !y.done() && !y.stuck() {
        let fronts: Vec<u8> = y.queues.iter().filter_map(|q| q.front()).collect();
        let heads: Vec<&Bus> = y.lanes.iter().filter_map(|l| l.first()).collect();
        let wanted: Vec<usize> = heads.iter().filter(|b| fronts.contains(&b.colour)).map(|b| b.id).collect();
        let any: Vec<usize> = heads.iter().map(|b| b.id).collect();
        let from = if wanted.is_empty() { &any } else { &wanted };
        let id = from[rng.below(from.len())];
        y.send(id);
    }
    y.done()
}

#[test]
fn levels_get_harder() {
    let mut rng = Rng::seeded(9);
    let mut rate = |level: u32| {
        (0..200).filter(|_| {
            let y = deal(level, &mut rng);
            careless(y, &mut rng)
        }).count() / 2
    };
    let rates: Vec<usize> = (1..=20).map(&mut rate).collect();
    println!("careless wins, % by level: {rates:?}");
    assert!(rates[0] >= 80, "the first level's gentle: {rates:?}");
    assert!(rates[16] < rates[0] / 2, "{rates:?}");
}

#[test]
fn clearing_a_level_starts_the_next() {
    let mut rng = Rng::seeded(10);
    let mut g = Game::new("t".into(), Start::Learner, &mut rng);
    for level in 1..=5 {
        assert_eq!(g.level, level);
        let plan = solve(&g.yard).unwrap();
        for (i, &id) in plan.iter().enumerate() {
            assert_eq!(g.send(id, &mut rng).cleared, i + 1 == plan.len());
        }
        assert!(!g.over);
    }
    let people: usize = (1..=5).map(|l| plan(l).buses * SEATS as usize).sum();
    assert_eq!(g.carried as usize, people);
    assert_eq!(g.view().stops.len(), STOPS);
}

#[test]
fn being_stuck_ends_the_game() {
    let mut rng = Rng::seeded(11);
    let mut g = Game::new("t".into(), Start::Learner, &mut rng);
    g.yard = yard([&[3, 3, 3, 3, 0, 0, 0, 0], &[1, 1, 1, 1, 2, 2, 2, 2]], &[&[0], &[2], &[2], &[3], &[1]]);
    g.send(0, &mut rng);
    g.send(1, &mut rng);
    assert!(!g.over);
    g.send(2, &mut rng);
    assert!(g.over);
    assert!(g.send(3, &mut rng).steps.is_empty());
}

#[test]
fn a_game_starts_where_its_told_and_goes_up_from_there() {
    let mut rng = Rng::seeded(12);
    for start in Start::ALL {
        assert_eq!(Start::from_id(start.id()), Some(start));
        assert_eq!(serde_json::to_value(start).unwrap(), start.id());
        let mut g = Game::new("t".into(), start, &mut rng);
        assert_eq!(g.level, start.level());
        assert_eq!(g.yard.buses_left(), start.info().buses);
        for id in solve(&g.yard).unwrap() {
            g.send(id, &mut rng);
        }
        assert_eq!(g.level, start.level() + 1);
    }
}

#[test]
fn a_game_saved_before_there_were_starts_still_loads() {
    let g = Game::new("t".into(), Start::Learner, &mut Rng::seeded(13));
    let mut old = serde_json::to_value(&g).unwrap();
    old.as_object_mut().unwrap().remove("start");
    old.as_object_mut().unwrap().remove("history");
    old["yard"].as_object_mut().unwrap().remove("vacated");
    let back: Game = serde_json::from_value(old).unwrap();
    assert_eq!((back.start, back.level), (Start::Learner, 1));
    assert!(!back.view().can_undo);
}

#[test]
fn undo_goes_back_a_bus_at_a_time_to_the_start_of_the_level() {
    let mut rng = Rng::seeded(14);
    let mut g = Game::new("t".into(), Start::Learner, &mut rng);
    assert!(!g.undo(), "nothing sent yet");
    for id in solve(&g.yard).unwrap() {
        g.send(id, &mut rng);
    }
    assert_eq!(g.level, 2);
    assert!(!g.view().can_undo && !g.undo(), "a finished level stays finished");

    let mut before = Vec::new();
    let plan = solve(&g.yard).unwrap();
    for &id in &plan[..plan.len() - 1] {
        before.push((g.yard.clone(), g.carried));
        g.send(id, &mut rng);
    }
    assert!(g.send(999, &mut rng).steps.is_empty(), "a refused bus isn't a move to take back");
    assert_eq!(g.history.len(), before.len());
    while let Some(was) = before.pop() {
        assert!(g.view().can_undo && g.undo());
        assert_eq!((g.yard.clone(), g.carried), was);
    }
    assert!(!g.view().can_undo);
}

#[test]
fn a_game_thats_over_cant_be_undone() {
    let mut rng = Rng::seeded(15);
    let mut g = Game::new("t".into(), Start::Learner, &mut rng);
    g.yard = yard([&[3, 3, 3, 3, 0, 0, 0, 0], &[1, 1, 1, 1, 2, 2, 2, 2]], &[&[0], &[2], &[2], &[3], &[1]]);
    for id in 0..3 {
        g.send(id, &mut rng);
    }
    assert!(g.over);
    assert!(!g.view().can_undo && !g.undo());
}
