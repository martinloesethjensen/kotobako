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

    public init(entry: KanjiEntry, verbs: [Verb], counters: [Counter]) {
        self.entry = entry
        let uses = KanjiUses(of: entry.character, verbs: verbs, counters: counters)
        let dictionaryForms = Set(uses.verbs.map(\.dict))
        let isVerb = { (reading: String) in dictionaryForms.contains(KanjiReading.plain(reading)) }
        kun = entry.kun.filter(isVerb) + entry.kun.filter { !isVerb($0) }
        // The verb the first reading belongs to, so the two match.
        let first = kun.first.map(KanjiReading.plain)
        if let verb = uses.verbs.first(where: { $0.dict == first }) ?? uses.verbs.first {
            word = Word(units: verb.dictionaryUnits, text: verb.kanji ?? verb.dict, meaning: verb.meaning)
        } else if let thing = uses.things.first?.thing {
            word = Word(units: [TextUnit(text: thing.word, reading: thing.kana)], text: thing.word, meaning: thing.meaning)
        } else {
            word = nil
        }
    }
}
