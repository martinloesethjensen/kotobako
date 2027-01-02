//! The Worker entry points: requests, the schedule, D1 and GitHub. The rules are in `app`.
//! Logs carry report ids and errors only, never what someone wrote, their email or their address.

use crate::app::{accept, check, file, sender_key, tidy, Incoming, Refusal, Tracker};
use crate::report::Report;
use crate::store::{self, Row, Store};
use serde::Deserialize;
use serde_json::{json, Value};
use worker::wasm_bindgen::JsValue;
use worker::{
    console_error, event, js_sys, Context, D1Database, D1PreparedStatement, Env, Fetch, Headers,
    Method, Request, RequestInit, Response, Result, ScheduleContext, ScheduledEvent,
};

struct D1Store(D1Database);

impl D1Store {
    fn bind(
        &self,
        sql: &str,
        values: &[JsValue],
    ) -> std::result::Result<D1PreparedStatement, String> {
        self.0.prepare(sql).bind(values).map_err(|e| e.to_string())
    }

    async fn run(&self, sql: &str, values: &[JsValue]) -> std::result::Result<(), String> {
        let statement = self.bind(sql, values)?;
        statement.run().await.map(|_| ()).map_err(|e| e.to_string())
    }
}

/// D1 takes JavaScript numbers; seconds and issue numbers are far below where those lose precision.
fn number(value: i64) -> JsValue {
    JsValue::from_f64(value as f64)
}

impl Store for D1Store {
    async fn count_since(&self, time: i64) -> std::result::Result<i64, String> {
        let statement = self.bind(store::COUNT_SINCE, &[number(time)])?;
        let count = statement.first::<i64>(Some("n")).await;
        Ok(count.map_err(|e| e.to_string())?.unwrap_or_default())
    }

    async fn insert(&self, report: &Report, now: i64) -> std::result::Result<bool, String> {
        let email = report.email.as_deref().map_or(JsValue::NULL, JsValue::from);
        let values = [
            report.id.as_str().into(),
            number(now),
            report.kind.as_str().into(),
            report.message.as_str().into(),
            email,
            report.item.as_str().into(),
            report.versions.as_str().into(),
            report.device.as_str().into(),
        ];
        let statement = self.bind(store::INSERT, &values)?;
        let id = statement.first::<String>(Some("id")).await;
        Ok(id.map_err(|e| e.to_string())?.is_some())
    }

    async fn unfiled(&self, before: i64, limit: i64) -> std::result::Result<Vec<Report>, String> {
        let statement = self.bind(store::UNFILED, &[number(before), number(limit)])?;
        let rows = statement.all().await.and_then(|r| r.results::<Row>());
        let rows = rows.map_err(|e| e.to_string())?;
        Ok(rows.into_iter().filter_map(Row::into_report).collect())
    }

    async fn mark_attempt(&self, id: &str, now: i64) -> std::result::Result<(), String> {
        self.run(store::MARK_ATTEMPT, &[id.into(), number(now)])
            .await
    }

    async fn mark_filed(&self, id: &str, issue: i64) -> std::result::Result<(), String> {
        self.run(store::MARK_FILED, &[id.into(), number(issue)])
            .await
    }

    async fn delete_before(&self, time: i64) -> std::result::Result<(), String> {
        self.run(store::DELETE_BEFORE, &[number(time)]).await
    }
}

struct GitHub {
    url: String,
    token: String,
}

impl GitHub {
    fn new(env: &Env) -> Result<GitHub> {
        Ok(GitHub {
            url: format!(
                "{}/repos/{}/issues",
                env.var("GITHUB_API")?,
                env.var("GITHUB_REPO")?
            ),
            token: env.secret("GITHUB_TOKEN")?.to_string(),
        })
    }

    async fn post(&self, payload: &Value) -> Result<(u16, String)> {
        let headers = Headers::new();
        headers.set("Accept", "application/vnd.github+json")?;
        headers.set("Authorization", &format!("Bearer {}", self.token))?;
        headers.set("Content-Type", "application/json")?;
        headers.set("User-Agent", "kotobako-feedback")?;
        headers.set("X-GitHub-Api-Version", "2022-11-28")?;
        let mut init = RequestInit::new();
        init.with_method(Method::Post)
            .with_headers(headers)
            .with_body(Some(payload.to_string().into()));
        let request = Request::new_with_init(&self.url, &init)?;
        let mut response = Fetch::Request(request).send().await?;
        Ok((response.status_code(), response.text().await?))
    }
}

impl Tracker for GitHub {
    async fn open_issue(&self, payload: &Value) -> std::result::Result<i64, String> {
        #[derive(Deserialize)]
        struct Issue {
            number: i64,
        }
        let (status, body) = self.post(payload).await.map_err(|e| e.to_string())?;
        if status != 201 {
            return Err(format!("GitHub answered {status}"));
        }
        let issue: Issue = serde_json::from_str(&body).map_err(|e| e.to_string())?;
        Ok(issue.number)
    }
}

fn now() -> i64 {
    (js_sys::Date::now() / 1000.0) as i64
}

fn log_error(error: &str) {
    console_error!("{}", json!({"message": "filing failed", "error": error}));
}

fn respond(status: u16, body: Value) -> Result<Response> {
    let response = Response::from_json(&body)?.with_status(status);
    response.headers().set("Cache-Control", "no-store")?;
    Ok(response)
}

fn refused(refusal: Refusal) -> Result<Response> {
    respond(refusal.status, json!({"error": refusal.error}))
}

#[event(fetch)]
async fn fetch(mut req: Request, env: Env, ctx: Context) -> Result<Response> {
    let headers = req.headers();
    let content_type = headers.get("Content-Type")?;
    let content_length = headers.get("Content-Length")?;
    let address = headers.get("CF-Connecting-IP")?;
    let checked = check(&Incoming {
        method: req.method().as_ref(),
        path: &req.path(),
        content_type: content_type.as_deref(),
        content_length: content_length.and_then(|l| l.parse().ok()),
    });
    if let Err(refusal) = checked {
        return refused(refusal);
    }
    let limiter = env.rate_limiter("SENDER_LIMIT")?;
    if !limiter.limit(sender_key(address.as_deref())).await?.success {
        return refused(Refusal {
            status: 429,
            error: "too many reports, try again in a minute",
        });
    }
    let body = req.bytes().await?;
    let store = D1Store(env.d1("DB")?);
    match accept(&body, &store, now()).await {
        Err(refusal) => {
            if refusal.status >= 500 {
                log_error(refusal.error);
            }
            return refused(refusal);
        }
        Ok(Some(report)) => ctx.wait_until(async move {
            let filed = match GitHub::new(&env) {
                Ok(github) => file(&report, &store, &github).await,
                Err(error) => Err(error.to_string()),
            };
            if let Err(error) = filed {
                log_error(&format!("{}: {error}", report.id));
            }
        }),
        Ok(None) => {}
    }
    respond(202, json!({"status": "received"}))
}

#[event(scheduled)]
async fn scheduled(_event: ScheduledEvent, env: Env, _ctx: ScheduleContext) {
    let setup = || Ok::<_, worker::Error>((D1Store(env.d1("DB")?), GitHub::new(&env)?));
    match setup() {
        Ok((store, github)) => {
            for error in tidy(&store, &github, now()).await {
                log_error(&error);
            }
        }
        Err(error) => log_error(&error.to_string()),
    }
}
