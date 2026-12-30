//! Sudoku methods.
//!
//! - `sudoku.catalog`: every rule by tier, with puzzles available and stats
//! - `sudoku.example {technique}`: a worked example of a rule
//! - `sudoku.current`: the game in progress, or null
//! - `sudoku.new {technique, seed?}`: deals a puzzle whose hardest rule is
//!   that one. With a `seed`, the same seed deals the same bank puzzle on any
//!   phone, for a match.
//! - `sudoku.grade {puzzle}`: which rules a typed-in puzzle needs
//! - `sudoku.enter {puzzle}`: starts playing a typed-in puzzle
//! - `sudoku.place {cell, digit}`, `sudoku.note {cell, digit}`,
//!   `sudoku.erase {cell}`, `sudoku.undo`, `sudoku.redo`,
//!   `sudoku.restart`, `sudoku.auto_notes`
//! - `sudoku.hint`: `{hint, game}`
//! - `sudoku.save_time`, `sudoku.abandon`
//!
//! Every call on the game takes an optional `elapsed` (seconds played), which
//! is saved with it. Calls on the game return its new view.

use super::history::{Level as Past, Source as Kept};
use super::{arg, opt, Core};
use crate::error::{Error, Result};
use crate::records::Measure;
use crate::sudoku::bank;
use crate::sudoku::game::{Game, Source, UseView};
use crate::sudoku::generate::generate_matching;
use crate::sudoku::grade::{check, grade};
use crate::sudoku::solver;
use crate::sudoku::technique::{Technique, Tier};
use crate::sudoku::{self as su};
use serde_json::{json, Value};
use std::time::Duration;

pub(super) const GAME: &str = "sudoku";
/// Where puzzles these rules can't finish are recorded.
const BEYOND: &str = "beyond";
/// How long `sudoku.new` tries to make a fresh puzzle once the bank's run out.
const GENERATE_BUDGET: Duration = Duration::from_secs(3);

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("sudoku.")?;
    Some(match method {
        "catalog" => catalog(core),
        "example" => example(args),
        "current" => core.load_game().map(|g| g.map_or(Value::Null, |g| view(&g))),
        "new" => new_game(core, args),
        "grade" => grade_puzzle(args),
        "enter" => enter(core, args),
        "hint" => core.with_game(args, |g| Ok(json!(g.hint()))).map(|(hint, game)| json!({ "hint": hint, "game": game })),
        "place" => play(core, args, |g, a| g.place(arg(a, "cell")?, arg(a, "digit")?)),
        "note" => play(core, args, |g, a| g.toggle_note(arg(a, "cell")?, arg(a, "digit")?)),
        "erase" => play(core, args, |g, a| g.erase(arg(a, "cell")?)),
        "undo" => play(core, args, |g, _| Ok(g.undo()).map(drop)),
        "redo" => play(core, args, |g, _| Ok(g.redo()).map(drop)),
        "restart" => play(core, args, |g, _| g.restart()),
        "auto_notes" => play(core, args, |g, _| g.auto_notes()),
        "save_time" => play(core, args, |_, _| Ok(())),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        _ => Err(Error::new(format!("unknown method sudoku.{method}"))),
    })
}

fn view(game: &Game) -> Value {
    json!(game.view())
}

fn category(game: &Game) -> &'static str {
    game.technique.map_or(BEYOND, Technique::id)
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    Technique::ALL
        .iter()
        .map(|t| (t.id(), t.name()))
        .chain([(BEYOND, "Beyond the rules")])
        .map(|(id, name)| Past { id: id.into(), name: name.into(), graphs: vec![Kept::new(Measure::Time, id)] })
        .collect()
}

impl Core {
    fn load_game(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a game in play, or, once solved, records the result and clears it.
    fn store_game(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.solved {
            self.finish(&db, GAME, &game.puzzle, category(game), Measure::Time, game.elapsed, game.hints)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    /// Runs `f` on the game in progress and saves it. Returns `f`'s result
    /// and the game's view.
    fn with_game(&self, args: &Value, f: impl FnOnce(&mut Game) -> Result<Value>) -> Result<(Value, Value)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_game()?.ok_or_else(|| Error::new("There's no sudoku in progress."))?;
        if let Some(elapsed) = opt::<f64>(args, "elapsed") {
            if !game.solved {
                game.elapsed = elapsed.max(0.0);
            }
        }
        let out = f(&mut game)?;
        self.store_game(&game)?;
        Ok((out, view(&game)))
    }

    fn start(&self, game: Game) -> Result<Value> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        self.db().mark_dealt(GAME, &game.puzzle)?;
        self.store_game(&game)?;
        Ok(view(&game))
    }
}

fn play(core: &Core, args: &Value, f: impl FnOnce(&mut Game, &Value) -> Result<()>) -> Result<Value> {
    core.with_game(args, |g| f(g, args).map(|_| Value::Null)).map(|(_, game)| game)
}

fn catalog(core: &Core) -> Result<Value> {
    let db = core.db();
    let mut tiers = Vec::new();
    for tier in Tier::ALL {
        let mut rules = Vec::new();
        for t in Technique::ALL.into_iter().filter(|t| t.tier() == tier) {
            let stats = db.stats(GAME, t.id())?;
            let available = bank::for_technique(t).count();
            rules.push(json!({
                "technique": t.info(),
                "available": available,
                "solved": stats.solved,
                "clean": stats.clean,
                "best_seconds": stats.best_seconds,
            }));
        }
        tiers.push(json!({ "tier": tier, "name": tier.name(), "blurb": tier.blurb(), "rules": rules }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({ "tiers": tiers, "in_progress": in_progress }))
}

fn example(args: &Value) -> Result<Value> {
    let id: String = arg(args, "technique")?;
    let technique = Technique::from_id(&id).ok_or_else(|| Error::new(format!("no rule called {id}")))?;
    Ok(json!(crate::sudoku::example::example(technique)))
}

/// A bank puzzle needing `technique` not dealt before; once all have been,
/// a freshly made one; failing that, any of the bank's again.
fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let id: String = arg(args, "technique")?;
    let technique = Technique::from_id(&id).ok_or_else(|| Error::new(format!("no rule called {id}")))?;
    let entries: Vec<&bank::Entry> = bank::for_technique(technique).collect();
    if let Some(mut rng) = super::seed(args) {
        let entry = (!entries.is_empty()).then(|| entries[rng.below(entries.len())].clone());
        let entry = entry.ok_or_else(|| Error::new(format!("No puzzles needing {} yet.", technique.name())))?;
        return core.start(bank_game(rng.id(), &entry)?);
    }
    let fresh: Vec<&bank::Entry> = {
        let db = core.db();
        entries.iter().copied().filter(|e| !db.was_dealt(GAME, &e.puzzle).unwrap_or(false)).collect()
    };
    let game_id = core.rng().id();

    let pick = |list: &[&bank::Entry]| -> Option<bank::Entry> {
        (!list.is_empty()).then(|| list[core.rng().below(list.len())].clone())
    };
    if let Some(entry) = pick(&fresh) {
        return core.start(bank_game(game_id, &entry)?);
    }
    let mut rng = core.rng().clone();
    let made = generate_matching(&mut rng, GENERATE_BUDGET, |g| g.hardest == Some(technique));
    *core.rng() = rng;
    if let Some(g) = made {
        return core.start(Game::new(game_id, &g.puzzle, &g.solution, g.grade.hardest, g.grade.uses, Source::Generated));
    }
    match pick(&entries) {
        Some(entry) => core.start(bank_game(game_id, &entry)?),
        None => Err(Error::new(format!("No puzzles needing {} yet.", technique.name()))),
    }
}

fn bank_game(id: String, entry: &bank::Entry) -> Result<Game> {
    let puzzle = su::parse(&entry.puzzle)?;
    let solution = solver::unique_solution(&puzzle).ok_or_else(|| Error::new("a bank puzzle has no single solution"))?;
    let g = grade(&puzzle);
    Ok(Game::new(id, &puzzle, &solution, g.hardest, g.uses, Source::Bank))
}

fn grade_puzzle(args: &Value) -> Result<Value> {
    let text: String = arg(args, "puzzle")?;
    let puzzle = su::parse(&text)?;
    check(&puzzle)?;
    let g = grade(&puzzle);
    let uses: Vec<UseView> = g.uses.iter().map(|&(t, count)| UseView { technique: t.info(), count }).collect();
    Ok(json!({
        "technique": g.hardest.map(Technique::info),
        "solved_by_rules": g.solved,
        "uses": uses,
        "clues": g.clues,
    }))
}

fn enter(core: &Core, args: &Value) -> Result<Value> {
    let text: String = arg(args, "puzzle")?;
    let puzzle = su::parse(&text)?;
    let solution = check(&puzzle)?;
    let g = grade(&puzzle);
    let id = core.rng().id();
    core.start(Game::new(id, &puzzle, &solution, g.hardest, g.uses, Source::Entered))
}
