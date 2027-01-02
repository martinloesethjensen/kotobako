# Kanji practice

Learn a few kanji at a time by typing their meaning and reading, then review them at growing intervals. Only
kanji the learner picks: there are no levels, radicals or mnemonics.

## Where

- Search tab, before typing: "Practise kanji" under the kanji list's card, with what waits there.
- The kanji list's pencil button, and its *Practising* filter.
- A kanji's page: "Practise this kanji", or its stage, next review and *Stop*.

The practice page shows the reviews ready now, up to three favourites to learn next, and how many kanji are
at each stage.

## Schedule (`VerbKit/Reviews`)

A `ReviewCard` has a deck, a subject, a step and a due date. The schedule knows nothing about kanji: verb
forms are a second `ReviewDeck` (`2027-01-02-verb-reviews-design.md`), and the other quizzes (#116) can add theirs.

| Step | 0 | 1 | 2 | 3 | 4 | 5 | 6 |
|---|---|---|---|---|---|---|---|
| Days until the next review | 1 | 3 | 7 | 14 | 30 | 90 | 180 |
| Stage | New | Learning | Learning | Getting there | Getting there | Known | Known |

- Learned: step 0, due the next day.
- Passed: one step up.
- Missed: two steps back, and due the next day whatever the step.
- Due dates are starts of days, so a day's reviews are all ready in the morning.
- A card that isn't due can't be reviewed; practising it early changes nothing. A due card can also be
  reviewed on its own from the kanji's page (*Review now*).

Cards are `ReviewCardEntity` rows in `VerbKit.sqlite`, beside quiz history. *Reset quiz history* leaves them;
*Stop* on a kanji's page deletes one. They are not in Word Bank backups.

## A round (`KanjiPracticeModel`)

- One card per kanji, two questions: meaning and reading. The kanji passes when both are right the first time.
- Kanji are asked in groups of five, shuffled inside a group, so leaving early leaves few half done.
- A missed question comes back after three others until it is answered.
- The card is updated as soon as the kanji is settled: at its first miss, or when both answers were right.
  Leaving a round keeps what is settled; a half-asked kanji stays due.
- *Learn* shows each new kanji first and adds it whatever the answers were.
- *Practise missed* on the results changes no card.
- The intro and reading feedback show the first four on and kun readings, those an app verb uses first, with
  *Show all readings*. The kanji page always lists them all. Every reading is accepted as an answer.
- The first answer to each question goes into quiz history as a `.kanji` attempt (`formID` `meaning` or
  `reading`), so kanji practice counts for the streak.

## Judging an answer (`KanjiAnswerChecker`)

- **Reading**: any on or kun reading, in kana or romaji. The kana shows beside romaji while
  it is typed, and replaces it once checked; writing it into the field while typing lost letters. A kun reading counts with or
  without its okurigana (たべる, た). づ/ず and ぢ/じ are the same, as romaji doesn't tell them apart.
- **Meaning**: any of the kanji's meanings, without "to" or an article. One wrong letter is forgiven from five
  letters, two from nine, unless what was typed is another kanji's meaning ("light" for "right").
- Text that can't be an answer (English or half-typed romaji for a reading; a reading for a meaning) gets a
  hint, not a miss.
- *Count as right* overrules a missed meaning, as the data lists at most three.
- A wrong reading that belongs to another kanji the learner practises names that kanji.

## Reminder

Settings › Reminders has a **Kanji reviews** switch, off by default, at 08:00 unless changed. It is scheduled
like the other study reminders (`StudyReminderPlan`; `2026-11-25-study-reminders-design.md`):

- One on each of the next 14 days on which at least one practised kanji is due by then: "6 kanji to review".
  The count is that day's, so it grows while nothing is reviewed.
- It ignores the quiz history, and Review and Streak keeper ignore it. Each has its own switch.
- Rescheduled as the others are, and whenever a kanji's due date changes.
- A tap opens the practice page through `kotobako://practice/kanji`, a cross-platform link. The path is the
  deck's raw value; an unknown deck is not a link.

## Not yet

A widget that counts due kanji (#29; `2026-12-28-kanji-widget-design.md` shows one kanji a day), decks for the other quizzes, and syncing between devices.
