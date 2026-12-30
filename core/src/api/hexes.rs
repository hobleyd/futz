//! Hexes methods.
//!
//! - `hexes.catalog`: the levels, with stats
//! - `hexes.current`: the board in progress, or null
//! - `hexes.new {level, seed?}`: deals a board for that level. With a
//!   `seed`, the same seed deals the same board on any phone, for a match.
//! - `hexes.move {from, to}`: `{move, game}` (`move` is null if it can't go there)
//! - `hexes.undo`, `hexes.restart`: the game
//! - `hexes.finish`: ends the game for the score so far
//! - `hexes.abandon`: drops it, unrecorded
//!
//! A game that's over (emptied, or finished) is recorded and its save
//! cleared. Every one is recorded under its level with its score in
//! `seconds` (higher is better); an emptied board is also recorded under
//! `<level>.cleared` with its moves in `seconds` (lower is better).

use super::history::{Level as Past, Source};
use super::{arg, Core};
use crate::error::{Error, Result};
use crate::hexes::game::Game;
use crate::hexes::Level;
use crate::records::Measure;
use serde_json::{json, Value};

pub(super) const GAME: &str = "hexes";
/// Boards to deal looking for one not dealt before.
const DEAL_TRIES: usize = 20;

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("hexes.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_hexes().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "move" => play(core, args),
        "undo" => core.with_hexes(|g| Ok(g.undo())).map(|(_, g)| json!(g.view())),
        "restart" => core.with_hexes(|g| {
            g.restart();
            Ok(())
        }).map(|(_, g)| json!(g.view())),
        "finish" => core.with_hexes(|g| {
            g.finish();
            Ok(())
        }).map(|(_, g)| json!(g.view())),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method hexes.{method}"))),
    })
}

fn cleared_category(level: Level) -> String {
    format!("{}.cleared", level.id())
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    Level::ALL
        .iter()
        .map(|&level| Past {
            id: level.id().into(),
            name: level.name().into(),
            graphs: vec![Source::new(Measure::Score, level.id()), Source::new(Measure::Moves, cleared_category(level))],
        })
        .collect()
}

impl Core {
    fn load_hexes(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a board in play, or, once it's over, records it and clears it.
    fn store_hexes(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.over() {
            self.finish(&db, GAME, &game.puzzle(), game.level.id(), Measure::Score, game.score() as f64, 0)?;
            if game.cleared() {
                self.finish(&db, GAME, &game.puzzle(), &cleared_category(game.level), Measure::Moves, game.moves() as f64, 0)?;
            }
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    /// Runs `f` on the board in progress, saves it and returns it.
    fn with_hexes<T>(&self, f: impl FnOnce(&mut Game) -> Result<T>) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_hexes()?.ok_or_else(|| Error::new("There's no board of hexes in progress."))?;
        let out = f(&mut game)?;
        self.store_hexes(&game)?;
        Ok((out, game))
    }
}

fn catalog(core: &Core) -> Result<Value> {
    let db = core.db();
    let mut levels = Vec::new();
    for level in Level::ALL {
        let (played, best) = db.high_score(GAME, level.id())?;
        let cleared = db.stats(GAME, &cleared_category(level))?;
        levels.push(json!({
            "level": level.info(),
            "played": played,
            "best": best.map(|b| b as u32),
            "cleared": cleared.solved,
            "best_moves": cleared.best_seconds.map(|m| m as u32),
        }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({ "levels": levels, "in_progress": in_progress }))
}

/// A board for the level, one not dealt before if it can find one.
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
    core.store_hexes(&game)?;
    Ok(json!(game.view()))
}

fn play(core: &Core, args: &Value) -> Result<Value> {
    let from: usize = arg(args, "from")?;
    let to: usize = arg(args, "to")?;
    let (out, game) = core.with_hexes(|g| g.play(from, to))?;
    Ok(json!({ "move": out, "game": game.view() }))
}
