//! Beating your own best: what to say about it, and how big a fuss to make.

use serde::Serialize;

/// What a result is measured in, and so whether more or less of it is better.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Measure {
    Score,
    Level,
    Moves,
    Misses,
    /// Seconds
    Time,
}

/// The result to beat, and how many seconds ago it was first set.
#[derive(Debug, Clone, Copy, PartialEq)]
pub struct Best {
    pub value: f64,
    pub age: i64,
}

/// A best beaten, for the app to celebrate.
#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Record {
    pub title: &'static str,
    pub detail: String,
    /// How big a win, over 0 and up to 1: by how much it beat the last one,
    /// and how long that had stood.
    pub size: f64,
}

/// Beating the last best by this share of it is as big as a win gets...
const BIG_MARGIN: f64 = 0.5;
/// ...and so is beating one that's stood this long.
const LONG_STOOD: f64 = 90.0 * DAY;
const DAY: f64 = 86_400.0;

impl Measure {
    pub fn higher_is_better(self) -> bool {
        matches!(self, Measure::Score | Measure::Level)
    }

    pub fn name(self) -> &'static str {
        match self {
            Measure::Score => "Score",
            Measure::Level => "Level",
            Measure::Moves => "Moves",
            Measure::Misses => "Misses",
            Measure::Time => "Time",
        }
    }

    fn title(self) -> &'static str {
        match self {
            Measure::Score => "New high score",
            Measure::Level => "Your furthest yet",
            Measure::Moves => "Your fewest moves yet",
            Measure::Misses => "Your fewest misses yet",
            Measure::Time => "Your fastest yet",
        }
    }

    /// As short as it goes, for up the side of a graph.
    pub fn mark(self, value: f64) -> String {
        match self {
            Measure::Time => self.show(value),
            _ => (value as i64).to_string(),
        }
    }

    pub fn show(self, value: f64) -> String {
        let n = value as i64;
        match self {
            Measure::Score => count(n, "point"),
            Measure::Level => format!("Level {n}"),
            Measure::Moves => count(n, "move"),
            Measure::Misses if n == 1 => "1 miss".into(),
            Measure::Misses => format!("{n} misses"),
            Measure::Time if n >= 3600 => format!("{}:{:02}:{:02}", n / 3600, n % 3600 / 60, n % 60),
            Measure::Time => format!("{}:{:02}", n / 60, n % 60),
        }
    }
}

fn count(n: i64, one: &str) -> String {
    format!("{n} {one}{}", if n == 1 { "" } else { "s" })
}

/// How long a best stood, if it's worth a mention.
fn stood(age: f64) -> Option<String> {
    let days = (age / DAY) as i64;
    Some(match days {
        ..=0 => return None,
        1..=13 => count(days, "day"),
        14..=59 => count(days / 7, "week"),
        60..=729 => count(days / 30, "month"),
        _ => count(days / 365, "year"),
    })
}

/// The record `value` sets, if it beats `best`. A first result isn't one, and
/// nor is a score where there was none: there was nothing to beat.
pub fn beaten(measure: Measure, value: f64, best: Option<Best>) -> Option<Record> {
    let best = best?;
    let gain = if measure.higher_is_better() { value - best.value } else { best.value - value };
    if gain <= 0.0 || best.value <= 0.0 {
        return None;
    }
    let margin = (gain / best.value / BIG_MARGIN).min(1.0);
    let age = best.age.max(0) as f64;
    // A week counts for something, though it's nothing beside three months.
    let long = (age / LONG_STOOD).sqrt().min(1.0);
    // Either will do for a big one, and both together are bigger.
    let size = 1.0 - (1.0 - margin) * (1.0 - long);

    let (now, was) = (measure.show(value), measure.show(best.value));
    let mut detail = if now == was {
        format!("{now}, by a whisker.")
    } else {
        format!("{now}, {} from {}.", if measure.higher_is_better() { "up" } else { "down" }, was.to_lowercase())
    };
    if let Some(time) = stood(age) {
        detail += &format!(" The old best stood for {time}.");
    }
    Some(Record { title: measure.title(), detail, size })
}

#[cfg(test)]
mod tests {
    use super::*;

    const DAYS: i64 = 86_400;

    fn best(value: f64, days: i64) -> Option<Best> {
        Some(Best { value, age: days * DAYS })
    }

    #[test]
    fn only_a_better_result_is_a_record() {
        assert!(beaten(Measure::Score, 100.0, None).is_none(), "the first one");
        assert!(beaten(Measure::Score, 100.0, best(0.0, 9)).is_none(), "nothing to beat");
        assert!(beaten(Measure::Score, 100.0, best(100.0, 9)).is_none(), "a tie");
        assert!(beaten(Measure::Score, 99.0, best(100.0, 9)).is_none());
        assert!(beaten(Measure::Score, 101.0, best(100.0, 9)).is_some());
        assert!(beaten(Measure::Moves, 41.0, best(40.0, 9)).is_none());
        assert!(beaten(Measure::Moves, 39.0, best(40.0, 9)).is_some());
        assert!(beaten(Measure::Misses, 0.0, best(1.0, 0)).is_some(), "down to none");
    }

    #[test]
    fn a_bigger_win_or_a_longer_wait_is_a_bigger_record() {
        let size = |value, days| beaten(Measure::Score, value, best(100.0, days)).unwrap().size;
        assert!(size(101.0, 0) < 0.05);
        assert!(size(101.0, 0) < size(120.0, 0) && size(120.0, 0) < size(150.0, 0));
        assert!(size(101.0, 0) < size(101.0, 7) && size(101.0, 7) < size(101.0, 60));
        assert!(size(120.0, 0) < size(120.0, 7), "both count");
        assert_eq!(size(150.0, 0), 1.0);
        assert_eq!(size(101.0, 90), 1.0);
        assert_eq!(size(900.0, 900), 1.0, "never more");
        assert!(size(101.0, -5) > 0.0, "a clock put back");
    }

    #[test]
    fn it_says_what_was_beaten() {
        let say = |m, value, was| beaten(m, value, was).unwrap().detail;
        assert_eq!(say(Measure::Score, 1240.0, best(980.0, 0)), "1240 points, up from 980 points.");
        assert_eq!(say(Measure::Moves, 31.0, best(40.0, 1)), "31 moves, down from 40 moves. The old best stood for 1 day.");
        assert_eq!(say(Measure::Level, 12.0, best(9.0, 21)), "Level 12, up from level 9. The old best stood for 3 weeks.");
        assert_eq!(say(Measure::Misses, 1.0, best(2.0, 100)), "1 miss, down from 2 misses. The old best stood for 3 months.");
        assert_eq!(say(Measure::Time, 247.2, best(3661.0, 800)), "4:07, down from 1:01:01. The old best stood for 2 years.");
        assert_eq!(say(Measure::Time, 247.2, best(247.9, 0)), "4:07, by a whisker.");
    }

    #[test]
    fn the_best_to_beat_is_the_first_of_equals() {
        let db = crate::db::Db::in_memory().unwrap();
        assert_eq!(db.best("g", &["a", "b"], Measure::Score).unwrap(), None);
        db.record_result("g", "", Some("a"), 7.0, 0).unwrap();
        db.age_results(3);
        for (category, value) in [("a", 7.0), ("a", 4.0), ("b", 5.0), ("c", 9.0)] {
            db.record_result("g", "", Some(category), value, 0).unwrap();
        }
        let high = db.best("g", &["b", "a"], Measure::Score).unwrap().unwrap();
        assert_eq!((high.value, high.age / DAYS), (7.0, 3));
        assert_eq!(db.best("g", &["a", "b"], Measure::Moves).unwrap().unwrap().value, 4.0);
    }
}
