//! What the endpoint needs of its database, and the SQL for it. The tests run this SQL on SQLite.

use crate::report::{Kind, Report};
use serde::Deserialize;

pub const COUNT_SINCE: &str = "SELECT COUNT(*) AS n FROM reports WHERE created_at > ?1";
pub const INSERT: &str =
    "INSERT INTO reports (id, created_at, kind, message, email, item, versions, \
    device, last_attempt_at) VALUES (?1, ?2, ?3, ?4, ?5, ?6, ?7, ?8, ?2) \
    ON CONFLICT (id) DO NOTHING RETURNING id";
/// Oldest attempt first, so one report GitHub keeps refusing can't hold up the others.
pub const UNFILED: &str = "SELECT id, kind, message, email, item, versions, device FROM reports \
    WHERE issue_number IS NULL AND last_attempt_at < ?1 ORDER BY last_attempt_at LIMIT ?2";
pub const MARK_ATTEMPT: &str = "UPDATE reports SET last_attempt_at = ?2 WHERE id = ?1";
pub const MARK_FILED: &str = "UPDATE reports SET issue_number = ?2 WHERE id = ?1";
pub const DELETE_BEFORE: &str = "DELETE FROM reports WHERE created_at < ?1";

/// A row of `UNFILED`.
#[derive(Debug, Deserialize)]
pub struct Row {
    pub id: String,
    pub kind: String,
    pub message: String,
    pub email: Option<String>,
    pub item: String,
    pub versions: String,
    pub device: String,
}

impl Row {
    pub fn into_report(self) -> Option<Report> {
        Some(Report {
            kind: Kind::parse(&self.kind)?,
            id: self.id,
            message: self.message,
            email: self.email,
            item: self.item,
            versions: self.versions,
            device: self.device,
        })
    }
}

/// Times are Unix seconds. Errors are text for the log.
#[allow(async_fn_in_trait)]
pub trait Store {
    async fn count_since(&self, time: i64) -> Result<i64, String>;
    /// False when a report with this id is already stored.
    async fn insert(&self, report: &Report, now: i64) -> Result<bool, String>;
    async fn unfiled(&self, attempted_before: i64, limit: i64) -> Result<Vec<Report>, String>;
    async fn mark_attempt(&self, id: &str, now: i64) -> Result<(), String>;
    async fn mark_filed(&self, id: &str, issue: i64) -> Result<(), String>;
    async fn delete_before(&self, time: i64) -> Result<(), String>;
}
