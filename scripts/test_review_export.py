import copy
import json
import unittest

import mark_reviewed as mr
import review_export as rx
import update_data as ud

TODAY = "2026-11-07"


def counter(**fields):
    base = {"id": "hon", "counter": "本", "reading": "ほん", "meaning": "long, thin things", "jlpt": "N5",
            "sound": "h-b", "symbol": "pencil", "overrides": {}, "readings": {"1": ["いっぽん"]},
            "things": [{"id": "th1abc", "word": "傘", "kana": "かさ", "meaning": "umbrella", "fit": "primary"}],
            "examples": [{"id": "ex1abc", "jp": "傘を三本ください。", "en": "Three umbrellas, please."}],
            "pitfalls": [], "related": []}
    base.update(fields)
    return base


def docs():
    grammar_point = {
        "id": "n-desu", "title": "んです", "summary": "s", "jlpt": "N4",
        "usages": [{"id": "us1abc", "heading": "H", "explanation": "E",
                    "examples": [{"id": "ex2abc", "jp": "どうしたんですか。", "en": "What's wrong?"}]}],
        "pitfalls": [], "contrasts": [], "related": [],
    }
    verb = {"dict": "たべる", "kanji": "食べる", "type": "ru", "jlpt": "N5", "meaning": "to eat",
            "forms": {"te": "たべて", "potential": "たべられる"},
            "examples": [{"id": "ex3abc", "form": "te", "jp": "食べてから寝ます。", "en": "I eat, then sleep."}]}
    return {
        "verbs": {"verbs": [verb]},
        "words": {"words": [{"class": "noun", "dict": "いぬ", "kanji": "犬", "meaning": "dog"}]},
        "counters": {"counters": [counter()]},
        "grammar": {"grammar": [grammar_point]},
        "furigana": {"readings": {"傘": "かさ"}},
    }


def suggestion(id, action, dataset, kind, item_id, entry_id, item=None, **extra):
    s = {"id": id, "action": action, "dataset": dataset, "kind": kind, "item_id": item_id, "entry_id": entry_id,
         "parent_kind": None, "parent_id": None, "item_title": extra.pop("title", item_id), "item": item,
         "editable": None, "furigana": None, "comment": "", "credit": {"role": "native", "name": None},
         "decided_at": "2026-11-06T10:00:00Z"}
    s.update(extra)
    return s


def batch(suggestions=(), stamps=()):
    return {"files": {}, "suggestions": list(suggestions), "stamps": list(stamps)}


def stamp_request(id, dataset, entry, content_hash, by="native", name=None):
    return {"id": id, "dataset": dataset, "kind": "entry", "item_id": entry["id"], "entry_id": entry["id"],
            "item_title": entry.get("title", entry["id"]), "content_hash": content_hash, "by": by, "name": name,
            "reviewer_name": "Aiko", "created_at": "2026-11-06T10:00:00Z"}


class ChangeTests(unittest.TestCase):
    def test_change_sets_only_editable_keys(self):
        d = docs()
        verb = copy.deepcopy(d["verbs"]["verbs"][0])
        item = {**verb, "meaning": "to eat (a meal)", "forms": {"te": "WRONG"}}
        del item["kanji"]
        s = suggestion(1, "change", "verbs", "entry", "たべる", "たべる", item, editable=["meaning", "kanji"])
        report = rx.apply_batch(batch([s]), d, TODAY)
        out = d["verbs"]["verbs"][0]
        self.assertEqual(out["meaning"], "to eat (a meal)")
        self.assertNotIn("kanji", out)
        self.assertEqual(out["forms"], {"te": "たべて", "potential": "たべられる"})
        self.assertEqual(report.suggestion_ids, [1])
        self.assertEqual(len(report.applied), 1)

    def test_a_part_change_reaches_a_nested_example(self):
        d = docs()
        item = {"id": "ex2abc", "jp": "どうしたんですか。", "en": "What happened?"}
        s = suggestion(2, "change", "grammar", "example", "ex2abc", "n-desu", item, editable=["jp", "en"])
        rx.apply_batch(batch([s]), d, TODAY)
        self.assertEqual(d["grammar"]["grammar"][0]["usages"][0]["examples"][0]["en"], "What happened?")


class OverlapTests(unittest.TestCase):
    def usage_change(self, id, **edits):
        usage = docs()["grammar"]["grammar"][0]["usages"][0]
        item = {**usage, **edits}
        return suggestion(id, "change", "grammar", "usage", "us1abc", "n-desu", item,
                          editable=["heading", "explanation"])

    def test_two_changes_to_one_item_both_land(self):
        d = docs()
        report = rx.apply_batch(batch([self.usage_change(20, heading="New heading"),
                                       self.usage_change(21, explanation="New explanation")]), d, TODAY)
        usage = d["grammar"]["grammar"][0]["usages"][0]
        self.assertEqual((usage["heading"], usage["explanation"]), ("New heading", "New explanation"))
        self.assertEqual(report.suggestion_ids, [20, 21])

    def test_conflicting_changes_skip_the_later(self):
        d = docs()
        report = rx.apply_batch(batch([self.usage_change(22, heading="First"),
                                       self.usage_change(23, heading="Second")]), d, TODAY)
        self.assertEqual(d["grammar"]["grammar"][0]["usages"][0]["heading"], "First")
        self.assertEqual(report.suggestion_ids, [22])
        self.assertEqual(len(report.skipped), 1)
        self.assertIn("suggestion 23", report.skipped[0].text)
        self.assertIn("another change in this batch", report.skipped[0].text)

    def test_stale_change_is_skipped(self):
        d = docs()
        change = {**self.usage_change(24, heading="Late"), "stale": True}
        report = rx.apply_batch(batch([change]), d, TODAY)
        self.assertEqual(d["grammar"]["grammar"][0]["usages"][0]["heading"], "H")
        self.assertEqual(report.suggestion_ids, [])
        self.assertIn("the data changed since it was accepted", report.skipped[0].text)


class AdditionTests(unittest.TestCase):
    def test_addition_goes_to_its_parent(self):
        d = docs()
        example = {"id": "new123", "jp": "疲れたんです。", "en": "I'm tired."}
        under_usage = suggestion(3, "add", "grammar", "example", "new123", "n-desu", example,
                                 parent_kind="usage", parent_id="us1abc", furigana={"疲": "つか"})
        word = {"class": "noun", "dict": "ねこ", "kanji": "猫", "meaning": "cat"}
        new_word = suggestion(4, "add", "words", "entry", "noun:ねこ", "noun:ねこ", word)
        report = rx.apply_batch(batch([under_usage, new_word]), d, TODAY)
        self.assertEqual(d["grammar"]["grammar"][0]["usages"][0]["examples"][-1], example)
        self.assertEqual(d["words"]["words"][-1], word)
        self.assertEqual(d["furigana"]["readings"]["疲"], "つか")
        self.assertEqual(report.suggestion_ids, [3, 4])

    def test_furigana_added_once(self):
        d = docs()
        example = {"id": "new124", "jp": "傘です。", "en": "An umbrella."}
        s = suggestion(5, "add", "counters", "example", "new124", "hon", example,
                       parent_kind="entry", parent_id="hon", furigana={"傘": "がさ"})
        report = rx.apply_batch(batch([s]), d, TODAY)
        self.assertEqual(d["furigana"]["readings"]["傘"], "かさ")
        self.assertTrue(any("傘" in line.text for line in report.skipped))


class RemovalTests(unittest.TestCase):
    def test_change_and_removal_of_the_same_item(self):
        d = docs()
        item = {"id": "ex1abc", "jp": "傘を三本ください。", "en": "Changed."}
        change = suggestion(6, "change", "counters", "example", "ex1abc", "hon", item, editable=["jp", "en"])
        removal = suggestion(7, "delete", "counters", "example", "ex1abc", "hon")
        report = rx.apply_batch(batch([change, removal]), d, TODAY)
        self.assertEqual(d["counters"]["counters"][0]["examples"], [])
        self.assertEqual(report.suggestion_ids, [6, 7])
        later = suggestion(8, "change", "counters", "example", "ex1abc", "hon", item, editable=["en"])
        report = rx.apply_batch(batch([later]), d, TODAY)
        self.assertEqual([line.text for line in report.skipped], ["ex1abc (suggestion 8): no longer in the data"])
        self.assertEqual(report.suggestion_ids, [])

    def test_removing_an_entry(self):
        d = docs()
        report = rx.apply_batch(batch([suggestion(9, "delete", "words", "entry", "noun:いぬ", "noun:いぬ")]), d, TODAY)
        self.assertEqual(d["words"]["words"], [])
        self.assertEqual(report.suggestion_ids, [9])


class StampTests(unittest.TestCase):
    def test_stamp_written_with_name(self):
        d = docs()
        point = d["grammar"]["grammar"][0]
        req = stamp_request(1, "grammar", point, ud.review_hash(point), name="Aiko")
        report = rx.apply_batch(batch(stamps=[req]), d, TODAY)
        self.assertEqual(point["review"], {"by": "native", "on": TODAY, "sha256": ud.review_hash(point), "name": "Aiko"})
        self.assertEqual(ud.check_reviews(d["grammar"]["grammar"]), [])
        self.assertEqual(report.stamp_ids, [1])

    def test_stamp_skipped_when_the_batch_changes_its_entry(self):
        d = docs()
        entry = d["counters"]["counters"][0]
        req = stamp_request(2, "counters", entry, ud.review_hash(entry, ud.COUNTER_GENERATED))
        item = {**entry["examples"][0], "en": "Changed."}
        change = suggestion(10, "change", "counters", "example", "ex1abc", "hon", item, editable=["en"])
        report = rx.apply_batch(batch([change], [req]), d, TODAY)
        self.assertNotIn("review", entry)
        self.assertEqual(report.stamp_ids, [])
        self.assertTrue(any("hon" in line.text and "changes" in line.text for line in report.skipped))

    def test_stamp_skipped_when_the_entry_changed_since(self):
        d = docs()
        entry = d["counters"]["counters"][0]
        req = stamp_request(3, "counters", entry, "0" * 64)
        report = rx.apply_batch(batch(stamps=[req]), d, TODAY)
        self.assertNotIn("review", entry)
        self.assertEqual([line.text for line in report.skipped], ["hon (stamp 3): changed since it was stamped"])

    def test_change_removes_a_stale_stamp(self):
        d = docs()
        entry = d["counters"]["counters"][0]
        entry["review"] = mr.stamp(entry, "teacher", "2026-10-01", ud.COUNTER_GENERATED)
        item = {**entry, "meaning": "long things"}
        change = suggestion(11, "change", "counters", "entry", "hon", "hon", item, editable=["meaning"],
                            title="本 (ほん)")
        report = rx.apply_batch(batch([change]), d, TODAY)
        self.assertNotIn("review", entry)
        self.assertEqual([line.text for line in report.stamps_removed], ["本 (ほん): changed, needs a new review"])
        self.assertEqual(ud.check_reviews(d["counters"]["counters"], ud.COUNTER_GENERATED), [])


class SummaryTests(unittest.TestCase):
    def test_summary_has_no_email(self):
        d = docs()
        item = {"id": "ex1abc", "jp": "傘を三本ください。", "en": "Changed."}
        named = suggestion(12, "change", "counters", "example", "ex1abc", "hon", item, editable=["en"],
                           title="傘を三本ください。", credit={"role": "teacher", "name": "Sato"})
        anonymous = suggestion(13, "note", "words", "entry", "noun:いぬ", "noun:いぬ", title="いぬ (犬)",
                               comment="Check the kanji.")
        md = rx.summary_markdown(rx.apply_batch(batch([named, anonymous]), d, TODAY))
        self.assertNotIn("@", md)
        self.assertIn("傘を三本ください。", md)
        self.assertIn("Sato", md)
        self.assertIn("a native speaker", md)
        self.assertIn("Check the kanji.", md)
        self.assertIn("Site suggestion ids: 12, 13.", md)
        self.assertNotIn("#", md.replace("### ", "").replace("## ", ""))


KANJI = set("食犬傘")


def course_doc(courses=(), withdrawn=()):
    return {"version": "1.0.0", "description": "Courses.", "courses": list(courses), "withdrawn": list(withdrawn)}


def course_course(id="ab3k9x", title="Food", items=None, **extra):
    """A course as the site exports it (`approved_json`): no revision, since or author."""
    course = {"id": id, "title": title, "summary": "Eating", "levels": ["N5"], "copied_from": None,
              "follows": None,
              "lessons": [{"id": "q7w2ze", "title": "Eat", "goal": "Order a meal", "note": None,
                           "textbook_lesson": None,
                           "items": items or [{"kind": "verb", "id": "たべる"}]}]}
    course.update(extra)
    return course


def exported(course, role="teacher", name="Aiko S.", approved_at="2026-11-05T12:00:00Z"):
    credit = {"role": role}
    if name:
        credit["name"] = name
    return {"course": course, "credit": credit, "approved_at": approved_at, "exported_at": None}


def courses_batch(*courses, withdrawn=()):
    return {"files": {}, "suggestions": [], "stamps": [], "courses": list(courses),
            "withdrawn_courses": list(withdrawn)}


def published_course(**extra):
    course = {"id": "ab3k9x", "revision": 2, "since": "2026-10-01", "title": "Food", "summary": "Eating",
              "levels": ["N5"], "author": {"name": "Aiko S.", "role": "teacher"}, "copied_from": None,
              "follows": None,
              "lessons": [{"id": "q7w2ze", "title": "Eat", "goal": "Order a meal", "note": None,
                           "textbook_lesson": None, "items": [{"kind": "verb", "id": "たべる"}]}]}
    course.update(extra)
    return course


def apply_courses(b, published=None, d=None, kanji=KANJI):
    return rx.apply_courses(b, d or docs(), published, TODAY, kanji)


def texts(lines):
    return [line.text for line in lines]


class CourseTests(unittest.TestCase):
    def test_a_new_course_gets_revision_1_and_todays_since(self):
        doc, lines = apply_courses(courses_batch(exported(course_course())), course_doc())
        (course,) = doc["courses"]
        self.assertEqual((course["revision"], course["since"]), (1, TODAY))
        self.assertEqual(course["author"], {"name": "Aiko S.", "role": "teacher"})
        self.assertEqual(list(course), ["id", "revision", "since", "title", "summary", "levels", "author",
                                        "copied_from", "follows", "lessons"])
        self.assertEqual([line.mark for line in lines if line.mark], ["ab3k9x"])
        self.assertEqual(ud.check_courses(doc, docs(), None, None), [])

    def test_the_author_has_no_name_when_the_credit_has_none(self):
        doc, _ = apply_courses(courses_batch(exported(course_course(), role="native", name=None)), course_doc())
        self.assertEqual(doc["courses"][0]["author"], {"role": "native"})

    def test_an_unchanged_course_keeps_its_revision_and_since(self):
        published = course_doc([published_course()])
        doc, lines = apply_courses(courses_batch(exported(course_course())), published)
        self.assertEqual(doc["courses"], published["courses"])
        self.assertTrue(any("unchanged" in text for text in texts(lines)), texts(lines))

    def test_a_changed_course_goes_up_one_and_keeps_since(self):
        published = course_doc([published_course()])
        doc, lines = apply_courses(courses_batch(exported(course_course(title="Food and drink"))), published)
        course = doc["courses"][0]
        self.assertEqual((course["revision"], course["since"], course["title"]), (3, "2026-10-01", "Food and drink"))
        self.assertTrue(any("revision 3" in text for text in texts(lines)), texts(lines))
        self.assertEqual(published["courses"][0]["revision"], 2)

    def test_a_changed_credit_counts_as_a_change(self):
        published = course_doc([published_course()])
        doc, _ = apply_courses(courses_batch(exported(course_course(), name=None)), published)
        self.assertEqual(doc["courses"][0]["revision"], 3)
        self.assertEqual(doc["courses"][0]["author"], {"role": "teacher"})

    def test_levels_are_recomputed_from_the_data(self):
        d = docs()
        d["verbs"]["verbs"][0]["jlpt"] = "N3"
        d["grammar"]["grammar"][0]["jlpt"] = "N4"
        items = [{"kind": "grammar", "id": "n-desu"}, {"kind": "verb", "id": "たべる"},
                 {"kind": "example", "id": "ex1abc", "in": "counters"}]
        stale = course_course(items=items, levels=["N1"])
        doc, _ = apply_courses(courses_batch(exported(stale)), course_doc(), d)
        self.assertEqual(doc["courses"][0]["levels"], ["N5", "N4", "N3"])

    def test_a_level_change_raises_the_revision(self):
        published = course_doc([published_course()])
        d = docs()
        d["verbs"]["verbs"][0]["jlpt"] = "N4"
        doc, _ = apply_courses(courses_batch(exported(course_course())), published, d)
        self.assertEqual((doc["courses"][0]["levels"], doc["courses"][0]["revision"]), (["N4"], 3))

    def test_course_with_missing_item_is_skipped(self):
        d = docs()
        gone = course_course(items=[{"kind": "verb", "id": "のむ"}])
        doc, lines = apply_courses(courses_batch(exported(gone)), course_doc(), d)
        self.assertEqual(doc["courses"], [])
        (line,) = [l for l in lines if l.section == "Skipped"]
        self.assertIn("ab3k9x", line.text)
        self.assertIn("のむ", line.text)
        self.assertEqual([l.mark for l in lines if l.mark], [])

    def test_an_item_removed_by_the_batch_skips_the_course(self):
        d = docs()
        rx.apply_batch(batch([suggestion(1, "delete", "verbs", "entry", "たべる", "たべる")]), d, TODAY)
        doc, lines = apply_courses(courses_batch(exported(course_course())), course_doc(), d)
        self.assertEqual(doc["courses"], [])
        self.assertTrue(any(l.section == "Skipped" for l in lines))

    def test_a_skipped_course_that_was_published_stays_as_published(self):
        published = course_doc([published_course()])
        gone = course_course(title="Changed", items=[{"kind": "verb", "id": "のむ"}])
        doc, lines = apply_courses(courses_batch(exported(gone)), published)
        self.assertEqual(doc["courses"], published["courses"])
        self.assertTrue(any(l.section == "Skipped" for l in lines))
        self.assertEqual([l.mark for l in lines if l.mark], [])

    def test_a_credit_name_needs_no_stroke_data(self):
        origin = {"title": "Food", "author": {"role": "teacher", "name": "翔"}}
        c = course_course(copied_from=origin)
        kanji = rx.build_kanji.kanji_in([json.dumps(course_course(), ensure_ascii=False)])
        doc, _ = apply_courses(courses_batch(exported(c, name="伊藤")), course_doc(), kanji=kanji)
        self.assertEqual("伊藤", doc["courses"][0]["author"]["name"])

    def test_a_kanji_outside_kanji_json_is_skipped(self):
        c = course_course(title="傘の話")
        doc, lines = apply_courses(courses_batch(exported(c)), course_doc(), kanji={"食"})
        self.assertEqual(doc["courses"], [])
        (line,) = [l for l in lines if l.section == "Skipped"]
        self.assertIn("傘", line.text)
        self.assertIn("話", line.text)

    def test_other_problems_skip_too(self):
        bad = course_course(follows={"book": "nope-1"})
        doc, lines = apply_courses(courses_batch(exported(bad)), course_doc())
        self.assertEqual(doc["courses"], [])
        self.assertIn("nope-1", [l for l in lines if l.section == "Skipped"][0].text)

    def test_a_textbook_course_is_checked_against_the_books(self):
        d = docs()
        d["grammar"]["books"] = [{"id": "genki-1", "lessons": 12}]
        ok = course_course(follows={"book": "genki-1"})
        ok["lessons"][0]["textbook_lesson"] = 3
        out_of_range = course_course(id="zz9zz9", follows={"book": "genki-1"})
        out_of_range["lessons"][0]["textbook_lesson"] = 40
        doc, lines = apply_courses(courses_batch(exported(ok), exported(out_of_range)), course_doc(), d)
        self.assertEqual([c["id"] for c in doc["courses"]], ["ab3k9x"])
        self.assertEqual(len([l for l in lines if l.section == "Skipped"]), 1)

    def test_withdrawn_is_published_plus_site_withdrawals_the_file_had(self):
        published = course_doc([published_course(), published_course(id="keep00")], ["old000"])
        doc, lines = apply_courses(courses_batch(withdrawn=["ab3k9x", "never0", "old000"]), published)
        self.assertEqual(doc["withdrawn"], ["old000", "ab3k9x"])
        self.assertEqual([c["id"] for c in doc["courses"]], ["keep00"])
        self.assertEqual([l.mark for l in lines if l.mark], ["ab3k9x"])
        self.assertTrue(any(l.section == "Withdrawn" for l in lines))
        self.assertEqual(ud.check_courses(doc, docs(), None, published), [])

    def test_a_withdrawn_id_that_was_never_published_is_not_added(self):
        doc, lines = apply_courses(courses_batch(withdrawn=["never0"]), course_doc())
        self.assertEqual(doc["withdrawn"], [])
        self.assertEqual([l.mark for l in lines if l.mark], [])

    def test_a_course_in_the_batch_and_withdrawn_stays_withdrawn(self):
        published = course_doc([published_course()])
        doc, _ = apply_courses(courses_batch(exported(course_course()), withdrawn=["ab3k9x"]), published)
        self.assertEqual((doc["courses"], doc["withdrawn"]), ([], ["ab3k9x"]))

    def test_order_is_kept_and_new_courses_are_appended_by_approval(self):
        published = course_doc([published_course(id="bbbbbb"), published_course(id="aaaaaa")])
        b = courses_batch(exported(course_course(id="eeeeee"), approved_at="2026-11-06T00:00:00Z"),
                          exported(course_course(id="dddddd"), approved_at="2026-11-07T00:00:00Z"),
                          exported(course_course(id="cccccc"), approved_at="2026-11-06T00:00:00Z"),
                          exported(course_course(id="aaaaaa", title="Renamed"), approved_at="2026-11-01T00:00:00Z"))
        doc, _ = apply_courses(b, published)
        self.assertEqual([c["id"] for c in doc["courses"]], ["bbbbbb", "aaaaaa", "cccccc", "eeeeee", "dddddd"])

    def test_strings_are_nfc(self):
        c = course_course(title="\u30ab\u3099\u30a4\u30c8\u3099", summary="e\u0301")  # ガイド, é decomposed
        doc, _ = apply_courses(courses_batch(exported(c, name="Zo\u0308e")), course_doc())
        course = doc["courses"][0]
        self.assertEqual(course["title"], "\u30ac\u30a4\u30c9")
        self.assertEqual(course["summary"], "\u00e9")
        self.assertEqual(course["author"]["name"], "Z\u00f6e")

    def test_it_does_no_io_and_leaves_its_inputs_alone(self):
        published = course_doc([published_course()])
        before = copy.deepcopy(published)
        b = courses_batch(exported(course_course(title="Food and drink")))
        before_batch = copy.deepcopy(b)
        apply_courses(b, published)
        self.assertEqual((published, b), (before, before_batch))

    def test_a_batch_without_course_parts_leaves_the_file_as_it_was(self):
        published = course_doc([published_course()], ["old000"])
        doc, lines = rx.apply_courses({"files": {}, "suggestions": [], "stamps": []}, docs(), published, TODAY, KANJI)
        self.assertEqual(doc, published)
        self.assertEqual(lines, [])

    def test_an_empty_published_file_fills_and_passes_the_checks(self):
        doc, _ = apply_courses(courses_batch(exported(course_course())), course_doc())
        self.assertEqual(ud.check_courses(doc, docs(), None, course_doc()), [])
        self.assertEqual(ud.schema_problems("courses", doc), [])

    def test_a_missing_published_file_counts_as_empty(self):
        doc, _ = apply_courses(courses_batch(exported(course_course())), None)
        self.assertEqual(doc["courses"][0]["revision"], 1)
        self.assertEqual(doc["version"], "1.0.0")

    def test_the_summary_has_a_courses_section_and_course_ids_in_its_last_line(self):
        d = docs()
        report = rx.apply_batch(batch([suggestion(7, "note", "verbs", "entry", "たべる", "たべる", comment="hm")]),
                                d, TODAY)
        doc, lines = apply_courses(courses_batch(exported(course_course()),
                                                 exported(course_course(id="zzzzzz", items=[{"kind": "verb", "id": "x"}]))),
                                   course_doc(), d)
        report.courses = lines
        md = rx.summary_markdown(report)
        self.assertIn("### Courses", md)
        self.assertIn("Food (ab3k9x)", md)
        self.assertIn("zzzzzz", md)
        self.assertEqual(md.rstrip("\n").splitlines()[-1],
                         "Site suggestion ids: 7. Stamp ids: none. Course ids: ab3k9x.")

    def test_course_ids_say_none_without_courses(self):
        md = rx.summary_markdown(rx.apply_batch(batch([]), docs(), TODAY))
        self.assertEqual(md.rstrip("\n").splitlines()[-1], "Site suggestion ids: none. Stamp ids: none. Course ids: none.")

    def test_copied_from_is_rebuilt_in_the_specs_key_order(self):
        origin = {"author": {"role": "native", "name": "Yumi"}, "title": "Original"}
        doc, _ = apply_courses(courses_batch(exported(course_course(copied_from=origin))), course_doc())
        copied = doc["courses"][0]["copied_from"]
        self.assertEqual(list(copied), ["title", "author"])
        self.assertEqual(list(copied["author"]), ["name", "role"])

    def test_a_published_course_the_site_no_longer_lists_is_reported_and_kept(self):
        published = course_doc([published_course(), published_course(id="keep00", title="Kept")])
        b = courses_batch(exported(course_course(id="keep00", title="Kept")))
        doc, lines = apply_courses(b, published)
        self.assertEqual([c["id"] for c in doc["courses"]], ["ab3k9x", "keep00"])
        self.assertEqual(doc["withdrawn"], [])
        (line,) = [l for l in lines if "no longer lists" in l.text]
        self.assertIn("Food (ab3k9x) is published but the site no longer lists it; withdraw it on the site or "
                      "check what happened", line.text)
        self.assertEqual(line.mark, "")

    def test_the_unlisted_report_needs_the_courses_key_but_not_any_course(self):
        published = course_doc([published_course()])
        _, lines = apply_courses(courses_batch(), published)
        self.assertEqual(len([l for l in lines if "no longer lists" in l.text]), 1)
        _, lines = rx.apply_courses({"files": {}, "suggestions": [], "stamps": []}, docs(), published, TODAY, KANJI)
        self.assertEqual(lines, [])

    def test_a_listed_withdrawal_is_not_reported_as_unlisted(self):
        _, lines = apply_courses(courses_batch(withdrawn=["ab3k9x", "never0"]), course_doc([published_course()]))
        self.assertFalse(any("no longer lists" in l.text for l in lines))

    def test_a_course_the_site_sends_but_the_file_lists_as_withdrawn_is_reported(self):
        published = course_doc([], ["ab3k9x"])
        doc, lines = apply_courses(courses_batch(exported(course_course())), published)
        self.assertEqual((doc["courses"], doc["withdrawn"]), ([], ["ab3k9x"]))
        (line,) = [l for l in lines if "withdrawn" in l.text]
        self.assertIn("Food (ab3k9x)", line.text)
        self.assertEqual(line.mark, "")


def used_by_course(item, **extra):
    return course_doc([published_course(lessons=[{"id": "q7w2ze", "title": "Eat", "goal": "Order a meal",
                                                  "note": None, "textbook_lesson": None, "items": [item]}],
                                        **extra)])


class HeldDeletionTests(unittest.TestCase):
    """A deletion of something a published course uses waits: the course has to be approved without it."""

    def delete_entry(self, id=9):
        return suggestion(id, "delete", "verbs", "entry", "たべる", "たべる")

    def delete_example(self, id=9):
        return suggestion(id, "delete", "verbs", "example", "ex3abc", "たべる")

    def run_batch(self, suggestions, published, **extra):
        d = docs()
        b = {**batch(suggestions), "courses": [], "withdrawn_courses": [], **extra}
        return d, rx.apply_batch(b, d, TODAY, published)

    def held(self, d, report):
        self.assertEqual(report.suggestion_ids, [])
        line = next(l for l in report.skipped if "suggestion 9" in l.text)
        self.assertIn("used by the course \u201cFood\u201d; approve the course without it first", line.text)
        return line

    def test_a_part_a_course_uses_is_held(self):
        d, report = self.run_batch([self.delete_example()], used_by_course(
            {"kind": "example", "in": "verbs", "id": "ex3abc"}))
        self.held(d, report)
        self.assertEqual(len(d["verbs"]["verbs"][0]["examples"]), 1)

    def test_an_entry_a_course_uses_is_held(self):
        d, report = self.run_batch([self.delete_entry()], used_by_course({"kind": "verb", "id": "たべる"}))
        self.held(d, report)
        self.assertEqual(len(d["verbs"]["verbs"]), 1)

    def test_an_entry_whose_example_is_used_is_held(self):
        d, report = self.run_batch([self.delete_entry()], used_by_course(
            {"kind": "example", "in": "verbs", "id": "ex3abc"}))
        self.held(d, report)

    def test_a_part_that_holds_a_used_example_is_held(self):
        d = docs()
        usage = suggestion(9, "delete", "grammar", "usage", "us1abc", "n-desu")
        published = used_by_course({"kind": "example", "in": "grammar", "id": "ex2abc"})
        report = rx.apply_batch({**batch([usage]), "courses": []}, d, TODAY, published)
        self.held(d, report)
        self.assertEqual(len(d["grammar"]["grammar"][0]["usages"]), 1)

    def test_other_deletions_in_the_batch_still_go_through(self):
        free = suggestion(10, "delete", "words", "entry", "noun:いぬ", "noun:いぬ")
        d, report = self.run_batch([self.delete_entry(), free], used_by_course({"kind": "verb", "id": "たべる"}))
        self.assertEqual(report.suggestion_ids, [10])
        self.assertEqual(d["words"]["words"], [])

    def test_a_course_withdrawn_in_this_batch_no_longer_holds_it(self):
        d, report = self.run_batch([self.delete_entry()], used_by_course({"kind": "verb", "id": "たべる"}),
                                   withdrawn_courses=["ab3k9x"])
        self.assertEqual((report.suggestion_ids, d["verbs"]["verbs"]), ([9], []))

    def test_a_new_snapshot_without_the_item_no_longer_holds_it(self):
        snapshot = course_course(items=[{"kind": "word", "id": "noun:いぬ"}])
        d, report = self.run_batch([self.delete_entry()], used_by_course({"kind": "verb", "id": "たべる"}),
                                   courses=[exported(snapshot)])
        self.assertEqual((report.suggestion_ids, d["verbs"]["verbs"]), ([9], []))

    def test_a_new_snapshot_that_still_uses_the_item_holds_it(self):
        snapshot = course_course(items=[{"kind": "verb", "id": "たべる"}])
        d, report = self.run_batch([self.delete_entry()], used_by_course({"kind": "word", "id": "noun:いぬ"}),
                                   courses=[exported(snapshot)])
        self.held(d, report)

    def test_without_published_courses_nothing_is_held(self):
        d = docs()
        report = rx.apply_batch(batch([self.delete_entry()]), d, TODAY)
        self.assertEqual((report.suggestion_ids, d["verbs"]["verbs"]), ([9], []))


if __name__ == "__main__":
    unittest.main()


def stamped_verb_docs():
    """docs() with a second example and a collocation on たべる, and stamps on the verb and both examples."""
    d = docs()
    verb = d["verbs"]["verbs"][0]
    verb["examples"].append({"id": "ex4abc", "form": "te", "jp": "食べて。", "en": "Eat."})
    verb["collocations"] = [{"id": "co1abc", "jp": "ご飯を食べる", "en": "eat a meal"}]
    verb["review"] = mr.stamp(verb, "teacher", "2026-11-01", ud.VERB_GENERATED)
    for example in verb["examples"]:
        example["review"] = mr.stamp(example, "teacher", "2026-11-01")
    return d


def part_stamp(id, dataset, kind, item, entry_id, generated=(), title=None):
    return {"id": id, "dataset": dataset, "kind": kind, "item_id": item.get("id") or entry_id, "entry_id": entry_id,
            "item_title": title or item.get("id") or entry_id, "content_hash": ud.review_hash(item, generated),
            "by": "native", "name": None, "reviewer_name": "Aiko", "created_at": "2026-11-06T10:00:00Z"}


class VerbWordExampleStampTests(unittest.TestCase):
    def test_writes_a_verb_stamp_and_an_example_stamp(self):
        d = docs()
        verb = d["verbs"]["verbs"][0]
        example = verb["examples"][0]
        report = rx.apply_batch(batch(stamps=[part_stamp(7, "verbs", "entry", verb, "たべる", ud.VERB_GENERATED),
                                              part_stamp(8, "verbs", "example", example, "たべる")]), d, TODAY)
        self.assertEqual(report.stamp_ids, [7, 8])
        self.assertEqual(ud.check_reviews([verb], ud.VERB_GENERATED, key=ud.verb_id), [])
        self.assertEqual(ud.check_reviews([example]), [])
        self.assertEqual(example["review"]["on"], TODAY)

    def test_writes_a_word_stamp(self):
        d = docs()
        word = d["words"]["words"][0]
        report = rx.apply_batch(batch(stamps=[part_stamp(9, "words", "entry", word, "noun:いぬ",
                                                         ud.WORD_GENERATED)]), d, TODAY)
        self.assertEqual(report.stamp_ids, [9])
        self.assertEqual(ud.check_reviews([word], ud.WORD_GENERATED, key=ud.word_id), [])

    def test_example_change_removes_only_its_stamp(self):
        d = stamped_verb_docs()
        verb = d["verbs"]["verbs"][0]
        a, b = verb["examples"]
        old_verb, old_b = dict(verb["review"]), dict(b["review"])
        request = part_stamp(10, "verbs", "example", a, "たべる")
        change = suggestion(3, "change", "verbs", "example", "ex3abc", "たべる",
                            {**{k: v for k, v in a.items() if k != "review"}, "en": "After eating, I sleep."},
                            editable=["jp", "en"], title="食べてから寝ます。")
        report = rx.apply_batch(batch([change], [request]), d, TODAY)
        self.assertNotIn("review", a)
        self.assertEqual([l.text for l in report.stamps_removed], ["食べてから寝ます。: changed, needs a new review"])
        self.assertTrue(any("this batch also changes it" in l.text for l in report.skipped))
        self.assertEqual(report.stamp_ids, [])
        self.assertEqual(verb["review"], old_verb)
        self.assertEqual(b["review"], old_b)

    def test_a_collocation_change_makes_the_verb_stamp_go(self):
        d = stamped_verb_docs()
        verb = d["verbs"]["verbs"][0]
        change = suggestion(4, "change", "verbs", "collocation", "co1abc", "たべる",
                            {"id": "co1abc", "jp": "ご飯を食べる", "en": "have a meal"}, editable=["en"])
        report = rx.apply_batch(batch([change]), d, TODAY)
        self.assertNotIn("review", verb)
        self.assertEqual(len(report.stamps_removed), 1)
        self.assertTrue(all("review" in ex for ex in verb["examples"]))

    def test_a_meaning_change_skips_a_requested_verb_stamp_but_not_an_example_stamp(self):
        d = docs()
        verb = d["verbs"]["verbs"][0]
        example = verb["examples"][0]
        stamps = [part_stamp(11, "verbs", "entry", verb, "たべる", ud.VERB_GENERATED),
                  part_stamp(12, "verbs", "example", example, "たべる")]
        change = suggestion(5, "change", "verbs", "entry", "たべる", "たべる",
                            {**verb, "meaning": "to eat (a meal)"}, editable=["meaning"])
        report = rx.apply_batch(batch([change], stamps), d, TODAY)
        self.assertEqual(report.stamp_ids, [12])
        self.assertNotIn("review", verb)
        self.assertEqual(ud.check_reviews([example]), [])

    def test_a_grammar_example_stamp_is_refused(self):
        d = docs()
        example = d["grammar"]["grammar"][0]["usages"][0]["examples"][0]
        report = rx.apply_batch(batch(stamps=[part_stamp(13, "grammar", "example", example, "n-desu")]), d, TODAY)
        self.assertEqual(report.stamp_ids, [])
        self.assertNotIn("review", example)
        self.assertTrue(any("can't be stamped" in l.text for l in report.skipped))

    def test_an_example_stamp_is_skipped_when_the_batch_removes_its_verb(self):
        d = docs()
        verb = d["verbs"]["verbs"][0]
        request = part_stamp(14, "verbs", "example", verb["examples"][0], "たべる")
        removal = suggestion(6, "delete", "verbs", "entry", "たべる", "たべる", title="たべる")
        report = rx.apply_batch(batch([removal], [request]), d, TODAY)
        self.assertEqual(d["verbs"]["verbs"], [])
        self.assertEqual(report.stamp_ids, [])
        self.assertTrue(any("this batch removes its verb" in l.text for l in report.skipped), report.skipped)
