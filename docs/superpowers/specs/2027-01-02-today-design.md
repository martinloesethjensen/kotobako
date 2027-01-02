# Today

One short plan a day at the top of the Verbs tab (#116): what is due, one new lesson, and the verb and counter
of the day.

## The card (`TodayCard`)

- **Reviews**: how many are due, by deck, and *Start*. Start runs the first deck with something due: verb
  forms, then counters, connections and kanji. Each is a round in that quiz's own screen, no longer than the
  usual number of questions (kanji: all that are due). Back at the card, Start runs the next.
- **New** (`TodayLesson.pick`): My course's next lesson. Without a course, or with all of it done, the first
  lesson at the visible levels not opened from here before, easiest level first. The lesson opened today stays
  on the card until midnight.
- **Verb and counter of the day**: the verb is the one the reminder shows.
- **Done for today**: nothing due and the lesson opened. The reviews and lesson give way to one line with when
  the next reviews come. Nothing is said about a day that isn't finished.
- Hidden while searching or filtering, and with *Show Today* off in the tab's More menu.

## One queue

`ReviewQueue` is everything due over all decks at the visible levels. The decks `counters` and `connections`
work as `verbs` does (`2027-01-02-verb-reviews-design.md`): what is missed in any counter or connection quiz
joins, and comes back after 1, 3, 7, 14, 30, 90 and 180 days.

| Deck | Subject |
|---|---|
| `counters` | `<question kind>/<counter id>/<form id>`, as in quiz history |
| `connections` | `<form id>/<word id>`, as in quiz history |

A question is built again from its card, with new wrong choices. One that the data can no longer make isn't
counted. *Reset quiz history* clears the three quiz decks.

Particles, verb pairs, Spot the mistake and giving quizzes aren't scheduled. Word Bank cards can join when the
Word Bank has flashcards.

## Streaks

One missed day in any seven is a rest day: it doesn't count towards the streak and doesn't break it
(`QuizProgress`). A second one within seven days does.

## Reminder and links

The Review reminder counts what is due in the three quiz decks and opens `kotobako://today`; kanji keep their
own reminder. The link starts the first deck with something due, or shows the card. `kotobako://practice/counters`
and `practice/connections` start that deck. All are cross-platform links. The verb widget still counts verb
forms only, as it loads nothing but verbs.
