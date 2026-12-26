//! Bus Stop methods.
//!
//! - `bus.catalog`: games played, the furthest level, whether one's in progress
//! - `bus.current`: the game in progress, or null
//! - `bus.new`: starts a game at level 1
//! - `bus.send {bus}`: sends that bus to a free stop: `{steps, cleared, game,
//!   best}`. When `cleared`, `game` is already at the start of the next level.
//! - `bus.abandon`
//!
//! A finished game is recorded and its save cleared; its result keeps the
//! level it reached in `seconds` (higher is better).

use super::{arg, Core};
use crate::bus::game::Game;
use crate::error::{Error, Result};
use serde_json::{json, Value};

const GAME: &str = "bus";
const CATEGORY: &str = "classic";

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("bus.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_bus().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core),
        "send" => send(core, args),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method bus.{method}"))),
    })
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
            db.record_result(GAME, &game.id, Some(CATEGORY), f64::from(game.level), 0)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    fn best_bus(&self) -> Result<(u32, Option<u32>)> {
        let (played, best) = self.db().high_score(GAME, CATEGORY)?;
        Ok((played, best.map(|b| b as u32)))
    }
}

fn catalog(core: &Core) -> Result<Value> {
    let (played, best) = core.best_bus()?;
    let in_progress = core.db().load(GAME)?.is_some();
    Ok(json!({ "played": played, "best": best, "in_progress": in_progress }))
}

fn new_game(core: &Core) -> Result<Value> {
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut rng = core.rng().clone();
    let id = rng.id();
    let game = Game::new(id, &mut rng);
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
    let (_, best) = core.best_bus()?;
    Ok(json!({ "steps": sent.steps, "cleared": sent.cleared, "game": game.view(), "best": best }))
}
