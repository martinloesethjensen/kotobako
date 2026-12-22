mod support;

use review_api::app::AppConfig;
use review_api::app::{handle, ApiRequest};
use serde_json::{json, Value};
use support::review::*;
use support::source::FakeSource;
use support::sqlite::SqliteStore;
use support::{claims_for, jwk, rs_header, token, NOW};

const CLIENT: &str = "service-token-id.access";

fn export_token(common_name: &str) -> String {
    let mut claims = claims_for(None, "export-aud");
    claims["common_name"] = json!(common_name);
    token(rs_header(), claims)
}

async fn as_token(s: &SqliteStore, method: &str, path: &str, jwt: String) -> Response {
    let req = ApiRequest {
        method: method.into(),
        path: path.into(),
        query: String::new(),
        origin: Some(SITE.into()),
        jwt: Some(jwt),
        body: b"{}".to_vec(),
    };
    let cfg = AppConfig {
        access: support::cfg().with_export("export-aud", CLIENT),
        site_origin: SITE.into(),
    };
    handle(req, &cfg, &[jwk()], s, &FakeSource::empty(), NOW, T0).await
}

#[tokio::test(flavor = "current_thread")]
async fn the_export_token_reads_export_only() {
    let s = seeded().await;
    assert_eq!(
        as_token(&s, "GET", "/api/export", export_token(CLIENT))
            .await
            .status,
        200
    );
    for (method, path) in [
        ("GET", "/api/items"),
        ("GET", "/api/me"),
        ("GET", "/api/inbox"),
        ("GET", "/api/admin/export"),
        ("POST", "/api/admin/exported"),
    ] {
        let r = as_token(&s, method, path, export_token(CLIENT)).await;
        assert_eq!(r.status, 403, "{method} {path}");
    }
    let wrong = as_token(
        &s,
        "GET",
        "/api/export",
        export_token("someone-else.access"),
    )
    .await;
    assert_eq!(wrong.status, 403);
    assert_eq!(get(&s, "/api/export", MARTIN).await.status, 403);
    assert_eq!(get(&s, "/api/export", AIKO).await.status, 403);
}

/// `(kind, id, content_hash)` of the first example of a verb.
async fn first_example(s: &SqliteStore, verb: &str) -> (String, String) {
    let r = get(
        s,
        &format!("/api/review?{}", q(&[("dataset", "verbs"), ("id", verb)])),
        AIKO,
    )
    .await;
    let p = r.body["parts"]
        .as_array()
        .unwrap()
        .iter()
        .find(|p| p["kind"] == "example")
        .unwrap();
    (
        p["item_id"].as_str().unwrap().into(),
        p["content_hash"].as_str().unwrap().into(),
    )
}

async fn decide(s: &SqliteStore, id: &Value, body: Value) {
    let mut body = body;
    body["id"] = id.clone();
    let r = post(s, "/api/decide", body, MARTIN).await;
    assert_eq!(r.status, 200, "{}", r.body);
}

#[tokio::test(flavor = "current_thread")]
async fn export_lists_accepted_work_once() {
    let s = seeded().await;
    assert_eq!(
        post(
            &s,
            "/api/me/public-name",
            json!({"public_name": "Aiko S."}),
            AIKO
        )
        .await
        .status,
        200
    );
    let (ex, hash) = first_example(&s, "たべる").await;
    let change = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex,
        "base_hash": hash, "action": "change", "edits": {"en": "Reviewer's English."}}),
        AIKO,
    )
    .await;
    assert_eq!(change.status, 201, "{}", change.body);
    decide(
        &s,
        &change.body["id"],
        json!({"decision": "accept", "edits": {"en": "Owner's English."}}),
    )
    .await;
    let (ex2, hash2) = first_example(&s, "のむ").await;
    let delete = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex2,
        "base_hash": hash2, "action": "delete", "comment": "Unnatural."}),
        BEN,
    )
    .await;
    assert_eq!(delete.status, 201, "{}", delete.body);
    decide(&s, &delete.body["id"], json!({"decision": "accept"})).await;
    let add = post(&s, "/api/add", json!({"dataset": "words", "kind": "entry",
        "fields": {"class": "noun", "dict": "ねこ", "kanji": "猫", "meaning": "cat", "jlpt": "N5"}}), AIKO).await;
    assert_eq!(add.status, 201, "{}", add.body);
    decide(&s, &add.body["id"], json!({"decision": "accept"})).await;
    let (ex3, hash3) = first_example(&s, "みる").await;
    let open = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex3,
        "base_hash": hash3, "action": "note", "comment": "Hmm."}),
        BEN,
    )
    .await;
    assert_eq!(open.status, 201, "{}", open.body);

    let r = as_token(&s, "GET", "/api/export", export_token(CLIENT)).await;
    assert_eq!(r.status, 200, "{}", r.body);
    assert!(
        !r.body.to_string().contains('@'),
        "an email leaked: {}",
        r.body
    );
    let list = r.body["suggestions"].as_array().unwrap();
    let ids: Vec<&Value> = list.iter().map(|x| &x["id"]).collect();
    assert_eq!(
        ids,
        vec![&change.body["id"], &delete.body["id"], &add.body["id"]]
    );
    let c = &list[0];
    assert_eq!(c["action"], "change");
    assert_eq!(c["item"]["en"], "Owner's English.");
    let editable: Vec<&str> = c["editable"]
        .as_array()
        .unwrap()
        .iter()
        .map(|v| v.as_str().unwrap())
        .collect();
    assert!(
        editable.contains(&"jp") && editable.contains(&"particle_blanks"),
        "{editable:?}"
    );
    assert_eq!(c["credit"], json!({"role": "native", "name": "Aiko S."}));
    assert_eq!(list[1]["item"], Value::Null);
    assert_eq!(list[1]["editable"], Value::Null);
    assert_eq!(list[2]["item"]["dict"], "ねこ");
    assert_eq!(r.body["files"]["verbs"], "abc"); // the test snapshot's placeholder sha256
    assert_eq!(r.body["stamps"], json!([]));

    let marked = post(
        &s,
        "/api/admin/exported",
        json!({"suggestions": ids.iter().map(|v| (*v).clone()).collect::<Vec<_>>(), "stamps": []}),
        MARTIN,
    )
    .await;
    assert_eq!(marked.status, 200, "{}", marked.body);
    let again = get(&s, "/api/admin/export", MARTIN).await;
    assert_eq!(again.status, 200);
    assert_eq!(again.body["suggestions"], json!([]));
}

#[tokio::test(flavor = "current_thread")]
async fn marking_exported_skips_rows_that_are_not_accepted() {
    let s = seeded().await;
    let (ex, hash) = first_example(&s, "たべる").await;
    let open = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex,
        "base_hash": hash, "action": "change", "edits": {"en": "Open still."}}),
        AIKO,
    )
    .await;
    let r = post(
        &s,
        "/api/admin/exported",
        json!({"suggestions": [open.body["id"]], "stamps": []}),
        MARTIN,
    )
    .await;
    assert_eq!(r.status, 200, "{}", r.body);
    decide(&s, &open.body["id"], json!({"decision": "accept"})).await;
    let listed = get(&s, "/api/admin/export", MARTIN).await;
    assert_eq!(listed.body["suggestions"][0]["id"], open.body["id"]);
}

#[tokio::test(flavor = "current_thread")]
async fn a_change_is_stale_in_export_once_newer_data_is_loaded() {
    let s = seeded().await;
    let (ex, hash) = first_example(&s, "たべる").await;
    let plain = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex,
        "base_hash": hash, "action": "change", "edits": {"en": "Plain accept."}}),
        AIKO,
    )
    .await;
    decide(&s, &plain.body["id"], json!({"decision": "accept"})).await;
    let r = get(&s, "/api/admin/export", MARTIN).await;
    assert_eq!(r.body["suggestions"][0]["stale"], false);

    let mut verbs = doc(review_api::data::DataFile::Verbs);
    let verb = verbs["verbs"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|v| v["dict"] == "たべる")
        .unwrap();
    verb["examples"][0]["en"] = json!("Changed on main.");
    load_bytes(
        &s,
        review_api::data::DataFile::Verbs,
        verbs.to_string().as_bytes(),
    )
    .await;
    let r = get(&s, "/api/admin/export", MARTIN).await;
    assert_eq!(r.body["suggestions"][0]["stale"], true);

    // Edit then accept builds on the data as it is now, so it isn't stale.
    let (_, hash) = first_example(&s, "たべる").await;
    let edited = post(
        &s,
        "/api/suggest",
        json!({"dataset": "verbs", "kind": "example", "id": ex,
        "base_hash": hash, "action": "change", "edits": {"en": "Reviewer."}}),
        BEN,
    )
    .await;
    let mut verbs2 = verbs.clone();
    verbs2["verbs"]
        .as_array_mut()
        .unwrap()
        .iter_mut()
        .find(|v| v["dict"] == "たべる")
        .unwrap()["examples"][0]["jp"] = json!("食べてから寝る。");
    load_bytes(
        &s,
        review_api::data::DataFile::Verbs,
        verbs2.to_string().as_bytes(),
    )
    .await;
    decide(
        &s,
        &edited.body["id"],
        json!({"decision": "accept", "edits": {"en": "Owner."}}),
    )
    .await;
    let r = get(&s, "/api/admin/export", MARTIN).await;
    let row = r.body["suggestions"]
        .as_array()
        .unwrap()
        .iter()
        .find(|x| x["id"] == edited.body["id"])
        .unwrap()
        .clone();
    assert_eq!(row["stale"], false, "{row}");
}

// --- Courses (step 7, PR 7E) --------------------------------------------------------------------------

async fn export(s: &SqliteStore) -> Value {
    let r = get(s, "/api/admin/export", MARTIN).await;
    assert_eq!(r.status, 200, "{}", r.body);
    assert!(
        !r.body.to_string().contains('@'),
        "an email leaked: {}",
        r.body
    );
    r.body
}

async fn mark_courses(s: &SqliteStore, ids: &[&str]) -> Response {
    post(
        s,
        "/api/admin/exported",
        json!({"suggestions": [], "stamps": [], "courses": ids}),
        MARTIN,
    )
    .await
}

fn count(s: &SqliteStore, sql: &str) -> i64 {
    s.conn.borrow().query_row(sql, [], |r| r.get(0)).unwrap()
}

#[tokio::test(flavor = "current_thread")]
async fn export_sends_approved_snapshot_not_draft_edits() {
    let s = seeded().await;
    s.execute("UPDATE users SET public_role = 'teacher' WHERE email = 'keiko@example.com'");
    let id = approved_course(&s, AIKO, KEIKO).await;
    let before = export(&s).await;
    let list = before["courses"].as_array().unwrap();
    assert_eq!(list.len(), 1, "{before}");
    let c = &list[0];
    assert_eq!(c["course"]["id"], id.as_str());
    assert_eq!(c["course"]["title"], "Food");
    assert_eq!(
        c["course"]["lessons"][0]["items"].as_array().unwrap().len(),
        2
    );
    for key in ["revision", "since", "author"] {
        assert!(c["course"].get(key).is_none(), "{key} is the pull's: {c}");
    }
    assert_eq!(c["credit"], json!({"role": "native"}), "no name, no key");
    assert_eq!(c["approved_at"], T0);
    assert_eq!(c["exported_at"], Value::Null);
    // Edit the approved course: it is a draft again, and the old snapshot keeps shipping.
    let r = post(&s, "/api/course/edit", json!({"id": id}), AIKO).await;
    assert_eq!(r.status, 200, "{}", r.body);
    let save = json!({"id": id, "title": "Changed", "summary": "New", "lessons": [
        {"title": "New", "goal": "Other", "note": "", "items": []}]});
    assert_eq!(post(&s, "/api/course/save", save, AIKO).await.status, 200);
    let after = export(&s).await;
    assert_eq!(
        after["courses"], before["courses"],
        "the draft edits stay home"
    );
    assert_eq!(after["courses"][0]["course"]["title"], "Food");
}

#[tokio::test(flavor = "current_thread")]
async fn export_skips_drafts_and_in_review() {
    let s = seeded().await;
    let draft = post(
        &s,
        "/api/course/create",
        json!({"start": "scratch", "title": "Draft"}),
        AIKO,
    )
    .await;
    assert_eq!(draft.status, 201);
    course_in_review(&s, BEN).await;
    let approved = approved_course(&s, AIKO, KEIKO).await;
    let gone = approved_course(&s, BEN, KEIKO).await;
    let r = post(&s, "/api/course/withdraw", json!({"id": gone}), BEN).await;
    assert_eq!(r.status, 200, "{}", r.body);
    let out = export(&s).await;
    let ids: Vec<&Value> = out["courses"]
        .as_array()
        .unwrap()
        .iter()
        .map(|c| &c["course"]["id"])
        .collect();
    assert_eq!(ids, vec![&json!(approved)], "{out}");
    assert_eq!(
        out["withdrawn_courses"],
        json!([gone]),
        "approved once, so listed even though never marked"
    );
}

#[tokio::test(flavor = "current_thread")]
async fn credit_read_at_export_time() {
    let s = seeded().await;
    s.execute("UPDATE users SET public_role = 'teacher' WHERE email = 'aiko@example.com'");
    approved_course(&s, AIKO, KEIKO).await;
    assert_eq!(
        export(&s).await["courses"][0]["credit"],
        json!({"role": "teacher"})
    );
    let r = post(
        &s,
        "/api/me/public-name",
        json!({"public_name": "Aiko S."}),
        AIKO,
    )
    .await;
    assert_eq!(r.status, 200);
    assert_eq!(
        export(&s).await["courses"][0]["credit"],
        json!({"role": "teacher", "name": "Aiko S."})
    );
    s.execute("UPDATE users SET public_role = 'owner' WHERE email = 'aiko@example.com'");
    assert_eq!(
        export(&s).await["courses"][0]["credit"],
        json!({"role": "owner", "name": "Aiko S."})
    );
}

#[tokio::test(flavor = "current_thread")]
async fn withdrawn_listed_for_every_approved_course_whether_or_not_exported() {
    let s = seeded().await;
    let sent = approved_course(&s, AIKO, KEIKO).await;
    let unsent = approved_course(&s, BEN, KEIKO).await;
    assert_eq!(mark_courses(&s, &[&sent]).await.status, 200);
    for id in [&sent, &unsent] {
        let who = if *id == sent { AIKO } else { BEN };
        let r = post(&s, "/api/course/withdraw", json!({"id": id}), who).await;
        assert_eq!(r.status, 200, "{}", r.body);
    }
    let out = export(&s).await;
    assert_eq!(
        out["courses"],
        json!([]),
        "a withdrawn course isn't sent again"
    );
    let mut both = vec![sent.clone(), unsent.clone()];
    both.sort();
    assert_eq!(
        out["withdrawn_courses"],
        json!(both),
        "one withdrawn between the pull and the tick is listed too"
    );
    // A course withdrawn before it was ever approved has nothing to take out of the app.
    let draft = post(
        &s,
        "/api/course/create",
        json!({"start": "scratch", "title": "Never approved"}),
        AIKO,
    )
    .await;
    let draft = draft.body["id"].as_str().unwrap().to_string();
    let r = post(&s, "/api/course/withdraw", json!({"id": draft}), AIKO).await;
    assert_eq!(r.status, 200, "{}", r.body);
    assert_eq!(export(&s).await["withdrawn_courses"], json!(both));
}

#[tokio::test(flavor = "current_thread")]
async fn mark_exported_sets_course_exported_at() {
    let s = seeded().await;
    let id = approved_course(&s, AIKO, KEIKO).await;
    let r = mark_courses(&s, &[&id, "nope00"]).await;
    assert_eq!(r.status, 200, "{}", r.body);
    assert_eq!(r.body, json!({"suggestions": 0, "stamps": 0, "courses": 1}));
    assert_eq!(export(&s).await["courses"][0]["exported_at"], T0);
    // Marking again, or with ids the site doesn't know, changes nothing.
    let again = mark_courses(&s, &[&id, "nope00"]).await;
    assert_eq!(again.body["courses"], 0);
    let draft = post(
        &s,
        "/api/course/create",
        json!({"start": "scratch", "title": "Draft"}),
        AIKO,
    )
    .await;
    let draft = draft.body["id"].as_str().unwrap().to_string();
    assert_eq!(
        mark_courses(&s, &[&draft]).await.body["courses"],
        0,
        "no approved version"
    );
    assert_eq!(
        count(
            &s,
            &format!(
                "SELECT COUNT(*) FROM courses WHERE id = '{draft}' AND exported_at IS NOT NULL"
            )
        ),
        0
    );
    // Older callers that don't know about courses still work.
    let old = post(
        &s,
        "/api/admin/exported",
        json!({"suggestions": [], "stamps": []}),
        MARTIN,
    )
    .await;
    assert_eq!(old.status, 200, "{}", old.body);
    assert_eq!(
        count(
            &s,
            "SELECT COUNT(*) FROM audit_log WHERE action = 'export.mark'"
        ),
        4,
        "one audit row per mark"
    );
    let detail: String = s
        .conn
        .borrow()
        .query_row(
            "SELECT detail FROM audit_log WHERE action = 'export.mark' ORDER BY id LIMIT 1",
            [],
            |r| r.get(0),
        )
        .unwrap();
    assert!(detail.contains(&id), "{detail}");
}

#[tokio::test(flavor = "current_thread")]
async fn a_course_re_approved_after_export_is_marked_again() {
    let s = seeded().await;
    let id = approved_course(&s, AIKO, KEIKO).await;
    assert_eq!(mark_courses(&s, &[&id]).await.body["courses"], 1);
    assert_eq!(
        post(&s, "/api/course/edit", json!({"id": id}), AIKO)
            .await
            .status,
        200
    );
    let r = post(
        &s,
        "/api/course/submit",
        json!({"id": id, "own_words": true}),
        AIKO,
    )
    .await;
    assert_eq!(r.status, 200, "{}", r.body);
    let version = course_version(&s, &id);
    let r = post_at(
        &s,
        "/api/course/approve",
        json!({"id": id, "version": version}),
        KEIKO,
        "2026-11-07T12:00:00Z",
    )
    .await;
    assert_eq!(r.status, 200, "{}", r.body);
    assert_eq!(mark_courses(&s, &[&id]).await.body["courses"], 1);
}
