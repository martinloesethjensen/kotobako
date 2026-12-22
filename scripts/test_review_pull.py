import contextlib
import hashlib
import io
import json
import os
import subprocess
import tempfile
import unittest
from pathlib import Path

import review_pull as rp

REPO = Path(__file__).resolve().parent.parent


def git(cwd, *args):
    return subprocess.run(["git", *args], cwd=cwd, check=True, capture_output=True, text=True).stdout.strip()


class HttpErrorTests(unittest.TestCase):
    def test_the_workers_json_error_is_shown(self):
        self.assertEqual(rp.describe_http_error(401, "application/json", b'{"error":"sign in first"}'),
                         "HTTP 401 from the site: sign in first")

    def test_an_access_page_points_at_the_token(self):
        page = b"<!doctype html><html><head><title>Error \xe3\x83\xbb Cloudflare Access</title></head></html>"
        message = rp.describe_http_error(401, "text/html", page)
        self.assertIn("HTTP 401 from Cloudflare Access", message)
        self.assertIn("Keychain", message)
        self.assertIn("Service Auth", message)

    def test_anything_else_is_shown_short(self):
        self.assertEqual(rp.describe_http_error(502, "text/plain", b"x" * 500), "HTTP 502: " + "x" * 200)


class PullTests(unittest.TestCase):
    """Each test runs in a fresh local clone, based on the clone's HEAD (this branch)."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.clone = Path(self.tmp.name) / "repo"
        subprocess.run(["git", "clone", "--quiet", "--local", "--no-hardlinks", str(REPO), str(self.clone)],
                       check=True)
        git(self.clone, "config", "user.email", "test@example.com")
        git(self.clone, "config", "user.name", "Test")
        # CI checks a pull request out detached; `git switch -` in the tests needs a branch to come back to.
        git(self.clone, "switch", "--quiet", "-C", "under-test")
        self.cwd = os.getcwd()
        os.chdir(self.clone)

    def tearDown(self):
        os.chdir(self.cwd)
        self.tmp.cleanup()

    def sha(self, name):
        return hashlib.sha256((self.clone / "data" / f"{name}.json").read_bytes()).hexdigest()

    def batch_file(self, batch):
        path = Path(self.tmp.name) / "batch.json"
        path.write_text(json.dumps(batch, ensure_ascii=False), encoding="utf-8")
        return str(path)

    def run_pull(self, batch, *extra):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            code = rp.main(["--from-file", self.batch_file(batch), "--today", "2026-11-07", "--base", "HEAD",
                            *extra])
        return code, out.getvalue(), err.getvalue()

    def example_change(self, files):
        grammar = json.loads((self.clone / "data" / "grammar.json").read_text(encoding="utf-8"))
        point = grammar["grammar"][0]
        example = point["usages"][0]["examples"][0]
        item = {**example, "en": "A reviewed English line."}
        return {"files": files, "stamps": [], "suggestions": [{
            "id": 41, "action": "change", "dataset": "grammar", "kind": "example", "item_id": example["id"],
            "entry_id": point["id"], "parent_kind": None, "parent_id": None, "item_title": example["jp"],
            "item": item, "editable": ["jp", "en", "particle_blanks"], "furigana": None, "comment": "",
            "credit": {"role": "teacher", "name": None}, "decided_at": "2026-11-06T10:00:00Z"}]}

    def test_pull_writes_a_branch_with_the_change(self):
        base = git(self.clone, "rev-parse", "HEAD")
        code, out, err = self.run_pull(self.example_change({"grammar": self.sha("grammar")}))
        self.assertEqual(code, 0, err)
        self.assertEqual(git(self.clone, "branch", "--show-current"), "review-pull/2026-11-07")
        self.assertEqual(git(self.clone, "rev-list", "--count", f"{base}..HEAD"), "1")
        diff = git(self.clone, "diff", base, "HEAD", "--", "data/grammar.json")
        changed = [l for l in diff.splitlines() if l.startswith(("+ ", "- ", "+\t", "-\t"))
                   or (l[:1] in "+-" and not l.startswith(("+++", "---")))]
        self.assertEqual(len(changed), 2, diff)
        self.assertIn("A reviewed English line.", changed[1])
        self.assertIn("a teacher", out)
        self.assertEqual(git(self.clone, "status", "--porcelain"), "")
        check = subprocess.run(["python3", "scripts/update_data.py", "--check"], cwd=self.clone,
                               capture_output=True, text=True)
        self.assertEqual(check.returncode, 0, check.stdout + check.stderr)

    def test_refuses_when_main_is_ahead_of_the_site(self):
        before = (self.clone / "data" / "grammar.json").read_bytes()
        branch = git(self.clone, "branch", "--show-current")
        code, _, err = self.run_pull(self.example_change({"grammar": "0" * 64}))
        self.assertEqual(code, 1)
        self.assertIn("The site's copy of grammar.json is older than main", err)
        self.assertEqual(git(self.clone, "branch", "--show-current"), branch)
        self.assertEqual(git(self.clone, "branch", "--list", "review-pull/*"), "")
        self.assertEqual((self.clone / "data" / "grammar.json").read_bytes(), before)

    def test_refuses_a_dirty_tree(self):
        (self.clone / "README.md").write_text("changed\n", encoding="utf-8")
        code, _, err = self.run_pull(self.example_change({"grammar": self.sha("grammar")}))
        self.assertEqual(code, 1)
        self.assertIn("commit or set aside your changes first", err)

    def course_batch(self, title="Food", withdrawn=(), **extra):
        verb = json.loads((self.clone / "data" / "verbs.json").read_text(encoding="utf-8"))["verbs"][0]
        verb_id = verb["dict"]
        course = {"id": "ab3k9x", "title": title, "summary": "Eating", "levels": ["N5"], "copied_from": None,
                  "follows": None,
                  "lessons": [{"id": "q7w2ze", "title": "Eat", "goal": "Order a meal", "note": None,
                               "textbook_lesson": None, "items": [{"kind": "verb", "id": verb_id}]}]}
        course.update(extra)
        return {"files": {}, "suggestions": [], "stamps": [], "withdrawn_courses": list(withdrawn),
                "courses": [{"course": course, "credit": {"role": "teacher", "name": "Aiko S."},
                             "approved_at": "2026-11-05T12:00:00Z", "exported_at": None}]}

    def courses_file(self):
        return json.loads((self.clone / "data" / "courses.json").read_text(encoding="utf-8"))

    def test_a_courses_only_batch_fills_courses_json(self):
        base = git(self.clone, "rev-parse", "HEAD")
        code, out, err = self.run_pull(self.course_batch())
        self.assertEqual(code, 0, err)
        changed = git(self.clone, "diff", "--name-only", base, "HEAD").splitlines()
        self.assertIn("data/courses.json", changed)
        self.assertNotIn("data/manifest.sig", changed)
        (course,) = self.courses_file()["courses"]
        self.assertEqual((course["id"], course["revision"], course["since"]), ("ab3k9x", 1, "2026-11-07"))
        self.assertEqual(course["author"], {"name": "Aiko S.", "role": "teacher"})
        text = (self.clone / "data" / "courses.json").read_text(encoding="utf-8")
        self.assertEqual(text, json.dumps(json.loads(text), indent=2, ensure_ascii=False) + "\n")
        self.assertIn("Site suggestion ids: none. Stamp ids: none. Course ids: ab3k9x.", out.splitlines())
        self.assertIn("### Courses", out)
        self.assertEqual(git(self.clone, "status", "--porcelain"), "")
        check = subprocess.run(["python3", "scripts/update_data.py", "--check"], cwd=self.clone,
                               capture_output=True, text=True)
        self.assertEqual(check.returncode, 0, check.stdout + check.stderr)

    def test_a_course_with_a_missing_item_is_skipped_and_the_rest_still_pulled(self):
        batch = self.course_batch(title="Gone")
        batch["courses"][0]["course"]["lessons"][0]["items"][0]["id"] = "no-such-verb"
        code, out, err = self.run_pull(batch)
        self.assertEqual(code, 0, err)
        self.assertEqual(git(self.clone, "branch", "--list", "review-pull/*"), "")
        self.assertIn("Skipped Gone (ab3k9x)", out)
        self.assertIn("Course ids: none.", out)

    def test_a_course_is_pulled_after_the_suggestions_it_depends_on(self):
        grammar = json.loads((self.clone / "data" / "grammar.json").read_text(encoding="utf-8"))
        point = grammar["grammar"][0]
        example = {"id": "zq9zq9", "jp": "つかれたんです。", "en": "I'm tired."}
        batch = self.course_batch(lessons=[{"id": "q7w2ze", "title": "Eat", "goal": "Order a meal", "note": None,
                                            "textbook_lesson": None,
                                            "items": [{"kind": "example", "in": "grammar", "id": "zq9zq9"}]}])
        batch["files"] = {"grammar": self.sha("grammar")}
        batch["suggestions"] = [{
            "id": 41, "action": "add", "dataset": "grammar", "kind": "example", "item_id": "zq9zq9",
            "entry_id": point["id"], "parent_kind": "usage", "parent_id": point["usages"][0]["id"],
            "item_title": example["jp"], "item": example, "editable": None, "furigana": None, "comment": "",
            "credit": {"role": "teacher", "name": None}, "decided_at": "2026-11-06T10:00:00Z"}]
        code, out, err = self.run_pull(batch)
        self.assertEqual(code, 0, err)
        self.assertIn("Site suggestion ids: 41. Stamp ids: none. Course ids: ab3k9x.", out.splitlines())
        self.assertEqual(self.courses_file()["courses"][0]["lessons"][0]["items"][0]["id"], "zq9zq9")

    def first_example(self):
        verb = json.loads((self.clone / "data" / "verbs.json").read_text(encoding="utf-8"))["verbs"][0]
        return verb, verb["examples"][0]

    def publish_course(self):
        """Pulls a course that uses a verb's first example and merges it, so the next pull sees it as published."""
        verb, example = self.first_example()
        lesson = {"id": "q7w2ze", "title": "Eat", "goal": "Order a meal", "note": None, "textbook_lesson": None,
                  "items": [{"kind": "example", "in": "verbs", "id": example["id"]}]}
        self.assertEqual(self.run_pull(self.course_batch(lessons=[lesson]))[0], 0)
        git(self.clone, "switch", "--quiet", "-")
        git(self.clone, "merge", "--quiet", "review-pull/2026-11-07")

    def delete_first_example(self, **extra):
        verb, example = self.first_example()
        batch = {"files": {"verbs": self.sha("verbs")}, "stamps": [], "courses": [], "withdrawn_courses": [],
                 "suggestions": [{
                     "id": 50, "action": "delete", "dataset": "verbs", "kind": "example", "item_id": example["id"],
                     "entry_id": verb["dict"], "parent_kind": None, "parent_id": None, "item_title": example["jp"],
                     "item": None, "editable": None, "furigana": None, "comment": "",
                     "credit": {"role": "teacher", "name": None}, "decided_at": "2026-11-06T10:00:00Z"}]}
        batch.update(extra)
        return batch, example["id"]

    def test_a_deletion_a_published_course_uses_is_held_and_the_rest_goes_through(self):
        self.publish_course()
        batch, example_id = self.delete_first_example()
        change = self.example_change({"grammar": self.sha("grammar")})
        batch["suggestions"] += change["suggestions"]
        batch["files"]["grammar"] = self.sha("grammar")
        code, out, err = self.run_pull(batch, "--today", "2026-11-08")
        self.assertEqual(code, 0, err)
        self.assertIn("used by the course \u201cFood\u201d; approve the course without it first", out)
        self.assertIn("Site suggestion ids: 41. Stamp ids: none. Course ids: none.", out.splitlines())
        self.assertIn(example_id, (self.clone / "data" / "verbs.json").read_text(encoding="utf-8"))

    def test_a_deletion_goes_through_once_the_course_is_withdrawn_in_the_batch(self):
        self.publish_course()
        batch, example_id = self.delete_first_example(withdrawn_courses=["ab3k9x"])
        code, out, err = self.run_pull(batch, "--today", "2026-11-08")
        self.assertEqual(code, 0, err)
        self.assertIn("Site suggestion ids: 50. Stamp ids: none. Course ids: ab3k9x.", out.splitlines())
        self.assertNotIn(example_id, (self.clone / "data" / "verbs.json").read_text(encoding="utf-8"))

    def test_a_kept_course_that_no_longer_fits_the_data_stops_the_pull_before_update_data(self):
        self.publish_course()
        # The new snapshot drops the verb, so the deletion goes ahead, but it uses a kanji kanji.json lacks, so
        # the published copy is kept and still points at the deleted verb.
        batch, example_id = self.delete_first_example()
        other = self.course_batch(title="\u9e92\u9e9f")
        other["courses"][0]["course"]["lessons"][0]["items"] = [{"kind": "verb", "id": "no-such"}]
        batch["courses"] = other["courses"]
        code, out, err = self.run_pull(batch, "--today", "2026-11-08")
        self.assertEqual(code, 2)
        self.assertIn("Food", err)
        self.assertIn(example_id, err)
        self.assertIn("approve the course without", err)
        self.assertIn("### Courses", out)
        self.assertNotIn("update_data.py failed", err)

    def test_a_published_course_the_site_stops_listing_is_reported_even_with_nothing_else(self):
        self.publish_course()
        batch = {"files": {}, "suggestions": [], "stamps": [], "courses": [], "withdrawn_courses": []}
        code, out, err = self.run_pull(batch, "--today", "2026-11-08")
        self.assertEqual(code, 0, err)
        self.assertIn("Food (ab3k9x) is published but the site no longer lists it", out)
        self.assertNotIn("Nothing to export.", out)

    def test_an_empty_batch_with_the_courses_key_has_nothing_to_export(self):
        batch = {"files": {}, "suggestions": [], "stamps": [], "courses": [], "withdrawn_courses": []}
        code, out, _ = self.run_pull(batch)
        self.assertEqual(code, 0)
        self.assertIn("Nothing to export.", out)

    def test_a_second_pull_updates_the_course_and_withdraws_it(self):
        self.assertEqual(self.run_pull(self.course_batch())[0], 0)
        git(self.clone, "switch", "--quiet", "-")
        git(self.clone, "merge", "--quiet", "review-pull/2026-11-07")
        code, out, err = self.run_pull(self.course_batch(title="Food and drink"), "--today", "2026-11-08")
        self.assertEqual(code, 0, err)
        self.assertEqual(self.courses_file()["courses"][0]["revision"], 2)
        self.assertEqual(self.courses_file()["courses"][0]["since"], "2026-11-07")
        git(self.clone, "switch", "--quiet", "-")
        git(self.clone, "merge", "--quiet", "review-pull/2026-11-08")
        batch = {"files": {}, "suggestions": [], "stamps": [], "courses": [], "withdrawn_courses": ["ab3k9x"]}
        code, out, err = self.run_pull(batch, "--today", "2026-11-09")
        self.assertEqual(code, 0, err)
        self.assertEqual((self.courses_file()["courses"], self.courses_file()["withdrawn"]), ([], ["ab3k9x"]))
        self.assertIn("Course ids: ab3k9x.", out)

    def test_a_withdrawn_course_that_was_never_published_changes_nothing(self):
        batch = {"files": {}, "suggestions": [], "stamps": [], "courses": [], "withdrawn_courses": ["never0"]}
        code, out, err = self.run_pull(batch)
        self.assertEqual(code, 0, err)
        self.assertEqual(git(self.clone, "branch", "--list", "review-pull/*"), "")
        self.assertEqual(self.courses_file()["withdrawn"], [])

    def test_empty_batch_does_nothing(self):
        code, out, _ = self.run_pull({"files": {}, "suggestions": [], "stamps": []})
        self.assertEqual(code, 0)
        self.assertIn("Nothing to export.", out)
        self.assertEqual(git(self.clone, "branch", "--list", "review-pull/*"), "")


if __name__ == "__main__":
    unittest.main()
