//! The endpoint's rules. A report is stored before the app is told it was sent, and filed on GitHub
//! afterwards, so a GitHub outage or an expired token delays reports but loses none.

use crate::issue;
use crate::report::{self, Report, MAX_BODY};
use crate::store::Store;
use serde_json::Value;

pub const PATH: &str = "/v1/reports";
const DAY: i64 = 24 * 60 * 60;
/// Reports accepted in any 24 hours, from everyone together: the most issues a flood can open.
pub const DAILY_CAP: i64 = 100;
/// Reports, and the reply addresses in them, are deleted after this long. The issue stays.
pub const KEEP_DAYS: i64 = 180;
/// Leaves a report alone while the request that stored it may still be filing it.
const RETRY_AFTER: i64 = 10 * 60;
const RETRY_BATCH: i64 = 10;

pub struct Incoming<'a> {
    pub method: &'a str,
    pub path: &'a str,
    pub content_type: Option<&'a str>,
    /// Required, so that an oversized body is refused before it is read.
    pub content_length: Option<usize>,
}

#[derive(Debug, PartialEq, Eq)]
pub struct Refusal {
    pub status: u16,
    pub error: &'static str,
}

fn refuse<T>(status: u16, error: &'static str) -> Result<T, Refusal> {
    Err(Refusal { status, error })
}

/// Checks a request before its body is read.
pub fn check(request: &Incoming) -> Result<(), Refusal> {
    if request.path != PATH {
        return refuse(404, "not found");
    }
    if request.method != "POST" {
        return refuse(405, "use POST");
    }
    // Also keeps web pages out: a browser asks permission before sending JSON, and never gets it.
    let media_type = request.content_type.and_then(|t| t.split(';').next());
    if !media_type.is_some_and(|t| t.trim().eq_ignore_ascii_case("application/json")) {
        return refuse(415, "send application/json");
    }
    match request.content_length {
        None => refuse(411, "send a Content-Length"),
        Some(length) if length > MAX_BODY => refuse(413, "the report is too long"),
        Some(_) => Ok(()),
    }
}

/// Stores the report. Returns it when it is new and should be filed, `None` when it is a repeat.
pub async fn accept<S: Store>(body: &[u8], store: &S, now: i64) -> Result<Option<Report>, Refusal> {
    let report = match report::parse(body) {
        Ok(report) => report,
        Err(error) => return refuse(400, error),
    };
    let unavailable = |_| Refusal {
        status: 503,
        error: "the report could not be saved",
    };
    if store.count_since(now - DAY).await.map_err(unavailable)? >= DAILY_CAP {
        return refuse(429, "too many reports today");
    }
    let new = store.insert(&report, now).await.map_err(unavailable)?;
    Ok(new.then_some(report))
}

/// Opens issues. Returns the new issue's number.
#[allow(async_fn_in_trait)]
pub trait Tracker {
    async fn open_issue(&self, payload: &Value) -> Result<i64, String>;
}

pub async fn file<S: Store, T: Tracker>(
    report: &Report,
    store: &S,
    tracker: &T,
) -> Result<(), String> {
    let number = tracker.open_issue(&issue::payload(report)).await?;
    store.mark_filed(&report.id, number).await
}

/// The scheduled run: retries what GitHub hasn't taken and deletes old reports. Returns what went wrong.
pub async fn tidy<S: Store, T: Tracker>(store: &S, tracker: &T, now: i64) -> Vec<String> {
    let mut errors = Vec::new();
    if let Err(error) = store.delete_before(now - KEEP_DAYS * DAY).await {
        errors.push(error);
    }
    let waiting = match store.unfiled(now - RETRY_AFTER, RETRY_BATCH).await {
        Ok(reports) => reports,
        Err(error) => {
            errors.push(error);
            return errors;
        }
    };
    for report in waiting {
        let result = match store.mark_attempt(&report.id, now).await {
            Ok(()) => file(&report, store, tracker).await,
            Err(error) => Err(error),
        };
        if let Err(error) = result {
            errors.push(format!("{}: {error}", report.id));
        }
    }
    errors
}

/// The rate limit's key for a sender. One IPv6 customer has a whole /64, so those count as one sender.
pub fn sender_key(address: Option<&str>) -> String {
    match address.and_then(|a| a.parse::<std::net::IpAddr>().ok()) {
        Some(std::net::IpAddr::V6(v6)) => {
            let s = v6.segments();
            format!("{:x}:{:x}:{:x}:{:x}::/64", s[0], s[1], s[2], s[3])
        }
        Some(v4) => v4.to_string(),
        None => "unknown".to_string(),
    }
}
