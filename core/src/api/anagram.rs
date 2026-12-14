//! Anagram methods.
//!
//! - `anagram.catalog`: the lengths you can pick, with stats
//! - `anagram.current`: the puzzle in progress, or null
//! - `anagram.new {length}`: deals the letters of a random word that long
//! - `anagram.enter {letters}`: a puzzle from your own letters
//! - `anagram.guess {word}`: `{result, game}`
//! - `anagram.reveal`: shows every word, ending the puzzle
//! - `anagram.abandon`
//! - `anagram.define {word}`: what a word means
//!
//! `catalog`, `new`, `enter` and `define` take `dictionary`, the path of
//! dict.db (the app ships it). It's read once and kept.
//!
//! A finished puzzle (every word found, or revealed) is recorded and its save
//! cleared; the calls that finish one still return it.

use super::{arg, Core};
use crate::anagram::dictionary::Dictionary;
use crate::anagram::game::{Game, Source};
use crate::anagram::{MAX_LETTERS, MIN_WORD};
use crate::error::{Error, Result};
use serde_json::{json, Value};
use std::path::PathBuf;
use std::sync::Arc;

const GAME: &str = "anagram";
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
        "reveal" => core.with_anagram(Game::reveal).map(|(_, g)| json!(g.view())),
        "abandon" => core.db().clear(GAME).map(|_| Value::Null),
        "define" => define(core, args),
        _ => Err(Error::new(format!("unknown method anagram.{method}"))),
    })
}

fn category(game: &Game) -> String {
    match game.source {
        Source::Dealt => format!("len{}", game.letters.len()),
        Source::Entered => "own".into(),
    }
}

impl Core {
    fn load_anagram(&self) -> Result<Option<Game>> {
        match self.db().load(GAME)? {
            Some(text) => Ok(serde_json::from_str(&text).ok()),
            None => Ok(None),
        }
    }

    /// Saves a puzzle in play, or, once it's over, records it and clears it.
    fn store_anagram(&self, game: &Game) -> Result<()> {
        let db = self.db();
        if game.finished() {
            let hints = u32::from(!game.completed());
            db.record_result(GAME, &game.letters, Some(&category(game)), 0.0, hints)?;
            db.clear(GAME)
        } else {
            db.save(GAME, &serde_json::to_string(game)?)
        }
    }

    /// Runs `f` on the puzzle in progress, saves it and returns it.
    fn with_anagram<T>(&self, f: impl FnOnce(&mut Game) -> T) -> Result<(T, Game)> {
        let _turn = self.play.lock().unwrap_or_else(|e| e.into_inner());
        let mut game = self.load_anagram()?.ok_or_else(|| Error::new("There's no anagram puzzle in progress."))?;
        let out = f(&mut game);
        self.store_anagram(&game)?;
        Ok((out, game))
    }

    /// The dictionary at the call's `dictionary` path, read the first time
    /// it's asked for.
    fn dictionary(&self, args: &Value) -> Result<Arc<Dictionary>> {
        let path = PathBuf::from(arg::<String>(args, "dictionary")?);
        let mut open = self.dictionary.lock().unwrap_or_else(|e| e.into_inner());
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
        if let Some(word) = &game.source_word {
            self.db().mark_dealt(GAME, word)?;
        }
        self.store_anagram(&game)?;
        Ok(json!(game.view()))
    }
}

fn catalog(core: &Core, args: &Value) -> Result<Value> {
    let dictionary = core.dictionary(args)?;
    let db = core.db();
    let mut lengths = Vec::new();
    for length in LENGTHS {
        let stats = db.stats(GAME, &format!("len{length}"))?;
        lengths.push(json!({ "length": length, "played": stats.solved, "completed": stats.clean }));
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

/// The letters of a random word `length` long, one not dealt before if it
/// can find one, that makes at least `length` words.
fn new_game(core: &Core, args: &Value) -> Result<Value> {
    let length: usize = arg(args, "length")?;
    if !(MIN_WORD..=MAX_LETTERS).contains(&length) {
        return Err(Error::new(format!("Pick a length from {MIN_WORD} to {MAX_LETTERS}.")));
    }
    let dictionary = core.dictionary(args)?;
    let candidates: Vec<&str> = dictionary.of_length(length).collect();
    if candidates.is_empty() {
        return Err(Error::new(format!("No {length}-letter words.")));
    }
    let mut rng = core.rng().clone();
    let mut pick = None;
    for _ in 0..DEAL_TRIES {
        let word = candidates[rng.below(candidates.len())];
        if core.db().was_dealt(GAME, word)? {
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
    *core.rng() = rng;
    core.start_anagram(game)
}

fn enter(core: &Core, args: &Value) -> Result<Value> {
    let letters: String = arg(args, "letters")?;
    let dictionary = core.dictionary(args)?;
    let mut rng = core.rng().clone();
    let id = rng.id();
    let game = Game::entered(id, &letters, &dictionary, &mut rng)?;
    *core.rng() = rng;
    core.start_anagram(game)
}

fn guess(core: &Core, args: &Value) -> Result<Value> {
    let word: String = arg(args, "word")?;
    let (result, game) = core.with_anagram(|g| g.guess(&word))?;
    Ok(json!({ "result": result, "game": game.view() }))
}

fn define(core: &Core, args: &Value) -> Result<Value> {
    let word: String = arg(args, "word")?;
    Ok(json!(core.dictionary(args)?.define(&word)?))
}
