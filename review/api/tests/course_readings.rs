//! Which kanji the loaded readings leave bare: the matching of the site's `ruby.ts`, in Rust.

use review_api::course_checks::unread_kanji;
use std::collections::BTreeMap;

fn readings(pairs: &[(&str, &str)]) -> BTreeMap<String, String> {
    pairs
        .iter()
        .map(|(k, v)| (k.to_string(), v.to_string()))
        .collect()
}

#[test]
fn plain_text_and_known_kanji_have_nothing_missing() {
    let r = readings(&[("上手", "じょうず"), ("食べる", "たべる")]);
    assert!(unread_kanji("Food and kana だけ", &r).is_empty());
    assert!(unread_kanji("上手", &r).is_empty());
    assert!(unread_kanji("上手に食べる", &r).is_empty());
}

#[test]
fn the_longest_key_wins_and_a_prefix_of_a_run_can_be_read() {
    let r = readings(&[("上", "うえ"), ("手", "て")]);
    assert!(
        unread_kanji("上手", &r).is_empty(),
        "each kanji of the run has its own key"
    );
    let r = readings(&[("上", "うえ")]);
    assert_eq!(
        unread_kanji("上手", &r),
        ["手"],
        "the rest of the run is named"
    );
}

#[test]
fn okurigana_only_select_a_key_when_the_key_ends_the_kanji_run() {
    let r = readings(&[("食べる", "たべる")]);
    assert!(unread_kanji("食べる", &r).is_empty());
    assert_eq!(
        unread_kanji("食事べる", &r),
        ["食事"],
        "a longer run doesn't take the suffix"
    );
    assert_eq!(unread_kanji("食べ", &r), ["食"]);
}

#[test]
fn runs_are_named_once_in_order() {
    let r = readings(&[("三", "さん")]);
    assert_eq!(unread_kanji("鬱と贔屓と三と鬱、贔屓", &r), ["鬱", "贔屓"]);
    assert_eq!(
        unread_kanji("鬱贔 屓", &r),
        ["鬱贔", "屓"],
        "a space ends a run"
    );
}
