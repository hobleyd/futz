//! Bus Stop methods.
//!
//! - `bus.catalog`: the places to start, with games played and the furthest
//!   level from each, and whether one's in progress
//! - `bus.current`: the game in progress, or null
//! - `bus.new {start}`: starts a game there
//! - `bus.send {bus}`: sends that bus to a free stop: `{steps, cleared, game}`.
//!   When `cleared`, `game` is already at the start of the next level.
//! - `bus.undo`: the game, with the last bus sent this level taken back
//! - `bus.abandon`
//!
//! A finished game is recorded and its save cleared; it's filed
//! under where it started, with the level it reached in `seconds` (higher is
//! better).

use super::history::{Level as Past, Source};
use super::{arg, Core};
use crate::bus::game::Game;
use crate::bus::Start;
use crate::error::{Error, Result};
use crate::records::Measure;
use serde_json::{json, Value};

pub(super) const GAME: &str = "bus";

/// What a game's result is filed under: where it started. The first keeps
/// the name from when every game started there.
fn category(start: Start) -> &'static str {
    match start {
        Start::Learner => "classic",
        other => other.id(),
    }
}

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("bus.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_bus().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "send" => send(core, args),
        "undo" => undo(core),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method bus.{method}"))),
    })
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    Start::ALL
        .iter()
        .map(|&start| Past { id: start.id().into(), name: start.info().name.into(), graphs: vec![Source::new(Measure::Level, category(start))] })
        .collect()
}

impl Core {
    fn load_bus(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a game in play, or, once it's over, records it and clears it.
    fn store_bus(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.over {
            self.finish(&db, GAME, &game.id, category(game.start), Measure::Level, f64::from(game.level), 0)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }
}

fn catalog(core: &Core) -> Result<Value> {
    let db = core.db();
    let mut starts = Vec::new();
    for start in Start::ALL {
        let (played, best) = db.high_score(GAME, category(start))?;
        starts.push(json!({ "start": start.info(), "played": played, "best": best.map(|b| b as u32) }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({ "starts": starts, "in_progress": in_progress }))
}

fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let start: String = arg(args, "start")?;
    let start = Start::from_id(&start).ok_or_else(|| Error::new(format!("nowhere to start called {start}")))?;
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut rng = core.rng().clone();
    let id = rng.id();
    let game = Game::new(id, start, &mut rng);
    *core.rng() = rng;
    core.store_bus(&game)?;
    Ok(json!(game.view()))
}

fn send(core: &Core, args: &Value) -> Result<Value> {
    let bus: usize = arg(args, "bus")?;
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut game = core.load_bus()?.ok_or_else(|| Error::new("There's no game of Bus Stop in progress."))?;
    let mut rng = core.rng().clone();
    let sent = game.send(bus, &mut rng);
    *core.rng() = rng;
    core.store_bus(&game)?;
    Ok(json!({ "steps": sent.steps, "cleared": sent.cleared, "game": game.view() }))
}

fn undo(core: &Core) -> Result<Value> {
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut game = core.load_bus()?.ok_or_else(|| Error::new("There's no game of Bus Stop in progress."))?;
    if game.undo() {
        core.store_bus(&game)?;
    }
    Ok(json!(game.view()))
}
