//! The GitHub issue for a report. Issues are public and anyone can send a report, so everything a sender
//! wrote goes in a code block, where GitHub makes no links, images, mentions or references of it.
//! The email is never written here, only whether there is one.

use crate::report::{Kind, Report};
use serde_json::{json, Value};

/// The words of `report-issue.yml`'s dropdown, so both ways of reporting read the same.
pub fn kind_option(kind: Kind) -> &'static str {
    match kind {
        Kind::WrongData => "Wrong content (a conjugation, reading, translation, example or lesson)",
        Kind::Bug => {
            "A problem with the app (a crash, a layout problem, something that does not work)"
        }
        Kind::Idea => "An idea or a wish",
        Kind::Other => "Something else",
    }
}

fn labels(kind: Kind) -> Vec<&'static str> {
    match kind {
        Kind::Bug => vec!["report", "bug"],
        Kind::Idea => vec!["report", "enhancement"],
        Kind::WrongData | Kind::Other => vec!["report"],
    }
}

/// A code block whose fence is longer than any run of backticks inside, so the text can't close it.
fn fenced(text: &str) -> String {
    let longest = text
        .split(|c| c != '`')
        .map(str::len)
        .max()
        .unwrap_or_default();
    let fence = "`".repeat(longest.max(2) + 1);
    format!("{fence}text\n{text}\n{fence}")
}

fn title(report: &Report) -> String {
    let first_line = report.message.lines().next().unwrap_or_default();
    let mut excerpt: String = first_line.chars().take(60).collect();
    if excerpt.len() < first_line.len() {
        excerpt.push('…');
    }
    if report.item.is_empty() {
        format!("[REPORT] {excerpt}")
    } else {
        format!("[REPORT] {}: {excerpt}", report.item)
    }
}

/// The JSON body of `POST /repos/{repo}/issues`.
pub fn payload(report: &Report) -> Value {
    let item = if report.item.is_empty() {
        "app"
    } else {
        &report.item
    };
    let context = format!(
        "Item: {item}\nVersions: {}\nDevice: {}",
        report.versions, report.device
    );
    let reply = if report.email.is_some() {
        "They left a reply address, which is kept privately."
    } else {
        "They left no reply address."
    };
    let body = format!(
        "Sent from the app's feedback sheet.\n\n### What is it about?\n\n{}\n\n### What they wrote\n\n{}\n\n### Context\n\n{}\n\n{reply} Report `{}`.",
        kind_option(report.kind),
        fenced(&report.message),
        fenced(&context),
        report.id
    );
    json!({"title": title(report), "body": body, "labels": labels(report.kind)})
}
