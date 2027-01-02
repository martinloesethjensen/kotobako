use feedback_api::app::*;
use feedback_api::issue::{kind_option, payload};
use feedback_api::report::{parse, Kind, Report, MAX_BODY};
use feedback_api::store::{self, Row, Store};
use rusqlite::{params, Connection, OptionalExtension};
use serde_json::{json, Value};
use std::cell::{Cell, RefCell};

const ID: &str = "0b6f2c1e-8a53-4c7e-9a55-1f2e3d4c5b6a";
const NOW: i64 = 1_800_000_000;
const DAY: i64 = 86_400;

fn body(changes: Value) -> Vec<u8> {
    let mut report = json!({
        "id": ID, "kind": "wrong-data", "message": "いきした should be いきました",
        "item": "Verb: いく (行く)", "versions": "App 1.0 · Data 42", "device": "iOS 26.1 · iPhone17,1",
    });
    for (key, value) in changes.as_object().unwrap() {
        report[key] = value.clone();
    }
    report.to_string().into_bytes()
}

fn report(changes: Value) -> Report {
    parse(&body(changes)).unwrap()
}

/// The real migration and the real SQL, on SQLite.
struct Sqlite(Connection);

impl Sqlite {
    fn new() -> Sqlite {
        let db = Connection::open_in_memory().unwrap();
        db.execute_batch(include_str!("../migrations/0001_reports.sql"))
            .unwrap();
        Sqlite(db)
    }
    fn issue(&self, id: &str) -> Option<i64> {
        let sql = "SELECT issue_number FROM reports WHERE id = ?1";
        self.0.query_row(sql, [id], |r| r.get(0)).unwrap()
    }
}

fn text(e: rusqlite::Error) -> String {
    e.to_string()
}

impl Store for Sqlite {
    async fn count_since(&self, time: i64) -> Result<i64, String> {
        let row = self.0.query_row(store::COUNT_SINCE, [time], |r| r.get("n"));
        row.map_err(text)
    }
    async fn insert(&self, r: &Report, now: i64) -> Result<bool, String> {
        let values = params![
            r.id,
            now,
            r.kind.as_str(),
            r.message,
            r.email,
            r.item,
            r.versions,
            r.device
        ];
        let id = self
            .0
            .query_row(store::INSERT, values, |r| r.get::<_, String>(0));
        Ok(id.optional().map_err(text)?.is_some())
    }
    async fn unfiled(&self, before: i64, limit: i64) -> Result<Vec<Report>, String> {
        let mut statement = self.0.prepare(store::UNFILED).map_err(text)?;
        let rows = statement.query_map([before, limit], |r| {
            Ok(Row {
                id: r.get("id")?,
                kind: r.get("kind")?,
                message: r.get("message")?,
                email: r.get("email")?,
                item: r.get("item")?,
                versions: r.get("versions")?,
                device: r.get("device")?,
            })
        });
        let rows: Result<Vec<Row>, _> = rows.map_err(text)?.collect();
        Ok(rows
            .map_err(text)?
            .into_iter()
            .map(|r| r.into_report().unwrap())
            .collect())
    }
    async fn mark_attempt(&self, id: &str, now: i64) -> Result<(), String> {
        let done = self.0.execute(store::MARK_ATTEMPT, params![id, now]);
        done.map(|_| ()).map_err(text)
    }
    async fn mark_filed(&self, id: &str, issue: i64) -> Result<(), String> {
        let done = self.0.execute(store::MARK_FILED, params![id, issue]);
        done.map(|_| ()).map_err(text)
    }
    async fn delete_before(&self, time: i64) -> Result<(), String> {
        let done = self.0.execute(store::DELETE_BEFORE, [time]);
        done.map(|_| ()).map_err(text)
    }
}

#[derive(Default)]
struct FakeGitHub {
    down: Cell<bool>,
    opened: RefCell<Vec<Value>>,
}

impl Tracker for FakeGitHub {
    async fn open_issue(&self, payload: &Value) -> Result<i64, String> {
        if self.down.get() {
            return Err("GitHub answered 503".into());
        }
        self.opened.borrow_mut().push(payload.clone());
        Ok(self.opened.borrow().len() as i64)
    }
}

#[test]
fn kinds_and_their_words_match_the_app() {
    let swift = include_str!("../../Packages/VerbKit/Sources/VerbKit/Lookup/FeedbackReport.swift");
    let form = include_str!("../../.github/ISSUE_TEMPLATE/report-issue.yml");
    assert!(swift.contains("case wrongData = \"wrong-data\""));
    for kind in Kind::ALL {
        assert_eq!(Kind::parse(kind.as_str()), Some(kind));
        assert_eq!(serde_json::to_value(kind).unwrap(), kind.as_str());
        let option = format!("\"{}\"", kind_option(kind));
        assert!(swift.contains(&option), "{option}");
        assert!(form.contains(&option), "{option}");
    }
    let cases = swift.matches("\n    case ").count();
    assert_eq!(cases, Kind::ALL.len(), "the app has a kind this doesn't");
}

#[test]
fn only_json_posts_of_a_known_size_reach_the_body() {
    let ask = |method, path, content_type, content_length| {
        let request = Incoming {
            method,
            path,
            content_type,
            content_length,
        };
        check(&request).map_err(|r| r.status)
    };
    let json = Some("application/json; charset=utf-8");
    assert_eq!(ask("POST", PATH, json, Some(10)), Ok(()));
    assert_eq!(ask("POST", "/", json, Some(10)), Err(404));
    assert_eq!(ask("GET", PATH, None, None), Err(405));
    assert_eq!(ask("POST", PATH, Some("text/plain"), Some(10)), Err(415));
    assert_eq!(ask("POST", PATH, json, None), Err(411));
    assert_eq!(ask("POST", PATH, json, Some(MAX_BODY + 1)), Err(413));
}

#[test]
fn reports_are_checked_and_tidied() {
    let ok = report(
        json!({"id": ID.to_uppercase(), "message": "  a\r\nb\u{202E}\u{0}  ",
        "item": "one\ntwo", "email": " me@example.com "}),
    );
    assert_eq!(
        (ok.id.as_str(), ok.message.as_str(), ok.item.as_str()),
        (ID, "a\nb", "one two")
    );
    assert_eq!(ok.email.as_deref(), Some("me@example.com"));
    assert_eq!(report(json!({"email": " "})).email, None);
    assert_eq!(report(json!({"email": null})).email, None);
    // 4000 of the app's characters, each several chars long, are kept whole.
    let long = "か\u{3099}".repeat(4000);
    assert_eq!(report(json!({"message": long})).message, long);
    for bad in [
        json!({"id": "1"}),
        json!({"kind": "praise"}),
        json!({"message": " \n"}),
        json!({"email": "me@example"}),
        json!({"email": "a@b@c.com"}),
    ] {
        assert!(parse(&body(bad.clone())).is_err(), "{bad}");
    }
}

#[test]
fn the_issue_says_everything_but_the_email() {
    let issue = payload(&report(json!({"email": "me@example.com"})));
    assert_eq!(
        issue["title"],
        "[REPORT] Verb: いく (行く): いきした should be いきました"
    );
    assert_eq!(issue["labels"], json!(["report"]));
    let text = issue["body"].as_str().unwrap();
    for part in [
        "いきました",
        "App 1.0 · Data 42",
        "iPhone17,1",
        ID,
        "kept privately",
    ] {
        assert!(text.contains(part), "{part}");
    }
    assert!(!issue.to_string().contains("example.com"));
    let idea = payload(&report(
        json!({"kind": "idea", "item": "", "message": "x".repeat(99)}),
    ));
    assert_eq!(idea["labels"], json!(["report", "enhancement"]));
    assert_eq!(idea["title"], format!("[REPORT] {}…", "x".repeat(60)));
    assert!(idea["body"].as_str().unwrap().contains("Item: app"));
}

#[test]
fn a_message_cannot_leave_its_code_block() {
    let issue = payload(&report(
        json!({"message": "```\n@someone ````` ![x](http://x)"}),
    ));
    let text = issue["body"].as_str().unwrap();
    let block = "``````text\n```\n@someone ````` ![x](http://x)\n``````\n";
    assert!(text.contains(block), "{text}");
}

#[tokio::test]
async fn a_report_is_stored_then_filed_once() {
    let (store, github) = (Sqlite::new(), FakeGitHub::default());
    let new = accept(&body(json!({})), &store, NOW).await.unwrap();
    file(&new.unwrap(), &store, &github).await.unwrap();
    assert_eq!(store.issue(ID), Some(1));
    // The app sends the same id again when it never saw the answer.
    assert_eq!(accept(&body(json!({})), &store, NOW).await, Ok(None));
    assert!(tidy(&store, &github, NOW + DAY).await.is_empty());
    assert_eq!(github.opened.borrow().len(), 1);
}

#[tokio::test]
async fn a_report_github_refused_is_filed_later() {
    let (store, github) = (Sqlite::new(), FakeGitHub::default());
    github.down.set(true);
    let new = accept(&body(json!({})), &store, NOW).await.unwrap();
    assert!(file(&new.unwrap(), &store, &github).await.is_err());
    // Too soon: the request that stored it may still be filing it.
    assert!(tidy(&store, &github, NOW + 60).await.is_empty());
    assert_eq!(tidy(&store, &github, NOW + 1800).await.len(), 1);
    github.down.set(false);
    assert!(tidy(&store, &github, NOW + 3600).await.is_empty());
    assert_eq!(store.issue(ID), Some(1));
}

#[tokio::test]
async fn the_daily_cap_and_the_deletion_of_old_reports() {
    let (store, github) = (Sqlite::new(), FakeGitHub::default());
    let numbered = |n: i64| body(json!({"id": format!("{}{n:04}", &ID[..32])}));
    for n in 0..DAILY_CAP {
        assert!(accept(&numbered(n), &store, NOW).await.is_ok());
    }
    let refused = accept(&numbered(DAILY_CAP), &store, NOW + 1).await;
    assert_eq!(refused.unwrap_err().status, 429);
    assert!(accept(&numbered(DAILY_CAP), &store, NOW + DAY)
        .await
        .is_ok());
    tidy(&store, &github, NOW + KEEP_DAYS * DAY + 1).await;
    assert_eq!(store.count_since(0).await, Ok(1));
}

#[test]
fn senders_are_counted_by_address_or_ipv6_network() {
    assert_eq!(sender_key(Some("203.0.113.7")), "203.0.113.7");
    assert_eq!(
        sender_key(Some("2001:db8:1:2:aaaa::1")),
        sender_key(Some("2001:db8:1:2:bbbb::2"))
    );
    assert_eq!(sender_key(None), "unknown");
}
