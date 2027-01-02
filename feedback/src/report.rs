//! What the app sends, and what is accepted. The fields and kinds are the app's `FeedbackReport`
//! (Packages/VerbKit/Sources/VerbKit/Lookup/FeedbackReport.swift) plus the `id` a retry repeats.

use serde::{Deserialize, Serialize};

/// Bytes of JSON accepted. The app's 4000-character message fits several times over.
pub const MAX_BODY: usize = 64 * 1024;
/// The app counts grapheme clusters, which can be several `char`s each, so this is looser than its 4000.
const MAX_MESSAGE: usize = 16_000;
const MAX_CONTEXT: usize = 200;

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "kebab-case")]
pub enum Kind {
    WrongData,
    Bug,
    Idea,
    Other,
}

impl Kind {
    pub const ALL: [Kind; 4] = [Kind::WrongData, Kind::Bug, Kind::Idea, Kind::Other];

    pub fn as_str(self) -> &'static str {
        match self {
            Kind::WrongData => "wrong-data",
            Kind::Bug => "bug",
            Kind::Idea => "idea",
            Kind::Other => "other",
        }
    }

    pub fn parse(text: &str) -> Option<Kind> {
        Kind::ALL.into_iter().find(|k| k.as_str() == text)
    }
}

#[derive(Debug, Clone, PartialEq, Eq, Deserialize)]
pub struct Report {
    pub id: String,
    pub kind: Kind,
    pub message: String,
    #[serde(default)]
    pub email: Option<String>,
    #[serde(default)]
    pub item: String,
    #[serde(default)]
    pub versions: String,
    #[serde(default)]
    pub device: String,
}

/// A report ready to store, or the reason it can't be.
pub fn parse(body: &[u8]) -> Result<Report, &'static str> {
    let raw: Report = serde_json::from_slice(body).map_err(|_| "not a valid report")?;
    let id = raw.id.to_ascii_lowercase();
    if !is_uuid(&id) {
        return Err("id must be a UUID");
    }
    let message = clean(&raw.message, true, MAX_MESSAGE);
    if message.is_empty() {
        return Err("message is empty");
    }
    let email = raw.email.unwrap_or_default().trim().to_string();
    if !email.is_empty() && !is_plausible_email(&email) {
        return Err("email is not an address");
    }
    Ok(Report {
        id,
        kind: raw.kind,
        message,
        email: (!email.is_empty()).then_some(email),
        item: clean(&raw.item, false, MAX_CONTEXT),
        versions: clean(&raw.versions, false, MAX_CONTEXT),
        device: clean(&raw.device, false, MAX_CONTEXT),
    })
}

/// Drops control characters and the ones that reorder text on screen, trims, and cuts to `max` chars.
fn clean(text: &str, multiline: bool, max: usize) -> String {
    let kept: String = text
        .replace("\r\n", "\n")
        .chars()
        .map(|c| {
            if !multiline && c.is_whitespace() {
                ' '
            } else {
                c
            }
        })
        .filter(|c| !c.is_control() || matches!(c, '\n' | '\t'))
        .filter(|c| !matches!(c, '\u{202A}'..='\u{202E}' | '\u{2066}'..='\u{2069}'))
        .collect();
    kept.trim().chars().take(max).collect()
}

fn is_uuid(text: &str) -> bool {
    text.len() == 36
        && text.bytes().enumerate().all(|(i, b)| match i {
            8 | 13 | 18 | 23 => b == b'-',
            _ => b.is_ascii_hexdigit(),
        })
}

/// The same loose check as the app's `FeedbackEmail`.
fn is_plausible_email(text: &str) -> bool {
    let Some((local, domain)) = text.split_once('@') else {
        return false;
    };
    text.chars().count() <= 254
        && !text.chars().any(|c| c.is_whitespace() || c.is_control())
        && !local.is_empty()
        && !domain.contains('@')
        && domain.contains('.')
        && domain.split('.').all(|label| !label.is_empty())
}
