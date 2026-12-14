//! The puzzle bank: puzzles made ahead of time by `examples/build_bank.rs`,
//! each graded, so every rule has puzzles that need it. (Puzzles needing the
//! rarer rules can take minutes to find; the bank makes them instant.)
//!
//! `bank/sudoku.txt` holds one puzzle per line: 81 characters (`.` for
//! empty), a space, and the id of the hardest rule it needs.

use super::technique::Technique;
use std::sync::OnceLock;

static TEXT: &str = include_str!("../../bank/sudoku.txt");

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Entry {
    pub puzzle: String,
    pub technique: Technique,
}

pub fn entries() -> &'static [Entry] {
    static ENTRIES: OnceLock<Vec<Entry>> = OnceLock::new();
    ENTRIES.get_or_init(|| parse_entries(TEXT))
}

/// Reads bank text (see the module's comment).
pub fn parse_entries(text: &str) -> Vec<Entry> {
    text.lines()
        .filter(|l| !l.trim().is_empty() && !l.starts_with('#'))
        .filter_map(|l| {
            let (puzzle, id) = l.split_once(' ')?;
            Some(Entry { puzzle: puzzle.to_string(), technique: Technique::from_id(id.trim())? })
        })
        .collect()
}

/// The bank's puzzles needing `technique`.
pub fn for_technique(technique: Technique) -> impl Iterator<Item = &'static Entry> {
    entries().iter().filter(move |e| e.technique == technique)
}
