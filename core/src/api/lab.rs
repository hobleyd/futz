//! Mad Lab methods.
//!
//! - `lab.catalog`: the levels, with stats
//! - `lab.current`: the rack in progress, or null
//! - `lab.new {level, seed?}`: deals a rack for that level. With a
//!   `seed`, the same seed deals the same rack on any phone, for a match.
//! - `lab.pour {from, to}`: `{poured, game}` (`poured` is 0 if it can't)
//! - `lab.undo`, `lab.restart`: the game
//! - `lab.hint`: `{hint, game}`
//! - `lab.abandon`
//!
//! A solved rack is recorded and its save cleared. Its result keeps the
//! number of moves (pours, undos and hints) in `seconds` (lower is better, like a time), so a level's
//! `best_moves` is the fewest moves it's been solved in.

use super::history::{Level as Past, Source};
use super::{arg, Core};
use crate::error::{Error, Result};
use crate::lab::game::Game;
use crate::lab::Level;
use crate::records::Measure;
use serde_json::{json, Value};

pub(super) const GAME: &str = "lab";
/// Racks to deal looking for one not dealt before.
const DEAL_TRIES: usize = 20;

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("lab.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_lab().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "pour" => pour(core, args),
        "undo" => core.with_lab(|g| Ok(g.undo())).map(|(_, g)| json!(g.view())),
        "restart" => core.with_lab(|g| {
            g.restart();
            Ok(())
        }).map(|(_, g)| json!(g.view())),
        "hint" => core.with_lab(|g| Ok(g.hint())).map(|(hint, g)| json!({ "hint": hint, "game": g.view() })),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method lab.{method}"))),
    })
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    Level::ALL
        .iter()
        .map(|&level| Past { id: level.id().into(), name: level.name().into(), graphs: vec![Source::new(Measure::Moves, level.id())] })
        .collect()
}

impl Core {
    fn load_lab(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a rack in play, or, once it's solved, records it and clears it.
    fn store_lab(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.solved {
            self.finish(&db, GAME, &game.puzzle(), game.level.id(), Measure::Moves, game.moves() as f64, game.hints)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    /// Runs `f` on the rack in progress, saves it and returns it.
    fn with_lab<T>(&self, f: impl FnOnce(&mut Game) -> Result<T>) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_lab()?.ok_or_else(|| Error::new("There's no experiment in progress."))?;
        let out = f(&mut game)?;
        self.store_lab(&game)?;
        Ok((out, game))
    }
}

fn catalog(core: &Core) -> Result<Value> {
    let db = core.db();
    let mut levels = Vec::new();
    for level in Level::ALL {
        let stats = db.stats(GAME, level.id())?;
        levels.push(json!({
            "level": level.info(),
            "solved": stats.solved,
            "clean": stats.clean,
            "best_moves": stats.best_seconds.map(|m| m as u32),
        }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({ "levels": levels, "in_progress": in_progress }))
}

/// A rack for the level, one not dealt before if it can find one.
fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let id: String = arg(args, "level")?;
    let level = Level::from_id(&id).ok_or_else(|| Error::new(format!("no level called {id}")))?;
    let seeded = super::seed(args);
    let mut rng = seeded.clone().unwrap_or_else(|| core.rng().clone());
    let mut game = Game::deal(rng.id(), level, &mut rng);
    if seeded.is_none() {
        for _ in 0..DEAL_TRIES {
            if !core.db().was_dealt(GAME, &game.puzzle())? {
                break;
            }
            game = Game::deal(rng.id(), level, &mut rng);
        }
        *core.rng() = rng;
    }
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    core.db().mark_dealt(GAME, &game.puzzle())?;
    core.store_lab(&game)?;
    Ok(json!(game.view()))
}

fn pour(core: &Core, args: &Value) -> Result<Value> {
    let from: usize = arg(args, "from")?;
    let to: usize = arg(args, "to")?;
    let (poured, game) = core.with_lab(|g| g.pour(from, to))?;
    Ok(json!({ "poured": poured, "game": game.view() }))
}

