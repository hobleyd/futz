//! Arrows methods.
//!
//! - `arrows.catalog`: the levels, with stats
//! - `arrows.current`: the cube in progress, or null
//! - `arrows.new {level}`: deals a cube
//! - `arrows.tap {arrow}`: `{slide, game}`: `slide.hit` is the arrow in the
//!   way, or null if it got to the edge
//! - `arrows.restart`: the game, with its misses and time back to none
//! - `arrows.save_time`: the game
//!
//! `arrows.tap` and `arrows.save_time` take an optional `elapsed` (seconds
//! played), which is saved with the cube.
//!
//! A cleared cube is recorded and its save cleared. Its result keeps the
//! misses in both `seconds` (lower is better, like a time) and `hints` (so
//! the cubes cleared `clean` are those without a miss). Its time is recorded
//! too, under `<level>.time`, unless it was begun before cubes were timed.

use super::history::{Level as Past, Source};
use super::{arg, opt, Core};
use crate::arrows::game::Game;
use crate::arrows::Level;
use crate::error::{Error, Result};
use crate::records::Measure;
use serde_json::{json, Value};

pub(super) const GAME: &str = "arrows";

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("arrows.")?;
    Some(match method {
        "catalog" => catalog(core),
        "current" => core.load_arrows().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "tap" => tap(core, args),
        "restart" => core.with_arrows(&json!({}), |g| {
            g.restart();
            Ok(())
        }).map(|(_, g)| json!(g.view())),
        "save_time" => core.with_arrows(args, |_| Ok(())).map(|(_, g)| json!(g.view())),
        _ => Err(Error::new(format!("unknown method arrows.{method}"))),
    })
}

fn time_category(level: Level) -> String {
    format!("{}.time", level.id())
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    Level::ALL
        .iter()
        .map(|&level| Past {
            id: level.id().into(),
            name: level.name().into(),
            graphs: vec![Source::new(Measure::Misses, level.id()), Source::new(Measure::Time, time_category(level))],
        })
        .collect()
}

impl Core {
    fn load_arrows(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Runs `f` on the cube in progress, played for `elapsed`, and returns it,
    /// saved; or, once it's cleared, recorded.
    fn with_arrows<T>(&self, args: &Value, f: impl FnOnce(&mut Game) -> Result<T>) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_arrows()?.ok_or_else(|| Error::new("There's no cube in progress."))?;
        if let (Some(time), Some(elapsed)) = (game.elapsed.as_mut(), opt::<f64>(args, "elapsed")) {
            *time = elapsed.max(0.0);
        }
        let out = f(&mut game)?;
        let db = self.db();
        if game.solved() {
            self.finish(&db, GAME, &game.puzzle(), game.level.id(), Measure::Misses, game.misses as f64, game.misses)?;
            // A caller that never gave the time has none to record.
            if let Some(time) = game.elapsed.filter(|t| *t > 0.0) {
                self.finish(&db, GAME, &game.puzzle(), &time_category(game.level), Measure::Time, time, game.misses)?;
            }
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
        let timed = db.stats(GAME, &time_category(level))?;
        levels.push(json!({
            "level": level.info(),
            "cleared": stats.solved,
            "clean": stats.clean,
            "fewest_misses": stats.best_seconds.map(|m| m as u32),
            "best_seconds": timed.best_seconds,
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
    let (slide, game) = core.with_arrows(args, |g| g.tap(arrow))?;
    Ok(json!({ "slide": slide, "game": game.view() }))
}
