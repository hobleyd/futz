//! Dealing a level. It's made by running one backwards: buses go out in some
//! order, a few at the stops at once, and each person joins a queue in the
//! order they'd board. So there's a way through, and a search confirms it.

use super::yard::{Bus, Yard};
use super::{COLOURS, LANE_DEPTH, QUEUES, SEATS};
use crate::rng::Rng;
use std::collections::HashSet;

/// How hard a level is.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct Plan {
    pub colours: usize,
    pub buses: usize,
    pub lanes: usize,
    /// Buses loading at once in the way through it's made from: one fewer
    /// than there are stops leaves room for a mistake.
    pub loading: usize,
    /// The chance in 100 that the next person's dressed like the last one.
    pub alike: usize,
}

/// Levels get harder up to about 17, then stay there.
pub fn plan(level: u32) -> Plan {
    let l = level.max(1) as usize;
    let buses = (l + 3).min(20);
    Plan {
        colours: (3 + (l - 1) / 2).min(COLOURS),
        buses,
        lanes: match buses {
            0..=9 => 3,
            10..=14 => 4,
            _ => 5,
        },
        loading: if l < 4 { 2 } else { 3 },
        alike: 80 - (l * 3).min(40),
    }
}

/// Deals tried, looking for one that can be finished. Nearly every one can
/// (see the tests), so this is only a backstop.
const DEALS: usize = 200;

pub fn deal(level: u32, rng: &mut Rng) -> Yard {
    let plan = plan(level);
    let mut yard = draw(plan, rng);
    for _ in 1..DEALS {
        if solve(&yard).is_some() {
            break;
        }
        yard = draw(plan, rng);
    }
    yard
}

pub(crate) fn draw(plan: Plan, rng: &mut Rng) -> Yard {
    let mut palette: Vec<u8> = (0..COLOURS as u8).collect();
    rng.shuffle(&mut palette);
    // Every colour in play gets a bus before any gets a second.
    let mut order: Vec<u8> = (0..plan.buses).map(|i| palette[i % plan.colours]).collect();
    rng.shuffle(&mut order);

    // The queues: people in the order they'd board.
    let mut queues = vec![Vec::new(); QUEUES];
    let mut coming = order.iter().copied();
    let mut loading: Vec<(u8, u8)> = Vec::new();
    let mut last: Option<(u8, usize)> = None;
    loop {
        while loading.len() < plan.loading {
            let Some(colour) = coming.next() else { break };
            loading.push((colour, SEATS));
        }
        if loading.is_empty() {
            break;
        }
        let again = last.and_then(|(colour, queue)| loading.iter().position(|b| b.0 == colour).map(|i| (i, queue)));
        let (i, queue) = match again {
            Some(same) if rng.below(100) < plan.alike => same,
            _ => {
                // Whichever queue's shorter, two times in three.
                let short = usize::from(queues[1].len() < queues[0].len());
                (rng.below(loading.len()), if rng.below(3) < 2 { short } else { 1 - short })
            }
        };
        let colour = loading[i].0;
        queues[queue].push(colour);
        last = Some((colour, queue));
        loading[i].1 -= 1;
        if loading[i].1 == 0 {
            loading.remove(i);
        }
    }

    // The depot: each bus goes behind the ones that leave before it.
    let mut lanes: Vec<Vec<Bus>> = vec![Vec::new(); plan.lanes];
    for (id, &colour) in order.iter().enumerate() {
        let open: Vec<usize> = (0..lanes.len()).filter(|&l| lanes[l].len() < LANE_DEPTH).collect();
        let lane = open[rng.below(open.len())];
        lanes[lane].push(Bus { id, colour, aboard: 0 });
    }
    Yard::new(queues, lanes)
}

/// The buses to send, in order, to finish `yard`; `None` if there's no way.
/// A search of every order, remembering the dead ends: at most a few
/// thousand positions, since each lane only ever empties from the front.
pub fn solve(yard: &Yard) -> Option<Vec<usize>> {
    fn search(yard: &Yard, dead: &mut HashSet<Yard>, sent: &mut Vec<usize>) -> bool {
        if yard.done() {
            return true;
        }
        if yard.stuck() || dead.contains(&yard.position()) {
            return false;
        }
        for bus in yard.lanes.iter().filter_map(|l| l.first()) {
            let mut next = yard.clone();
            if next.send(bus.id).is_empty() {
                continue;
            }
            sent.push(bus.id);
            if search(&next, dead, sent) {
                return true;
            }
            sent.pop();
        }
        dead.insert(yard.position());
        false
    }
    let mut sent = Vec::new();
    search(yard, &mut HashSet::new(), &mut sent).then_some(sent)
}
