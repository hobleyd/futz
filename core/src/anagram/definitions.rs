//! Reading dict.db: its word list, and what a word means.
//!
//! A definition is either a meaning or a pointer to another word: its
//! `type_id` says how it relates ("plural of", "past tense of", …) and its
//! text is that word. Pointers are followed, a few deep, to the meanings, and
//! so are the cross-references in a meaning ("See Voodoo.", "See under Index").

use crate::error::{Error, Result};
use rusqlite::{params_from_iter, Connection, OpenFlags, OptionalExtension};
use serde::Serialize;
use std::collections::HashMap;
use std::path::Path;

/// How far to follow "plural of" → "superlative of" → … before stopping.
const MAX_DEPTH: usize = 3;

pub struct Definitions {
    conn: Connection,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize)]
pub struct Sense {
    pub text: String,
    pub examples: Vec<String>,
}

#[derive(Debug, Clone, PartialEq, Serialize)]
pub struct Link {
    /// "Plural of", "Past tense of", …
    pub relation: String,
    /// Anything the dictionary adds, e.g. "obsolete" or "Scottish".
    pub note: Option<String>,
    pub definition: Definition,
}

#[derive(Debug, Clone, Default, PartialEq, Serialize)]
pub struct Definition {
    pub word: String,
    pub senses: Vec<Sense>,
    /// Other words this one is a form of, with their definitions.
    pub links: Vec<Link>,
}

/// What a `type_id` says the word is of the word in the text.
fn relation(type_id: i64) -> Option<&'static str> {
    Some(match type_id {
        1 => "Plural of",
        2 => "Past tense of",
        3 => "Present participle of",
        4 => "Another word for",
        5 => "Informal for",
        6 => "Superlative of",
        7 => "Comparative of",
        8 => "Adjective from",
        9 => "Opposite of",
        10 => "Adverb from",
        11 | 12 => "Noun from",
        _ => return None,
    })
}

/// "ache (obsolete)" → ("ache", Some("obsolete")).
fn split_note(text: &str) -> (String, Option<String>) {
    let text = text.trim();
    match text.split_once('(') {
        Some((head, rest)) if !head.trim().is_empty() => {
            let note = rest.trim_end().trim_end_matches(')').trim();
            (head.trim().to_lowercase(), (!note.is_empty()).then(|| note.to_string()))
        }
        _ => (text.to_lowercase(), None),
    }
}

/// The words a meaning refers you to: "See Voodoo." → voodoo. In "See
/// Burying beetle, under Bury" it's the word after "under"; otherwise the
/// first, past "the" and ordinals ("See 1st Warble"). Only "See" with a
/// capital counts ("someone who goes to see movies" isn't one).
pub fn see_also(text: &str) -> Vec<String> {
    let mut out: Vec<String> = Vec::new();
    for (i, _) in text.match_indices("See ") {
        if text[..i].chars().next_back().is_some_and(char::is_alphanumeric) {
            continue;
        }
        let rest = &text[i + 4..];
        let clause = rest.split(['.', ';', '[']).next().unwrap_or("");
        let words: Vec<&str> = clause.split(|c: char| !c.is_alphanumeric() && c != '\'' && c != '-').filter(|w| !w.is_empty()).collect();
        let target = match words.iter().rposition(|w| *w == "under") {
            Some(u) => words.get(u + 1),
            None => words.iter().find(|w| {
                let lower = w.to_lowercase();
                lower != "the" && lower != "note" && !w.starts_with(|c: char| c.is_ascii_digit())
            }),
        };
        // "Ha-ha" is "haha" in a word list.
        let word = target.map(|w| w.replace('-', "").to_lowercase());
        if let Some(word) = word.filter(|w| !w.is_empty() && w.chars().all(|c| c.is_ascii_lowercase())) {
            if !out.contains(&word) {
                out.push(word);
            }
        }
    }
    out
}

/// A meaning with its links marked, as Lexora writes them: "Variant
/// spelling of [[subpoena]]", "See [[haha|Ha-ha]]". The words they go to,
/// and the text with the marks taken out to show.
pub fn marked_links(text: &str) -> (Vec<String>, String) {
    let mut targets: Vec<String> = Vec::new();
    let mut plain = String::with_capacity(text.len());
    let mut rest = text;
    while let Some(start) = rest.find("[[") {
        let Some(len) = rest[start + 2..].find("]]") else { break };
        let inner = &rest[start + 2..start + 2 + len];
        let (target, shown) = inner.split_once('|').unwrap_or((inner, inner));
        plain.push_str(&rest[..start]);
        plain.push_str(shown);
        // "Ha-ha" is "haha" in a word list.
        let word = target.trim().replace('-', "").to_lowercase();
        if !word.is_empty() && word.chars().all(|c| c.is_ascii_lowercase()) && !targets.contains(&word) {
            targets.push(word);
        }
        rest = &rest[start + 2 + len + 2..];
    }
    plain.push_str(rest);
    (targets, plain)
}

impl Definitions {
    /// Opens `dict.db` read-only. It's never written, so SQLite needn't lock it.
    pub fn open(path: &Path) -> Result<Definitions> {
        if !path.exists() {
            return Err(Error::new("This build of Futz has no dictionary."));
        }
        let uri = format!("file:{}?immutable=1", path.display());
        let flags = OpenFlags::SQLITE_OPEN_READ_ONLY | OpenFlags::SQLITE_OPEN_URI | OpenFlags::SQLITE_OPEN_NO_MUTEX;
        Ok(Definitions { conn: Connection::open_with_flags(uri, flags)? })
    }

    /// Every word in the `words` table.
    pub fn words(&self) -> Result<Vec<String>> {
        let mut stmt = self.conn.prepare("SELECT word FROM words")?;
        let words = stmt.query_map([], |r| r.get::<_, Option<String>>(0))?.collect::<std::result::Result<Vec<_>, _>>()?;
        Ok(words.into_iter().flatten().collect())
    }

    pub fn define(&self, word: &str) -> Result<Definition> {
        self.define_at(&word.trim().to_lowercase(), 0)
    }

    fn word_id(&self, word: &str) -> Result<Option<i64>> {
        Ok(self.conn.query_row("SELECT _id FROM words WHERE word = ?1", [word], |r| r.get(0)).optional()?)
    }

    fn define_at(&self, word: &str, depth: usize) -> Result<Definition> {
        let mut out = Definition { word: word.to_string(), ..Default::default() };
        let Some(id) = self.word_id(word)? else { return Ok(out) };

        let mut stmt = self.conn.prepare("SELECT _id, coalesce(type_id, 0), definition FROM definitions WHERE word_id = ?1 ORDER BY _id")?;
        let rows: Vec<(i64, i64, String)> = stmt
            .query_map([id], |r| Ok((r.get(0)?, r.get(1)?, r.get::<_, Option<String>>(2)?.unwrap_or_default())))?
            .collect::<std::result::Result<_, _>>()?;
        let examples = self.examples(rows.iter().map(|r| r.0))?;
        let mut see: Vec<String> = Vec::new();

        for (def_id, type_id, text) in rows {
            let text = text.trim();
            if text.is_empty() {
                continue;
            }
            if let Some(relation) = relation(type_id) {
                let (base, note) = split_note(text);
                if base != word && self.word_id(&base)?.is_some() {
                    if out.links.iter().any(|l| l.definition.word == base) {
                        continue;
                    }
                    let definition = if depth + 1 < MAX_DEPTH {
                        self.define_at(&base, depth + 1)?
                    } else {
                        Definition { word: base.clone(), ..Default::default() }
                    };
                    out.links.push(Link { relation: relation.to_string(), note, definition });
                    continue;
                }
                // Not a word in the list (e.g. "prayer, blessing"): say it as it is.
                out.senses.push(Sense { text: format!("{} {text}", relation.to_lowercase()), examples: Vec::new() });
                continue;
            }
            // A dictionary that marks its links says where they go; one that
            // doesn't says "See …".
            let text = if text.contains("[[") {
                let (targets, plain) = marked_links(text);
                see.extend(targets);
                plain
            } else {
                see.extend(see_also(text));
                text.to_string()
            };
            out.senses.push(Sense { text, examples: examples.get(&def_id).cloned().unwrap_or_default() });
        }

        // The words the meanings refer to: their definitions, after them.
        for target in see {
            if target == word || out.links.iter().any(|l| l.definition.word == target) || depth + 1 >= MAX_DEPTH {
                continue;
            }
            let definition = self.define_at(&target, depth + 1)?;
            if !definition.senses.is_empty() || !definition.links.is_empty() {
                out.links.push(Link { relation: "See".to_string(), note: None, definition });
            }
        }
        Ok(out)
    }

    /// Every definition's examples, in one pass over the examples table.
    fn examples(&self, ids: impl Iterator<Item = i64>) -> Result<HashMap<i64, Vec<String>>> {
        let ids: Vec<i64> = ids.collect();
        let mut out: HashMap<i64, Vec<String>> = HashMap::new();
        if ids.is_empty() {
            return Ok(out);
        }
        let marks = vec!["?"; ids.len()].join(",");
        let mut stmt =
            self.conn.prepare(&format!("SELECT definition_id, example FROM examples WHERE definition_id IN ({marks}) ORDER BY _id"))?;
        let rows = stmt.query_map(params_from_iter(ids.iter()), |r| Ok((r.get::<_, i64>(0)?, r.get::<_, Option<String>>(1)?)))?;
        for row in rows {
            let (id, example) = row?;
            if let Some(e) = example.map(|e| e.trim().trim_matches('"').trim().to_string()).filter(|e| !e.is_empty()) {
                out.entry(id).or_default().push(e);
            }
        }
        Ok(out)
    }
}
