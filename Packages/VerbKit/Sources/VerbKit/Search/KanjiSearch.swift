import Foundation

/// A kanji a search found.
public struct KanjiMatch: Equatable, Sendable, Identifiable {
    public let entry: KanjiEntry
    /// The reading that matched, as it is shown (`ショク`, `た(べる)`); nil for a kanji found by itself or its meaning.
    public let reading: String?
    /// Whether the app's own words and sentences use the kanji.
    public let isInApp: Bool

    public var id: Character { entry.character }

    public init(entry: KanjiEntry, reading: String? = nil, isInApp: Bool = false) {
        self.entry = entry
        self.reading = reading
        self.isInApp = isInApp
    }
}

/// Finds kanji by the character, an on or kun reading (kana or romaji) or an English meaning. Readings are
/// normalised once, when the index is built, since a search runs on every pause in typing.
public struct KanjiSearchIndex: Sendable {
    private struct Reading {
        /// As shown: `た(べる)`.
        let display: String
        /// The whole reading in hiragana: `たべる`.
        let whole: String
        /// A kun reading without its okurigana: `た`; the same as `whole` for the others.
        let stem: String
    }

    private struct Item {
        let entry: KanjiEntry
        let readings: [Reading]
        /// Each meaning's words, lowercased.
        let meanings: [[String]]
    }

    /// Best first.
    private enum Rank: Int {
        case exact, prefix
    }

    private let items: [Item]
    private let positions: [Character: Int]

    /// Every kanji in school order: by grade, those without one last, then by code point.
    public let entries: [KanjiEntry]

    public init(entries: some Sequence<KanjiEntry>) {
        // So equally good matches always come in the same order.
        let sorted = Self.schoolOrder(entries)
        self.entries = sorted
        items = sorted.map { entry in
            let on = entry.on.map { Reading(display: $0, whole: JapaneseNormalizer.key($0), stem: JapaneseNormalizer.key($0)) }
            let kun = entry.kun.map { raw in
                let bare = raw.filter { $0 != "-" }
                return Reading(
                    display: KanjiReading.display(raw), whole: bare.filter { $0 != "." },
                    stem: String(bare.prefix { $0 != "." })
                )
            }
            return Item(entry: entry, readings: on + kun, meanings: entry.meanings.map(Self.words))
        }
        positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.entry.character, $0) })
    }

    /// By grade, those without one last, then by code point.
    static func schoolOrder(_ entries: some Sequence<KanjiEntry>) -> [KanjiEntry] {
        entries.sorted { ($0.grade ?? 99, String($0.character)) < ($1.grade ?? 99, String($1.character)) }
    }

    /// The matches, best first: exact ones before those that only start with the query, and in each the
    /// kanji in `appKanji` first. A query with kanji finds just those kanji, in the order written.
    public func search(_ query: String, appKanji: Set<Character> = []) -> [KanjiMatch] {
        let written = KanjiExtraction.kanji(in: [query])
        if !written.isEmpty {
            return written.compactMap { character in
                positions[character].map {
                    KanjiMatch(entry: items[$0].entry, isInApp: appKanji.contains(character))
                }
            }
        }

        let words = Self.queryWords(query)
        let isLatin = query.contains { $0.isASCII && $0.isLetter }
        let byMeaning = isLatin ? items.map { Self.rank(of: words, in: $0.meanings) } : []
        let kana = isLatin
            ? Self.kana(fromRomaji: query, foundInEnglish: byMeaning.contains(.exact))
            : JapaneseNormalizer.key(query).filter { !$0.isWhitespace }

        var found: [(rank: Rank, match: KanjiMatch)] = []
        for (index, item) in items.enumerated() {
            let meaning = isLatin ? byMeaning[index] : nil
            let reading = kana.flatMap { Self.match($0, in: item.readings) }
            guard let rank = [meaning, reading?.rank].compactMap(\.self).min(by: { $0.rawValue < $1.rawValue })
            else { continue }
            found.append((rank, KanjiMatch(
                entry: item.entry, reading: reading?.display, isInApp: appKanji.contains(item.entry.character)
            )))
        }
        // `sorted` is not promised to be stable, so the school order (the offset) is part of the key.
        return found.enumerated()
            .sorted {
                ($0.element.rank.rawValue, $0.element.match.isInApp ? 0 : 1, $0.offset)
                    < ($1.element.rank.rawValue, $1.element.match.isInApp ? 0 : 1, $1.offset)
            }
            .map(\.element.match)
    }

    // MARK: Readings

    /// The best match among an entry's readings. た finds 食 by its stem, たべ and たべる by the whole reading.
    /// One kana only matches a whole reading or stem: as a prefix it would find hundreds of kanji.
    private static func match(_ kana: String, in readings: [Reading]) -> (rank: Rank, display: String)? {
        guard !kana.isEmpty else { return nil }
        if let exact = readings.first(where: { $0.whole == kana || $0.stem == kana }) {
            return (.exact, exact.display)
        }
        guard kana.count > 1, let prefix = readings.first(where: { $0.whole.hasPrefix(kana) }) else { return nil }
        return (.prefix, prefix.display)
    }

    /// Romaji as hiragana. `Romaji` drops a half-typed ending ("dog" → ど), which is right while a reading is
    /// being typed but would find 度 for "dog", so such text is only read as romaji when it is longer than one
    /// kana and is not an English meaning.
    private static func kana(fromRomaji query: String, foundInEnglish: Bool) -> String? {
        let text = query.filter { !$0.isWhitespace }
        guard let kana = Romaji.toHiragana(text).map(JapaneseNormalizer.key) else { return nil }
        let isHalfTyped = Romaji.toHiragana(String(text.dropLast())).map(JapaneseNormalizer.key) == kana
        if isHalfTyped, foundInEnglish || kana.count < 2 { return nil }
        return kana
    }

    // MARK: Meanings

    private static func words(_ text: String) -> [String] {
        text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    /// The query's words, without the "to" of a verb ("to eat"): KANJIDIC2 writes "eat".
    private static func queryWords(_ query: String) -> [String] {
        let all = words(query)
        return all.count > 1 && all.first == "to" ? Array(all.dropFirst()) : all
    }

    /// `.exact` when a meaning has the query's words in a row, `.prefix` when the last one is only begun
    /// ("ea" → eat). Never inside a word: "eat" does not find "great".
    private static func rank(of query: [String], in meanings: [[String]]) -> Rank? {
        guard let last = query.last else { return nil }
        var best: Rank?
        for meaning in meanings where meaning.count >= query.count {
            for start in 0...(meaning.count - query.count) {
                let slice = meaning[start..<(start + query.count)]
                guard slice.dropLast().elementsEqual(query.dropLast()), let end = slice.last else { continue }
                if end == last { return .exact }
                if last.count > 1, end.hasPrefix(last) { best = .prefix }
            }
        }
        return best
    }
}
