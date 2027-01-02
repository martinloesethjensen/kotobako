# Kanji of the Day widget

A kanji with its meaning and readings on the Home and Lock Screen, to learn from a glance.

## Sizes

| Family | Shows |
|---|---|
| Small | Caption, the kanji, its meanings, its readings on one line |
| Medium | The small one, with Kun and On rows and an app word written with the kanji (食べる, to eat) |
| Lock Screen, rectangular | The kanji, up to two meanings, a line of kun and one of on readings |
| Lock Screen, circular | The kanji |
| Lock Screen, inline | 食 eat · たべる (no brackets: inline text sets a gap before them) |

A line shows as many whole readings as fit. The medium one stops growing at the XL text size, as its height is fixed.

macOS has the small and medium ones. It follows the app's theme, and Tinted and Clear, like the other widgets.
A tap opens the kanji's page through `kotobako://kanji/<character>` (one percent-encoded kanji; anything else is
not a link), a cross-platform link.

## Which kanji (`KanjiPick`, `DailyPick`)

Two settings when editing the widget:

- **Kanji**: *My kanji* (the default: favourites and those in practice) or *All kanji in Kotobako*. Without any
  of their own, a learner sees the app's.
- **New kanji**: *Every day* (the default) or *Every 3 hours*.

It goes through the pool in school order, one step per day or part of a day, so every kanji gets its turn and all
widgets with the same settings show the same one. Changing the favourites changes the pool, and so maybe the kanji.

## Readings (`KanjiFact`)

KANJIDIC2 doesn't say which readings are common. The one that is an app verb comes first, so 食 leads with
た(べる), and that verb is the example word. A kanji without a verb takes a counted word, then an adjective or noun from the word list
(上手), or shows none; the medium widget then gives the readings two lines each.

## Data

The extension reads the app's store and never writes it. `kanji.json` is 2.4 MB, nearly all strokes, so the widget
decodes it without them. Measured in the simulator (Debug, 2026-12-28): a peak of 19–20 MB, and 25–27 MB after
several updates with five widgets placed. The limit is about 30 MB, so measure on an iPhone before adding data to it. The app reloads the widgets when favourites or the kanji in practice change, and after a sync.
