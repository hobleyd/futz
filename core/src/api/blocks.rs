//! Toy Blocks methods.
//!
//! - `blocks.catalog`: games played, the best score, whether one's in progress
//! - `blocks.current`: the game in progress, or null
//! - `blocks.new`: starts a game
//! - `blocks.place {slot, row, col}`: puts the piece in hand `slot` with its
//!   top-left at `(row, col)`: `{placement, game, best}`
//! - `blocks.abandon`
//!
//! A finished game is recorded and its save cleared; its result keeps the
//! score in `seconds` (higher is better).

use super::{arg, Core};
use crate::blocks::game::Game;
use crate::error::{Error, Result};
use serde_json::{json, Value};

const GAME: &str = "blocks";
const CATEGORY: &str = "classic";

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("blocks.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_blocks().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core),
        "place" => place(core, args),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method blocks.{method}"))),
    })
}

impl Core {
    fn load_blocks(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a game in play, or, once it's over, records it and clears it.
    fn store_blocks(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.over {
            db.record_result(GAME, &game.id, Some(CATEGORY), f64::from(game.score), 0)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    fn best_blocks(&self) -> Result<(u32, Option<u32>)> {
        let (played, best) = self.db().high_score(GAME, CATEGORY)?;
        Ok((played, best.map(|b| b as u32)))
    }
}

fn catalog(core: &Core) -> Result<Value> {
    let (played, best) = core.best_blocks()?;
    let in_progress = core.db().load(GAME)?.is_some();
    Ok(json!({ "played": played, "best": best, "in_progress": in_progress }))
}

fn new_game(core: &Core) -> Result<Value> {
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut rng = core.rng().clone();
    let game = Game::new(rng.id(), &mut rng);
    *core.rng() = rng;
    core.store_blocks(&game)?;
    Ok(json!(game.view()))
}

fn place(core: &Core, args: &Value) -> Result<Value> {
    let slot: usize = arg(args, "slot")?;
    let row: usize = arg(args, "row")?;
    let col: usize = arg(args, "col")?;
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let mut game = core.load_blocks()?.ok_or_else(|| Error::new("There's no game of blocks in progress."))?;
    let mut rng = core.rng().clone();
    let placement = game.place(slot, row, col, &mut rng)?;
    *core.rng() = rng;
    core.store_blocks(&game)?;
    let (_, best) = core.best_blocks()?;
    Ok(json!({ "placement": placement, "game": game.view(), "best": best }))
}
