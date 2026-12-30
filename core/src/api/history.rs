//! Every game's past results, for its graph.
//!
//! - `history.results {game}`: `{latest, levels}`. `levels` are those of the
//!   game's levels that have been finished, each with a graph for each thing
//!   it's measured in; `latest` is the one finished last.
//!
//! A graph has the last `SHOWN` results, oldest first, out of `count`, and
//! the marks to put up its side, lowest first, which take in the best too.

use super::{anagram, arg, arrows, blocks, bus, hexes, lab, sudoku, Core};
use crate::error::{Error, Result};
use crate::records::Measure;
use serde::Serialize;
use serde_json::{json, Value};

/// As many as can be told apart across a phone.
const SHOWN: usize = 50;

/// A level of a game, and where its results are.
pub(super) struct Level {
    pub id: String,
    pub name: String,
    pub graphs: Vec<Source>,
}

/// Where one kind of result is recorded.
pub(super) struct Source {
    pub measure: Measure,
    pub category: String,
    /// Another category with results from before they were kept in this one,
    /// and with noughts since that aren't results.
    pub older: Option<String>,
}

impl Source {
    pub fn new(measure: Measure, category: impl Into<String>) -> Source {
        Source { measure, category: category.into(), older: None }
    }
}

#[derive(Serialize)]
struct Mark {
    value: f64,
    text: String,
}

#[derive(Serialize)]
struct Point {
    /// Which attempt at the level it was, from 1.
    number: usize,
    value: f64,
    text: String,
    /// Seconds since 1970.
    at: i64,
}

#[derive(Serialize)]
struct Graph {
    name: &'static str,
    lower_is_better: bool,
    count: usize,
    best: Mark,
    marks: Vec<Mark>,
    results: Vec<Point>,
}

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("history.")?;
    Some(match method {
        "results" => arg::<String>(args, "game").and_then(|game| results(core, &game)),
        _ => Err(Error::new(format!("unknown method history.{method}"))),
    })
}

fn results(core: &Core, game: &str) -> Result<Value> {
    let levels = match game {
        sudoku::GAME => sudoku::history(),
        anagram::GAME => anagram::history(),
        lab::GAME => lab::history(),
        blocks::GAME => blocks::history(),
        hexes::GAME => hexes::history(),
        bus::GAME => bus::history(),
        arrows::GAME => arrows::history(),
        _ => return Err(Error::new(format!("no game called {game}"))),
    };
    let db = core.db();
    let mut out = Vec::new();
    let mut latest: Option<(i64, String)> = None;
    for level in levels {
        let mut graphs = Vec::new();
        for source in &level.graphs {
            let all = db.results(game, &source.category, source.older.as_deref())?;
            let Some(last) = all.last() else { continue };
            if latest.as_ref().is_none_or(|(id, _)| last.id > *id) {
                latest = Some((last.id, level.id.clone()));
            }
            let points = all.iter().enumerate().map(|(i, r)| (i + 1, r.value, r.at)).collect();
            graphs.push(graph(source.measure, points));
        }
        if !graphs.is_empty() {
            out.push(json!({ "id": level.id, "name": level.name, "graphs": graphs }));
        }
    }
    Ok(json!({ "latest": latest.map(|(_, id)| id), "levels": out }))
}

/// `all` isn't empty: each result's number, value and when.
fn graph(measure: Measure, all: Vec<(usize, f64, i64)>) -> Graph {
    let values = all.iter().map(|r| r.1);
    let best = if measure.higher_is_better() { values.fold(f64::MIN, f64::max) } else { values.fold(f64::MAX, f64::min) };
    let shown = &all[all.len().saturating_sub(SHOWN)..];
    let low = shown.iter().map(|r| r.1).fold(best, f64::min);
    let high = shown.iter().map(|r| r.1).fold(best, f64::max);
    Graph {
        name: measure.name(),
        lower_is_better: !measure.higher_is_better(),
        count: all.len(),
        best: Mark { value: best, text: measure.show(best) },
        marks: marks(measure, low, high).into_iter().map(|value| Mark { value, text: measure.mark(value) }).collect(),
        results: shown.iter().map(|&(number, value, at)| Point { number, value, text: measure.show(value), at }).collect(),
    }
}

/// Round numbers from `low` or just under to `high` or just over: at least
/// two, and at most six.
fn marks(measure: Measure, low: f64, high: f64) -> Vec<f64> {
    let times = [1.0, 2.0, 5.0, 10.0, 15.0, 30.0, 60.0, 120.0, 300.0, 600.0, 900.0, 1800.0];
    let steps: Box<dyn Iterator<Item = f64>> = if measure == Measure::Time {
        Box::new(times.into_iter().chain((0..).map(|n| 3600.0 * f64::powi(2.0, n))))
    } else {
        Box::new((0..).flat_map(|n| [1.0, 2.0, 5.0].map(|s| s * f64::powi(10.0, n))))
    };
    for step in steps {
        let (mut from, mut to) = ((low / step).floor(), (high / step).ceil());
        if to - from > 5.0 {
            continue;
        }
        // All the same: leave some space round it.
        if from == to {
            from = if from == 0.0 { 0.0 } else { from - 1.0 };
            to += 1.0;
        }
        return (from as i64..=to as i64).map(|n| n as f64 * step).collect();
    }
    unreachable!("the steps go on for ever")
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn marks_are_round_and_take_in_every_result() {
        assert_eq!(marks(Measure::Moves, 31.0, 47.0), [30.0, 35.0, 40.0, 45.0, 50.0]);
        assert_eq!(marks(Measure::Score, 0.0, 1240.0), [0.0, 500.0, 1000.0, 1500.0]);
        assert_eq!(marks(Measure::Time, 247.2, 700.0), [240.0, 360.0, 480.0, 600.0, 720.0]);
        assert_eq!(marks(Measure::Misses, 0.0, 0.0), [0.0, 1.0], "never under nought");
        assert_eq!(marks(Measure::Level, 6.0, 6.0), [5.0, 6.0, 7.0]);
        assert_eq!(marks(Measure::Score, -5.0, -5.0), [-6.0, -5.0, -4.0], "an Anagrams score can be");
        assert_eq!(marks(Measure::Score, -5.0, 45.0), [-20.0, 0.0, 20.0, 40.0, 60.0]);
        for measure in [Measure::Score, Measure::Time] {
            for low in [0.0, 0.4, 3.0, 59.9, 1234.5, 90_000.0] {
                for more in [0.0, 0.2, 1.0, 7.0, 333.3, 5e6] {
                    let m = marks(measure, low, low + more);
                    assert!((2..=6).contains(&m.len()), "{m:?}");
                    assert!(m[0] <= low && low + more <= m[m.len() - 1], "{low} + {more}: {m:?}");
                }
            }
        }
    }

    #[test]
    fn a_graph_has_the_latest_results_and_the_best_of_all() {
        let all: Vec<_> = (1..=60).map(|n| (n, if n == 1 { 5.0 } else { 40.0 }, n as i64)).collect();
        let g = graph(Measure::Moves, all);
        assert_eq!((g.count, g.results.len()), (60, SHOWN));
        assert_eq!((g.results[0].number, g.results[SHOWN - 1].number), (11, 60));
        assert_eq!((g.best.value, g.best.text.as_str()), (5.0, "5 moves"));
        assert!(g.lower_is_better && g.marks[0].value <= 5.0, "room for the best, though it's too old to show");
    }
}
