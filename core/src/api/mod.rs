//! What the app can ask of the engine. Every call is `method` + JSON
//! arguments → JSON result, so the Swift side needs only one C function (see
//! `ffi.rs`). Calls block; the app makes them off the main thread.
//!
//! Each game has its own module with a `handle` function that answers the
//! methods it owns (prefixed with the game's name) and passes on the rest:
//!
//! - `sudoku`: `sudoku.*`
//! - `anagram`: `anagram.*`
//! - `lab`: `lab.*` (Mad Lab)
//! - `blocks`: `blocks.*` (Toy Blocks)
//! - `hexes`: `hexes.*` (Hexes)
//! - `bus`: `bus.*` (Bus Stop)
//! - `arrows`: `arrows.*` (Arrows)
//!
//! and `history`, `history.*`, has the past results of them all.

mod anagram;
mod arrows;
mod blocks;
mod bus;
mod hexes;
mod history;
mod lab;
mod sudoku;
#[cfg(test)]
mod tests;

use crate::anagram::dictionary::Dictionary;
use crate::db::Db;
use crate::error::{Error, Result};
use crate::records::{beaten, Best, Measure, Record};
use crate::rng::Rng;
use serde::Deserialize;
use serde_json::Value;
use std::path::PathBuf;
use std::sync::{Arc, Mutex, MutexGuard};

pub struct Core {
    #[allow(dead_code)]
    data_dir: PathBuf,
    db: Mutex<Db>,
    rng: Mutex<Rng>,
    /// Game calls change one saved game, so they run one at a time.
    play: Mutex<()>,
    /// A best just beaten, till `take_record` tells the app.
    record: Mutex<Option<Record>>,
}

/// The dictionary (dict.db), once a call has given its path, and that path.
/// Kept for the whole process: the app opens a second engine for matches
/// against another phone, and one copy of the word list will do for both.
static DICTIONARY: Mutex<Option<(PathBuf, Arc<Dictionary>)>> = Mutex::new(None);

/// The `seed` a match deals from, so both phones deal the same game. Without
/// one, a game is dealt at random (and not one dealt before).
fn seed(args: &Value) -> Option<Rng> {
    opt::<u64>(args, "seed").map(Rng::seeded)
}

/// A required argument.
fn arg<T: for<'de> Deserialize<'de>>(args: &Value, key: &str) -> Result<T> {
    serde_json::from_value(args.get(key).cloned().unwrap_or(Value::Null))
        .map_err(|_| Error::new(format!("missing or bad argument `{key}`")))
}

/// An optional argument.
fn opt<T: for<'de> Deserialize<'de>>(args: &Value, key: &str) -> Option<T> {
    args.get(key).cloned().and_then(|v| serde_json::from_value(v).ok())
}

/// Each game's handler: `None` if the method isn't one of its own.
type Handler = fn(&Core, &str, &Value) -> Option<Result<Value>>;
const HANDLERS: &[Handler] = &[sudoku::handle, anagram::handle, lab::handle, blocks::handle, hexes::handle, bus::handle, arrows::handle, history::handle];

impl Core {
    pub fn open(data_dir: impl Into<PathBuf>) -> Result<Core> {
        let data_dir = data_dir.into();
        std::fs::create_dir_all(&data_dir)?;
        let db = Db::open(&data_dir.join("futz.db"))?;
        Ok(Core::with_db(data_dir, db, Rng::from_entropy()))
    }

    pub fn with_db(data_dir: PathBuf, db: Db, rng: Rng) -> Core {
        Core { data_dir, db: Mutex::new(db), rng: Mutex::new(rng), play: Mutex::new(()), record: Mutex::new(None) }
    }

    pub fn call(&self, method: &str, args: &Value) -> Result<Value> {
        HANDLERS
            .iter()
            .find_map(|handle| handle(self, method, args))
            .unwrap_or_else(|| Err(Error::new(format!("unknown method {method}"))))
    }

    /// The best the last call beat, if it did: once, then it's forgotten.
    pub fn take_record(&self) -> Option<Record> {
        self.record.lock().unwrap_or_else(|e| e.into_inner()).take()
    }

    /// Records a game's result, noting if it beats the best under `category`.
    #[allow(clippy::too_many_arguments)]
    fn finish(&self, db: &Db, game: &str, puzzle: &str, category: &str, measure: Measure, value: f64, hints: u32) -> Result<()> {
        let best = db.best(game, &[category], measure)?;
        db.record_result(game, puzzle, Some(category), value, hints)?;
        self.note(measure, value, best);
        Ok(())
    }

    /// Notes a result that beats `best`. If a game beats two at once, the
    /// bigger win's the one to celebrate.
    fn note(&self, measure: Measure, value: f64, best: Option<Best>) {
        let Some(new) = beaten(measure, value, best) else { return };
        let mut record = self.record.lock().unwrap_or_else(|e| e.into_inner());
        if record.as_ref().is_none_or(|r| new.size > r.size) {
            *record = Some(new);
        }
    }

    fn db(&self) -> MutexGuard<'_, Db> {
        self.db.lock().unwrap_or_else(|e| e.into_inner())
    }

    fn rng(&self) -> MutexGuard<'_, Rng> {
        self.rng.lock().unwrap_or_else(|e| e.into_inner())
    }
}
