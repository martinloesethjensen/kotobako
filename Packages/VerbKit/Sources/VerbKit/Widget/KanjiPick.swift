import Foundation

/// Which kanji the kanji widget shows. Pure so it can be tested without WidgetKit.
public enum KanjiPick {
    /// The kanji to go through, in the order of `entries`: the learner's own (favourites and those in
    /// practice), or with `onlyMine` off or none of their own yet, the ones the app uses. Never empty while
    /// there is data.
    public static func pool(
        entries: [KanjiEntry], mine: Set<Character>, appKanji: Set<Character>, onlyMine: Bool
    ) -> [KanjiEntry] {
        if onlyMine {
            let own = entries.filter { mine.contains($0.character) }
            if !own.isEmpty { return own }
        }
        let used = entries.filter { appKanji.contains($0.character) }
        return used.isEmpty ? entries : used
    }
}

/// A kanji with what fits on a widget: its readings, the one in the example word first, and that word.
public struct KanjiFact: Equatable, Sendable {
    public struct Word: Equatable, Sendable {
        public let units: [TextUnit]
        /// As written, 食べる.
        public let text: String
        public let meaning: String
    }

    public let entry: KanjiEntry
    /// Kun readings in KANJIDIC2 notation. The data doesn't say which are common, so one that is an app verb
    /// (た.べる) comes before the rest (く.う).
    public let kun: [String]
    public let word: Word?

    /// `words` (adjectives and nouns) give the example word when no verb or counter has the kanji.
    public init(entry: KanjiEntry, verbs: [Verb], counters: [Counter], words: [VerbKit.Word] = []) {
        self.entry = entry
        let uses = KanjiUses(of: entry.character, verbs: verbs, counters: counters)
        kun = KanjiReading.appVerbsFirst(entry.kun, verbs: uses.verbs)
        // The verb the first reading belongs to, so the two match.
        let first = kun.first.map(KanjiReading.plain)
        if let verb = uses.verbs.first(where: { $0.dict == first }) ?? uses.verbs.first {
            word = Word(units: verb.dictionaryUnits, text: verb.kanji ?? verb.dict, meaning: verb.meaning)
        } else if let thing = uses.things.first?.thing {
            word = Word(units: [TextUnit(text: thing.word, reading: thing.kana)], text: thing.word, meaning: thing.meaning)
        } else if let other = words.first(where: { $0.kanji?.contains(entry.character) == true }) {
            let written = other.kanji ?? other.dict
            word = Word(units: Self.units(written: written, kana: other.dict), text: written, meaning: other.meaning)
        } else {
            word = nil
        }
    }

    /// The reading over the kanji only, not over the kana both spellings end with: 大(おお)きい.
    static func units(written: String, kana: String) -> [TextUnit] {
        let shared = String(zip(written.reversed(), kana.reversed()).prefix { $0 == $1 }.map(\.0).reversed())
        let stem = String(written.dropLast(shared.count))
        guard !stem.isEmpty else { return [TextUnit(text: written)] }
        let reading = TextUnit(text: stem, reading: String(kana.dropLast(shared.count)))
        return shared.isEmpty ? [reading] : [reading, TextUnit(text: shared)]
    }
}
