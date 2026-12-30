//! Anagram methods.
//!
//! - `anagram.catalog`: the lengths you can pick, with stats
//! - `anagram.current`: the puzzle in progress, or null
//! - `anagram.new {length, cols?, rows?, seed?, versus?}`: deals the letters
//!   of a random word that long. With a `seed`, the same seed (and limits)
//!   deals the same puzzle on any phone, so two can play it at once.
//!   `versus` makes it a match: no letters can be shown, and the words the
//!   other player finds (`opponent_found`) are theirs, not yours
//! - `anagram.enter {letters, cols?, rows?}`: a puzzle from your own letters
//!
//! `cols` and `rows` are the most cells the crossword can be across and down
//! (what fits on the screen); without them it's a phone's worth.
//! - `anagram.guess {word}`: `{result, game}`
//! - `anagram.show_letter {row, col}`: shows the crossword's letter in that
//!   cell, for a point a blank square of the words through it
//! - `anagram.next {cols?, rows?}`: once every word in the crossword's been
//!   found, deals another puzzle of as many letters, carrying the score over
//! - `anagram.give_up`: shows every word and ends the game, for a point for
//!   each square left blank in the crossword
//! - `anagram.opponent_found {word, wins_ties}`: in a match, the other player
//!   found `word`: it's shown, scores for them and can't be found here. If
//!   it's already been found here, the phone that `wins_ties` (the host)
//!   keeps it; the other gives it up. That way both phones agree, whichever
//!   message arrives first.
//! - `anagram.abandon`
//! - `anagram.define {word}`: what a word means
//!
//! `catalog`, `new`, `enter`, `next` and `define` take `dictionary`, the path of
//! dict.db (the app ships it). It's read once and kept.
//!
//! A game is a run of puzzles. A finished puzzle is recorded (as completed,
//! or not); a completed one stays saved until `next` replaces it. Giving up
//! records the game's score and clears its save; the call still returns it.

use super::history::{Level as Past, Source as Kept};
use super::{arg, opt, Core};
use crate::anagram::crossword::Limits;
use crate::anagram::dictionary::Dictionary;
use crate::anagram::game::{Game, Source};
use crate::anagram::{MAX_LETTERS, MIN_WORD};
use crate::error::{Error, Result};
use crate::records::Measure;
use serde_json::{json, Value};
use std::path::PathBuf;
use std::sync::Arc;

pub(super) const GAME: &str = "anagram";
/// Where puzzles of your own letters are recorded.
const OWN: &str = "own";
/// The lengths offered on the front page.
const LENGTHS: std::ops::RangeInclusive<usize> = 4..=10;
/// How many random words to try for one not dealt before.
const DEAL_TRIES: usize = 200;

pub fn handle(core: &Core, method: &str, args: &Value) -> Option<Result<Value>> {
    let method = method.strip_prefix("anagram.")?;
    Some(match method {
        "catalog" => catalog(core, args),
        "current" => core.load_anagram().map(|g| g.map_or(Value::Null, |g| json!(g.view()))),
        "new" => new_game(core, args),
        "enter" => enter(core, args),
        "guess" => guess(core, args),
        "show_letter" => show_letter(core, args),
        "opponent_found" => opponent_found(core, args),
        "next" => next_puzzle(core, args),
        "give_up" => core.with_anagram(Game::give_up).map(|(_, g)| json!(g.view())),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        "define" => define(core, args),
        _ => Err(Error::new(format!("unknown method anagram.{method}"))),
    })
}

/// Where a puzzle's recorded, for how many are played and completed.
fn category(game: &Game) -> String {
    match game.source {
        Source::Dealt => format!("len{}", game.letters.len()),
        Source::Entered => OWN.into(),
    }
}

/// Where a game's score is recorded, by the category of its last puzzle.
fn game_category(category: &str) -> String {
    format!("{category}-game")
}

/// Where its past results are.
pub(super) fn history() -> Vec<Past> {
    LENGTHS
        .map(|n| (format!("len{n}"), format!("{n} letters")))
        .chain([(OWN.into(), "Your own letters".into())])
        .map(|(id, name)| Past {
            graphs: vec![Kept { older: Some(id.clone()), ..Kept::new(Measure::Score, game_category(&id)) }],
            id,
            name,
        })
        .collect()
}

impl Core {
    fn load_anagram(&self) -> Result<Option<Game>> {
        let Some(text) = self.db().load(GAME)? else { return Ok(None) };
        let Ok(mut game) = serde_json::from_str::<Game>(&text) else { return Ok(None) };
        if game.grid.placements.is_empty() && !game.words.is_empty() {
            // Saved before puzzles had a crossword.
            let mut rng = self.rng().clone();
            game.lay_out(Limits::default(), &mut rng);
            *self.rng() = rng;
        }
        Ok(Some(game))
    }

    /// Saves a puzzle, recording it if it's just finished. A puzzle given
    /// up ends the game: its score's recorded and its save cleared.
    fn store_anagram(&self, game: &Game, was_finished: bool) -> Result<()> {
        let db = self.db();
        if game.finished() && !was_finished {
            // The puzzle, for how many are played and completed. The score's
            // the game's, recorded when it ends.
            db.record_result(GAME, &game.letters, Some(&category(game)), 0.0, u32::from(!game.completed()))?;
        }
        if game.revealed {
            let puzzles = category(game);
            let games = game_category(&puzzles);
            // As the front page's best score. Games of your own letters
            // don't have one: some letters make far more words than others.
            if game.source == Source::Dealt {
                let best = db.best(GAME, &[&games, &puzzles], Measure::Score)?;
                self.note(Measure::Score, game.score() as f64, best);
            }
            db.record_result(GAME, &game.letters, Some(&games), game.score() as f64, 0)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    /// Runs `f` on the puzzle in progress, saves it and returns it.
    fn with_anagram<T>(&self, f: impl FnOnce(&mut Game) -> T) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_anagram()?.ok_or_else(|| Error::new("There's no anagram puzzle in progress."))?;
        let was_finished = game.finished();
        let out = f(&mut game);
        self.store_anagram(&game, was_finished)?;
        Ok((out, game))
    }

    /// The dictionary at the call's `dictionary` path, read the first time
    /// it's asked for.
    fn dictionary(&self, args: &Value) -> Result<Arc<Dictionary>> {
        let path = PathBuf::from(arg::<String>(args, "dictionary")?);
        let mut open = super::DICTIONARY.lock().unwrap_or_else(|e| e.into_inner());
        match open.as_ref() {
            Some((p, d)) if *p == path => Ok(d.clone()),
            _ => {
                let d = Arc::new(Dictionary::open(&path)?);
                *open = Some((path, d.clone()));
                Ok(d)
            }
        }
    }

    fn start_anagram(&self, game: Game) -> Result<Value> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        self.begin_anagram(game)
    }

    /// Saves a new puzzle. Call with `play` held.
    fn begin_anagram(&self, game: Game) -> Result<Value> {
        if let Some(word) = &game.source_word {
            self.db().mark_dealt(GAME, word)?;
        }
        self.store_anagram(&game, false)?;
        Ok(json!(game.view()))
    }
}

fn catalog(core: &Core, args: &Value) -> Result<Value> {
    let dictionary = core.dictionary(args)?;
    let db = core.db();
    let mut lengths = Vec::new();
    for length in LENGTHS {
        let category = format!("len{length}");
        let stats = db.stats(GAME, &category)?;
        // Games' scores, and from before a game went on past one puzzle,
        // the puzzles' (which are recorded as nothing now).
        let (_, best_game) = db.high_score(GAME, &game_category(&category))?;
        let (_, best_puzzle) = db.high_score(GAME, &category)?;
        let best = [best_game, best_puzzle].into_iter().flatten().map(|b| b as i64).max().filter(|&b| b > 0);
        lengths.push(json!({ "length": length, "played": stats.solved, "completed": stats.clean, "best_score": best }));
    }
    let in_progress = db.load(GAME)?.is_some();
    Ok(json!({
        "lengths": lengths,
        "in_progress": in_progress,
        "dictionary_size": dictionary.len(),
        "min_word": MIN_WORD,
        "max_letters": MAX_LETTERS,
    }))
}

/// The crossword's limits from a call's `cols` and `rows`.
fn limits(args: &Value) -> Limits {
    let default = Limits::default();
    Limits {
        cols: opt::<usize>(args, "cols").unwrap_or(default.cols).clamp(MIN_WORD, 30),
        rows: opt::<usize>(args, "rows").unwrap_or(default.rows).clamp(MIN_WORD, 30),
    }
}

fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let length: usize = arg(args, "length")?;
    let game = deal(core, args, length)?;
    core.start_anagram(game)
}

/// The next puzzle of the game, once every word in the crossword's found:
/// as many letters, dealt, with the score carried over.
fn next_puzzle(core: &Core, args: &Value) -> Result<Value> {
    let _turn = core.play.lock().unwrap_or_else(|e| e.into_inner());
    let done = core.load_anagram()?.ok_or_else(|| Error::new("There's no anagram puzzle in progress."))?;
    if !done.completed() {
        return Err(Error::new("Find every word in the crossword first."));
    }
    let mut game = deal(core, args, done.letters.len())?;
    game.follows(&done);
    core.begin_anagram(game)
}

/// The letters of a random word `length` long, one not dealt before if it
/// can find one, that makes at least `length` words, laid out.
fn deal(core: &Core, args: &Value, length: usize) -> Result<Game> {
    if !(MIN_WORD..=MAX_LETTERS).contains(&length) {
        return Err(Error::new(format!("Pick a length from {MIN_WORD} to {MAX_LETTERS}.")));
    }
    let dictionary = core.dictionary(args)?;
    let candidates: Vec<&str> = dictionary.of_length(length).collect();
    if candidates.is_empty() {
        return Err(Error::new(format!("No {length}-letter words.")));
    }
    let seeded = super::seed(args);
    let fresh_only = seeded.is_none();
    let mut rng = seeded.clone().unwrap_or_else(|| core.rng().clone());
    let mut pick = None;
    for _ in 0..DEAL_TRIES {
        let word = candidates[rng.below(candidates.len())];
        // A match's puzzle comes from its seed alone: what this phone has
        // dealt before doesn't come into it.
        if fresh_only && core.db().was_dealt(GAME, word)? {
            continue;
        }
        let game = Game::dealt(String::new(), word, &dictionary, &mut rng);
        if game.words.len() >= length {
            pick = Some(game);
            break;
        }
        pick.get_or_insert(game);
    }
    let mut game =
        pick.unwrap_or_else(|| Game::dealt(String::new(), candidates[rng.below(candidates.len())], &dictionary, &mut rng));
    game.id = rng.id();
    game.lay_out(limits(args), &mut rng);
    game.versus = opt::<bool>(args, "versus").unwrap_or(false);
    if seeded.is_none() {
        *core.rng() = rng;
    }
    Ok(game)
}

fn enter(core: &Core, args: &Value) -> Result<Value> {
    let letters: String = arg(args, "letters")?;
    let dictionary = core.dictionary(args)?;
    let mut rng = core.rng().clone();
    let id = rng.id();
    let game = Game::entered(id, &letters, &dictionary, limits(args), &mut rng)?;
    *core.rng() = rng;
    core.start_anagram(game)
}

fn guess(core: &Core, args: &Value) -> Result<Value> {
    let word: String = arg(args, "word")?;
    let (result, game) = core.with_anagram(|g| g.guess(&word))?;
    Ok(json!({ "result": result, "game": game.view() }))
}

fn show_letter(core: &Core, args: &Value) -> Result<Value> {
    let row: usize = arg(args, "row")?;
    let col: usize = arg(args, "col")?;
    let (shown, game) = core.with_anagram(|g| g.show_letter(row, col))?;
    shown?;
    Ok(json!(game.view()))
}

fn opponent_found(core: &Core, args: &Value) -> Result<Value> {
    let word: String = arg(args, "word")?;
    let wins_ties: bool = opt(args, "wins_ties").unwrap_or(false);
    let (_, game) = core.with_anagram(|g| g.opponent_found(&word, wins_ties))?;
    Ok(json!(game.view()))
}

fn define(core: &Core, args: &Value) -> Result<Value> {
    let word: String = arg(args, "word")?;
    Ok(json!(core.dictionary(args)?.define(&word)?))
}
