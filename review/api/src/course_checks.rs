//! What a course must satisfy before it is approved, and the snapshot approving it writes. Pure: the routes
//! load the course and the textbook range and call these.

use crate::course_store::Course;
use crate::proposal::is_kanji;
use serde::Serialize;
use serde_json::{json, Value};
use std::collections::{BTreeMap, BTreeSet};

/// The line shown whenever a course holds a counter: the data has no per-counter flag, and the app labels
/// every number above 10.
pub const COUNTER_INFO: &str = "Counter readings above 10 are unreviewed; the app labels them.";

const TEXTBOOK_RANGE: &str = "Textbook lesson numbers are within the book the course follows";

/// One approval check. `lessons` are the ids of the lessons that fail it (empty when it passes, or when the
/// check is about the whole course). A failing check stops approving; it stops sending a draft for review
/// only when `blocks_send` (an open proposal waits for a teacher's ruling, which can come after sending).
#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Check {
    pub id: &'static str,
    pub ok: bool,
    pub text: String,
    pub lessons: Vec<String>,
    /// What fails, when it isn't a lesson (the kanji with no reading). Absent when the check passes.
    #[serde(skip_serializing_if = "Option::is_none")]
    pub detail: Option<String>,
    pub blocks_send: bool,
}

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
pub struct Checks {
    /// Every check passes.
    pub ok: bool,
    pub checks: Vec<Check>,
    /// Lines that never block.
    pub info: Vec<String>,
}

impl Checks {
    /// Some failing check stops the course being sent for review.
    pub fn blocks_send(&self) -> bool {
        self.checks.iter().any(|c| !c.ok && c.blocks_send)
    }
}

/// The textbook a course follows, as far as the loaded grammar says.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Book {
    NotFollowing,
    /// `first_lesson..=last` are the book's lesson numbers.
    Range(i64, i64),
    /// The course follows a book that can't be found (grammar not loaded, or the book left it).
    Unknown,
}

fn check(id: &'static str, text: &str, failing: Vec<String>) -> Check {
    Check {
        id,
        ok: failing.is_empty(),
        text: text.into(),
        lessons: failing,
        detail: None,
        blocks_send: true,
    }
}

const READINGS: &str = "Every kanji in titles, summaries, goals and notes has a reading";

fn is_hiragana(c: char) -> bool {
    matches!(c, '\u{3041}'..='\u{3096}')
}

/// Whether the furigana dictionary gives the kanji at `start` a reading, and how many kanji that covers: the
/// longest key whose kanji part is a prefix of the kanji run there (and, only when it covers the whole run, up to
/// three hiragana after it). The same matching as the site's `ruby.ts` and the app's `FuriganaDictionary`.
fn read_length(chars: &[char], start: usize, readings: &BTreeMap<String, String>) -> Option<usize> {
    let run_end = (start..chars.len())
        .find(|&i| !is_kanji(chars[i]))
        .unwrap_or(chars.len());
    let mut best: Option<(usize, usize)> = None; // (total, kanji length)
    for kanji_length in (1..=run_end - start).rev() {
        let kanji_end = start + kanji_length;
        let hiragana_after = chars[kanji_end..]
            .iter()
            .take(3)
            .take_while(|c| is_hiragana(**c))
            .count();
        let max_suffix = if kanji_end == run_end {
            hiragana_after
        } else {
            0
        };
        for suffix in (0..=max_suffix).rev() {
            let key: String = chars[start..kanji_end + suffix].iter().collect();
            if readings.contains_key(&key) {
                let total = kanji_length + suffix;
                if best.is_none_or(|(t, _)| total > t) {
                    best = Some((total, kanji_length));
                }
            }
        }
    }
    best.map(|(_, kanji_length)| kanji_length)
}

/// The distinct runs of kanji in `text` that `readings` gives no furigana, in order of appearance.
pub fn unread_kanji(text: &str, readings: &BTreeMap<String, String>) -> Vec<String> {
    let chars: Vec<char> = text.chars().collect();
    let mut runs: Vec<String> = Vec::new();
    let mut run = String::new();
    let mut i = 0;
    while i < chars.len() {
        if is_kanji(chars[i]) {
            if let Some(length) = read_length(&chars, i, readings) {
                i += length;
                if !run.is_empty() {
                    runs.push(std::mem::take(&mut run));
                }
                continue;
            }
            run.push(chars[i]);
        } else if !run.is_empty() {
            runs.push(std::mem::take(&mut run));
        }
        i += 1;
    }
    if !run.is_empty() {
        runs.push(run);
    }
    let mut seen = BTreeSet::new();
    runs.retain(|r| seen.insert(r.clone()));
    runs
}

/// The course's own words, in the order a reader meets them.
fn course_texts(course: &Course) -> Vec<&str> {
    let mut texts = vec![course.title.as_str(), course.summary.as_str()];
    for l in &course.lessons {
        texts.extend([l.title.as_str(), l.goal.as_str(), l.note.as_str()]);
    }
    texts
}

pub fn run(course: &Course, book: Book, readings: &BTreeMap<String, String>) -> Checks {
    let lessons = &course.lessons;
    let mut checks = Vec::new();
    checks.push(Check {
        id: "has_lessons",
        ok: !lessons.is_empty(),
        text: "The course has at least one lesson".into(),
        lessons: Vec::new(),
        detail: None,
        blocks_send: true,
    });
    let ids = |keep: &dyn Fn(&crate::course_store::Lesson) -> bool| -> Vec<String> {
        lessons
            .iter()
            .filter(|l| keep(l))
            .map(|l| l.id.clone())
            .collect()
    };
    checks.push(check(
        "lesson_titles",
        "Every lesson has a title",
        ids(&|l| l.title.trim().is_empty()),
    ));
    checks.push(check(
        "lesson_goals",
        "Every lesson says what learners can do after it",
        ids(&|l| l.goal.trim().is_empty()),
    ));
    checks.push(check(
        "lesson_items",
        "Every lesson has at least one item",
        ids(&|l| l.items.is_empty()),
    ));
    checks.push(check(
        "no_repeats",
        "No item is in a lesson twice",
        ids(&|l| {
            let mut seen = BTreeSet::new();
            l.items
                .iter()
                .any(|i| !seen.insert((&i.dataset, &i.kind, &i.item_id)))
        }),
    ));
    // A point that is only proposed counts as present: what is wrong with it is the proposal's business. Once a
    // release carried it, it belongs in the data: if it isn't there, it was taken out again.
    checks.push(check(
        "items_loaded",
        "Every item is in the data, or is a grammar point proposed from this course",
        ids(&|l| {
            l.items
                .iter()
                .any(|i| !i.loaded && i.proposal.as_ref().is_none_or(|p| p.released))
        }),
    ));
    let proposal_in = |l: &crate::course_store::Lesson, wrong: &dyn Fn(&str) -> bool| {
        l.items
            .iter()
            .any(|i| i.proposal.as_ref().is_some_and(|p| wrong(&p.status)))
    };
    checks.push(check(
        "proposals_kept",
        "No grammar proposal was declined or withdrawn",
        ids(&|l| proposal_in(l, &|s| matches!(s, "declined" | "withdrawn"))),
    ));
    // Open proposals wait for a teacher or Martin: a course can be sent for review meanwhile.
    let mut waiting = check(
        "proposals_accepted",
        "No grammar proposal is still waiting for a teacher or Martin",
        ids(&|l| proposal_in(l, &|s| s == "open")),
    );
    waiting.blocks_send = false;
    checks.push(waiting);
    checks.push(match book {
        // A lesson number means nothing without the book it counts in, and courses.json forbids it.
        Book::NotFollowing => check(
            "textbook_range",
            TEXTBOOK_RANGE,
            ids(&|l| l.textbook_lesson.is_some()),
        ),
        Book::Range(first, last) => check(
            "textbook_range",
            TEXTBOOK_RANGE,
            ids(&|l| l.textbook_lesson.is_some_and(|n| n < first || n > last)),
        ),
        Book::Unknown => Check {
            id: "textbook_range",
            ok: false,
            text: TEXTBOOK_RANGE.into(),
            lessons: Vec::new(),
            detail: None,
            blocks_send: true,
        },
    });
    checks.push(Check {
        id: "own_words",
        ok: course.own_words_at.is_some(),
        text: "The author ticked that nothing is copied from a textbook".into(),
        lessons: Vec::new(),
        detail: None,
        blocks_send: true,
    });
    // The app shows furigana on every kanji, so a course can't use a kanji the data has no reading for.
    let mut unread: Vec<String> = Vec::new();
    for run in course_texts(course)
        .into_iter()
        .flat_map(|text| unread_kanji(text, readings))
    {
        if !unread.contains(&run) {
            unread.push(run);
        }
    }
    checks.push(Check {
        id: "readings",
        ok: unread.is_empty(),
        text: READINGS.into(),
        lessons: Vec::new(),
        detail: (!unread.is_empty()).then(|| format!("No reading yet for: {}", unread.join(", "))),
        blocks_send: true,
    });
    let mut info = Vec::new();
    if lessons
        .iter()
        .any(|l| l.items.iter().any(|i| i.course_kind == "counter"))
    {
        info.push(COUNTER_INFO.to_string());
    }
    Checks {
        ok: checks.iter().all(|c| c.ok),
        checks,
        info,
    }
}

fn level_rank(level: &str) -> (u8, String) {
    let rank = match level {
        "N5" => 0,
        "N4" => 1,
        "N3" => 2,
        "N2" => 3,
        "N1" => 4,
        _ => 5,
    };
    (rank, level.to_string())
}

/// The courses.json course object minus `revision`, `since` and `author`: what approving stores and the
/// export sends. `levels` are the items' distinct JLPT levels, N5 first.
pub fn approved_snapshot(course: &Course) -> Value {
    let levels: BTreeSet<(u8, String)> = course
        .lessons
        .iter()
        .flat_map(|l| l.items.iter())
        .filter_map(|i| i.jlpt.as_deref())
        .map(level_rank)
        .collect();
    let levels: Vec<String> = levels.into_iter().map(|(_, l)| l).collect();
    let lessons: Vec<Value> = course
        .lessons
        .iter()
        .map(|l| {
            let items: Vec<Value> = l
                .items
                .iter()
                .map(|i| {
                    let mut item = json!({ "kind": i.course_kind, "id": i.item_id });
                    if i.course_kind == "example" {
                        item["in"] = json!(i.dataset);
                    }
                    item
                })
                .collect();
            json!({
                "id": l.id, "title": l.title, "goal": l.goal,
                "note": if l.note.is_empty() { Value::Null } else { json!(l.note) },
                "textbook_lesson": l.textbook_lesson,
                "items": items,
            })
        })
        .collect();
    json!({
        "id": course.id, "title": course.title, "summary": course.summary, "levels": levels,
        "copied_from": course.copied_from.clone().unwrap_or(Value::Null),
        "follows": course.follows_book.as_ref().map_or(Value::Null, |b| json!({ "book": b })),
        "lessons": lessons,
    })
}
