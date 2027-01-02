# Verb reviews

Verb forms the learner misses in the verb quiz come back at growing intervals until they stick (#39). Same
schedule as kanji practice (`2026-12-24-kanji-practice-design.md`): 1, 3, 7, 14, 30, 90 and 180 days.

## What is reviewed

A card is one form of one verb (`ReviewDeck.verbs`, subject `<form id>/<verb id>`). Cards come from the
answers to every verb quiz, whatever its topic and wherever it was started (`ReviewStore.record`):

| Answer | No card yet | Card due | Card not due |
|---|---|---|---|
| Right | nothing | one step up | nothing |
| Missed or timed out | joins, due the next day | two steps back, due the next day | the same, unless it is due the next day anyway |

- Only missed forms join. A verb has up to 56 forms, and reviewing the ones answered right the first time
  would bury the ones that need it.
- A miss counts even when the card isn't due, as it shows the form is forgotten. Missing it again the same
  day, or getting it right in "Practise missed", changes nothing.
- Quiz history from before this isn't scheduled. Those forms are in Weak spots, and join when missed again.
- A card whose verb or form has gone, or whose verb is at a hidden level, is kept but not counted.
- *Reset quiz history* clears the verb cards, as they come from the quiz. Kanji cards stay.

## Where

- **Quiz button** on the Verbs tab: how many forms are due, in a pill beside the word. The system badge is
  not used: at large text sizes it covers "Quiz".
- **Quiz sheet**: "Reviews due", first, and picked when something is due (not in the quiz of one verb).
  It follows "Favourites only". A quiz takes the usual number of questions, the longest waiting first.
- **Results**: says that the missed forms come back tomorrow.
- **Progress**: how many forms are ready and in review.
- **Review reminder**: on a day with due reviews it counts those and opens them; otherwise weak spots, as before.
- **Verb widget, medium**: "5 forms to review" under the forms, with its own link.

`kotobako://practice/verbs` starts the reviews, or opens the quiz sheet when none are due. It is a
cross-platform link.

## Weak spots

They stay: weak spots are the forms missed lately, to drill at any time; reviews say when to come back.

## Later

Counters and connections use the same rules, and a Today card starts all of them (`2027-01-02-today-design.md`).
