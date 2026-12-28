//! Arrows methods.
//!
//! - `arrows.catalog`: the levels, with stats
//! - `arrows.current`: the cube in progress, or null
//! - `arrows.new {level}`: deals a cube
//! - `arrows.tap {arrow}`: `{slide, game}`: `slide.hit` is the arrow in the
//!   way, or null if it got to the edge
//! - `arrows.restart`: the game
//!
//! A cleared cube is recorded and its save cleared. Its result keeps the
//! misses in both `seconds` (lower is better, like a time) and `hints` (so
//! the cubes cleared `clean` are those without a miss).

use super::{arg, Core};
use crate::arrows::game::Game;
use crate::arrows::Level;
use crate::error::{Error, Result};
use crate::records::Measure;
use serde_json::{json, Value};

const GAME: &str = "arrows";

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("arrows.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_arrows().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "tap" => tap(core, args),
        "restart" => core.with_arrows(|g| {
            g.restart();
            Ok(())
        }).map(|(_, g)| json!(g.view())),
        _ => Err(Error::new(format!("unknown method arrows.{method}"))),
    })
}

impl Core {
    fn load_arrows(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Runs `f` on the cube in progress and returns it, saved; or, once it's
    /// cleared, recorded.
    fn with_arrows<T>(&self, f: impl FnOnce(&mut Game) -> Result<T>) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_arrows()?.ok_or_else(|| Error::new("There's no cube in progress."))?;
        let out = f(&mut game)?;
        let db = self.db();
        if game.solved() {
            self.finish(&db, GAME, &game.puzzle(), game.level.id(), Measure::Misses, game.misses as f64, game.misses)?;
            db.clear(GAME)?;
        } else {
            db.save(GAME, &serde_json::to_string(&game)?)?;
        }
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
            "cleared": stats.solved,
            "clean": stats.clean,
            "fewest_misses": stats.best_seconds.map(|m| m as u32),
        }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({ "levels": levels, "in_progress": in_progress }))
}

fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let id: String = arg(args, "level")?;
    let level = Level::from_id(&id).ok_or_else(|| Error::new(format!("no level called {id}")))?;
    let mut rng = core.rng().clone();
    let game = Game::deal(rng.id(), level, &mut rng);
    *core.rng() = rng;
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    core.db().save(GAME, &serde_json::to_string(&game)?)?;
    Ok(json!(game.view()))
}

fn tap(core: &Core, args: &Value) -> Result<Value> {
    let arrow: usize = arg(args, "arrow")?;
    let (slide, game) = core.with_arrows(|g| g.tap(arrow))?;
    Ok(json!({ "slide": slide, "game": game.view() }))
}
