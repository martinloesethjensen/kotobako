# Kotobako feedback

The endpoint behind the app's "Send feedback" sheet, so a learner can report something without a GitHub
account. A Rust Cloudflare Worker with its own D1 database, separate from the review site because this one
is public.

`POST https://feedback.kotobako.app/v1/reports`, `Content-Type: application/json`:

| Field | |
|---|---|
| `id` | A UUID. Sending the same one again is answered like the first time and files nothing new |
| `kind` | `wrong-data`, `bug`, `idea` or `other` |
| `message` | What they wrote |
| `email` | Optional, for a reply |
| `item`, `versions`, `device` | Optional context the app fills in |

`202` means the report is saved. Anything else is `{"error": "…"}`: `400` for a bad report, `429` for too
many, `503` when it could not be saved.

## What happens to a report

1. It is saved in D1, then filed as a GitHub issue labelled `report` (plus `bug` or `enhancement`).
2. If GitHub doesn't take it, a run every 30 minutes tries again, so an expired token loses nothing.
3. After 180 days the row is deleted, reply address included. The issue stays.

- **The email never goes in the issue**, which is public. The issue only says whether there is one.
- Everything a sender wrote is in a code block, so it can't mention people, link or embed anything.
- Limits: about 5 reports a minute per sender, and 100 a day from everyone together (`DAILY_CAP`).
- The sender's address is used for the limit only. It isn't stored or logged.

## Setting it up (owner, once)

In `feedback/`, after `npm install`:

1. **Database:** `npx wrangler d1 create kotobako-feedback`, put the id it prints in `wrangler.toml`
   (`database_id`, not a secret) and commit it. Then `npm run migrate`; you should see `0001_reports.sql ✅`.
2. **Deploy:** `npm run deploy`. This also creates the DNS record for `feedback.kotobako.app`. Reports are
   saved from now on, and filed once step 3 is done.
3. **GitHub token:** github.com → Settings → Developer settings → Fine-grained tokens → Generate. Only this
   repository, and only **Issues: Read and write**. Then `npx wrangler secret put GITHUB_TOKEN`. Issues are
   opened in the name of the token's owner. Note when it expires: after that, reports wait until you
   replace it the same way.
4. **Try it:**
   ```bash
   curl -i https://feedback.kotobako.app/v1/reports -H 'Content-Type: application/json' \
     -d "{\"id\":\"$(uuidgen)\",\"kind\":\"other\",\"message\":\"Test, please ignore\"}"
   ```
   You should get `202` and see a new issue.

Later changes need `npm run deploy` again, unless you connect `feedback/` to Workers Builds as the review
site's Worker is (`build.sh` already supports it).

## Replying to someone

The issue ends with the report's id:

```bash
npx wrangler d1 execute kotobako-feedback --remote --command "SELECT email FROM reports WHERE id = '<id>'"
```

If reports stop arriving, `npx wrangler tail kotobako-feedback` shows why filing fails. To see what is waiting:

```bash
npx wrangler d1 execute kotobako-feedback --remote --command "SELECT COUNT(*) FROM reports WHERE issue_number IS NULL"
```

## Working on it

`make feedback-test` runs the tests. They run the real migration and SQL on SQLite, and check that the kinds
match the app's `FeedbackReport` and the issue form.
