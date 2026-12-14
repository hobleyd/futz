//! Builds the puzzle bank, `bank/sudoku.txt`: generates puzzles on every core
//! and keeps up to `PER` for each rule, by the hardest rule each needs.
//!
//!     cargo run --release --example build_bank -- [minutes] [per rule] [seed]
//!
//! Defaults: 10 minutes, 60 per rule, seed 1. It keeps what the bank already
//! has and tops each rule up to the limit, so a rare rule can be filled over
//! several runs (use a different seed each time). Puzzles the rules can't finish are
//! dropped. Easy rules fill in seconds; Jellyfish and the Quads are rare.
//! A third of puzzles stop at a random clue floor so the easiest rules
//! (Full House especially, which minimal puzzles never need alone) get some.

use futz_core::rng::Rng;
use futz_core::sudoku::format;
use futz_core::sudoku::generate::generate_with_floor;
use futz_core::sudoku::technique::Technique;
use std::collections::{HashMap, HashSet};
use std::io::Write;
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

fn main() {
    let args: Vec<String> = std::env::args().collect();
    let minutes: f64 = args.get(1).and_then(|s| s.parse().ok()).unwrap_or(10.0);
    let per: usize = args.get(2).and_then(|s| s.parse().ok()).unwrap_or(60);
    let seed: u64 = args.get(3).and_then(|s| s.parse().ok()).unwrap_or(1);
    let deadline = Instant::now() + Duration::from_secs_f64(minutes * 60.0);

    let path = concat!(env!("CARGO_MANIFEST_DIR"), "/bank/sudoku.txt");
    let mut existing: HashMap<Technique, Vec<String>> = HashMap::new();
    for e in futz_core::sudoku::bank::parse_entries(&std::fs::read_to_string(path).unwrap_or_default()) {
        existing.entry(e.technique).or_default().push(e.puzzle);
    }
    let seen: HashSet<String> = existing.values().flatten().cloned().collect();
    let found = Arc::new(Mutex::new(existing));
    let seen = Arc::new(Mutex::new(seen));
    let generated = Arc::new(Mutex::new(0usize));
    let threads = std::thread::available_parallelism().map_or(4, |n| n.get());

    let handles: Vec<_> = (0..threads)
        .map(|t| {
            let (found, seen, generated) = (found.clone(), seen.clone(), generated.clone());
            std::thread::spawn(move || {
                let mut rng = Rng::seeded(seed.wrapping_mul(1_000_003).wrapping_add(t as u64));
                while Instant::now() < deadline {
                    // A third stop digging at a floor, for the easiest rules.
                    // (Full House alone needs 60 or more.)
                    let floor = if rng.below(3) == 0 { 28 + rng.below(50) } else { 0 };
                    let g = generate_with_floor(&mut rng, floor);
                    *generated.lock().unwrap() += 1;
                    let Some(t) = g.grade.hardest else { continue };
                    let text = format(&g.puzzle);
                    let mut found = found.lock().unwrap();
                    let list = found.entry(t).or_default();
                    if list.len() < per && seen.lock().unwrap().insert(text.clone()) {
                        list.push(text);
                    }
                    if Technique::ALL.iter().all(|t| found.get(t).map_or(0, Vec::len) >= per) {
                        return;
                    }
                }
            })
        })
        .collect();

    let report = || {
        let found = found.lock().unwrap();
        let counts: Vec<String> = Technique::ALL.iter().map(|t| format!("{} {}", t.id(), found.get(t).map_or(0, Vec::len))).collect();
        eprintln!("{} generated: {}", generated.lock().unwrap(), counts.join(", "));
    };
    while handles.iter().any(|h| !h.is_finished()) {
        std::thread::sleep(Duration::from_secs(15));
        report();
    }
    for h in handles {
        h.join().unwrap();
    }

    let snapshot = found.lock().unwrap().clone();
    let mut out = std::fs::File::create(path).unwrap();
    writeln!(out, "# Built by examples/build_bank.rs; seed {seed}, up to {per} per rule.").unwrap();
    writeln!(out, "# <81 cells, . for empty> <hardest rule>").unwrap();
    for t in Technique::ALL {
        let mut list = snapshot.get(&t).cloned().unwrap_or_default();
        list.sort();
        for p in list {
            writeln!(out, "{p} {}", t.id()).unwrap();
        }
    }
    report();
    eprintln!("wrote {path}");
}
