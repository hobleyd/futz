//! The phone's saved state, in SQLite: the game in progress for each kind of
//! game, finished results (for stats), and which puzzles have been dealt so a
//! new game doesn't repeat one.

use crate::error::Result;
use crate::records::{Best, Measure};
use rusqlite::{params, Connection, OptionalExtension};
use std::path::Path;

pub struct Db {
    conn: Connection,
}

/// Each migration takes the schema from version `i` to `i + 1`.
const MIGRATIONS: &[&str] = &["
    CREATE TABLE saves (game TEXT PRIMARY KEY, state TEXT NOT NULL);
    CREATE TABLE results (
        id INTEGER PRIMARY KEY,
        game TEXT NOT NULL,
        puzzle TEXT NOT NULL,
        category TEXT,
        seconds REAL NOT NULL,
        hints INTEGER NOT NULL,
        finished_at INTEGER NOT NULL
    );
    CREATE INDEX results_category ON results (game, category);
    CREATE TABLE dealt (game TEXT NOT NULL, puzzle TEXT NOT NULL, PRIMARY KEY (game, puzzle));
"];

#[derive(Debug, Clone, Default, PartialEq)]
pub struct Stats {
    pub solved: u32,
    pub best_seconds: Option<f64>,
    /// Solved without a hint.
    pub clean: u32,
}

/// One result, `at` seconds since 1970.
#[derive(Debug, Clone, PartialEq)]
pub struct Played {
    pub id: i64,
    pub value: f64,
    pub at: i64,
}

fn now() -> i64 {
    std::time::SystemTime::now().duration_since(std::time::UNIX_EPOCH).map(|d| d.as_secs() as i64).unwrap_or(0)
}

impl Db {
    pub fn open(path: &Path) -> Result<Db> {
        Self::init(Connection::open(path)?)
    }

    pub fn in_memory() -> Result<Db> {
        Self::init(Connection::open_in_memory()?)
    }

    fn init(conn: Connection) -> Result<Db> {
        conn.pragma_update(None, "journal_mode", "WAL")?;
        let version: usize = conn.pragma_query_value(None, "user_version", |r| r.get(0))?;
        for (i, sql) in MIGRATIONS.iter().enumerate().skip(version) {
            conn.execute_batch(sql)?;
            conn.pragma_update(None, "user_version", i + 1)?;
        }
        Ok(Db { conn })
    }

    pub fn save(&self, game: &str, state: &str) -> Result<()> {
        self.conn.execute("INSERT OR REPLACE INTO saves (game, state) VALUES (?1, ?2)", params![game, state])?;
        Ok(())
    }

    pub fn load(&self, game: &str) -> Result<Option<String>> {
        Ok(self.conn.query_row("SELECT state FROM saves WHERE game = ?1", [game], |r| r.get(0)).optional()?)
    }

    pub fn clear(&self, game: &str) -> Result<()> {
        self.conn.execute("DELETE FROM saves WHERE game = ?1", [game])?;
        Ok(())
    }

    pub fn record_result(&self, game: &str, puzzle: &str, category: Option<&str>, seconds: f64, hints: u32) -> Result<()> {
        self.conn.execute(
            "INSERT INTO results (game, puzzle, category, seconds, hints, finished_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6)",
            params![game, puzzle, category, seconds, hints, now()],
        )?;
        Ok(())
    }

    pub fn stats(&self, game: &str, category: &str) -> Result<Stats> {
        Ok(self.conn.query_row(
            "SELECT COUNT(*), MIN(seconds), COALESCE(SUM(hints = 0), 0) FROM results WHERE game = ?1 AND category = ?2",
            params![game, category],
            |r| Ok(Stats { solved: r.get(0)?, best_seconds: r.get(1)?, clean: r.get(2)? }),
        )?)
    }

    /// For games scored by points (kept in `seconds`): how many were played
    /// and the highest score.
    pub fn high_score(&self, game: &str, category: &str) -> Result<(u32, Option<f64>)> {
        Ok(self.conn.query_row(
            "SELECT COUNT(*), MAX(seconds) FROM results WHERE game = ?1 AND category = ?2",
            params![game, category],
            |r| Ok((r.get(0)?, r.get(1)?)),
        )?)
    }

    /// The best result under any of `categories`, and since when: of equals,
    /// the first.
    pub fn best(&self, game: &str, categories: &[&str], measure: Measure) -> Result<Option<Best>> {
        let order = if measure.higher_is_better() { "DESC" } else { "ASC" };
        let sql = format!("SELECT seconds, finished_at FROM results WHERE game = ?1 AND category = ?2 ORDER BY seconds {order}, finished_at LIMIT 1");
        let mut best: Option<Best> = None;
        for category in categories {
            let found = self
                .conn
                .query_row(&sql, params![game, category], |r| Ok(Best { value: r.get(0)?, age: now() - r.get::<_, i64>(1)? }))
                .optional()?;
            let Some(found) = found else { continue };
            let better = best.is_none_or(|b| if measure.higher_is_better() { found.value > b.value } else { found.value < b.value });
            if better {
                best = Some(found);
            }
        }
        Ok(best)
    }

    /// Every result under `category`, oldest first, and any but noughts under
    /// `older`.
    pub fn results(&self, game: &str, category: &str, older: Option<&str>) -> Result<Vec<Played>> {
        let mut query = self.conn.prepare(
            "SELECT id, seconds, finished_at FROM results
             WHERE game = ?1 AND (category = ?2 OR (category = ?3 AND seconds > 0)) ORDER BY id",
        )?;
        let rows = query.query_map(params![game, category, older], |r| Ok(Played { id: r.get(0)?, value: r.get(1)?, at: r.get(2)? }))?;
        Ok(rows.collect::<std::result::Result<_, _>>()?)
    }

    /// Makes every result so far `days` older.
    #[cfg(test)]
    pub fn age_results(&self, days: i64) {
        self.conn.execute("UPDATE results SET finished_at = finished_at - ?1", [days * 86_400]).unwrap();
    }

    pub fn mark_dealt(&self, game: &str, puzzle: &str) -> Result<()> {
        self.conn.execute("INSERT OR IGNORE INTO dealt (game, puzzle) VALUES (?1, ?2)", params![game, puzzle])?;
        Ok(())
    }

    pub fn was_dealt(&self, game: &str, puzzle: &str) -> Result<bool> {
        Ok(self
            .conn
            .query_row("SELECT 1 FROM dealt WHERE game = ?1 AND puzzle = ?2", params![game, puzzle], |_| Ok(()))
            .optional()?
            .is_some())
    }
}
