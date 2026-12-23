import VerbKit

/// The Search tab's wording.
enum SearchDisplay {
    static func title(_ scope: SearchScope) -> String {
        switch scope {
        case .everything: "Everything"
        case .verbs: "Verbs"
        case .grammar: "Grammar"
        case .kanji: "Kanji"
        case .counters: "Counters"
        case .wordBank: "Word Bank"
        }
    }

    /// "Reading nomu as のむ · 4 results", or "4 results" when the query was not read as romaji.
    static func resultsLine(query: String, readingAs: String?, count: Int) -> String {
        let results = count == 1 ? "1 result" : "\(count) results"
        guard let readingAs else { return results }
        return "Reading \(query) as \(readingAs) · \(results)"
    }

    /// "1 more in a hidden level (N3)", "3 more in hidden levels (N2, N3)".
    static func hiddenLine(count: Int, levels: [JLPTLevel]) -> String {
        let names = levels.map(\.rawValue).joined(separator: ", ")
        let suffix = names.isEmpty ? "" : " (\(names))"
        return count == 1 ? "1 more in a hidden level\(suffix)" : "\(count) more in hidden levels\(suffix)"
    }

    static func moreKanji(_ count: Int) -> String {
        "\(count) more kanji"
    }

    /// The readings under a kanji result, the one that matched apart so the row can mark it: (た(べる), ショク・ジキ)
    /// for "taberu". On readings first, then kun, all of them: the data does not say which are common, so cutting
    /// the list could drop た(べる) and keep く(う).
    static func readings(_ match: KanjiMatch) -> (matched: String?, others: String) {
        var all: [String] = []
        for reading in match.entry.on + match.entry.kun.map(KanjiReading.display)
        where reading != match.reading && !all.contains(reading) {
            all.append(reading)
        }
        return (match.reading.map(unbroken), all.map(unbroken).joined(separator: "・"))
    }

    /// `text` with word joiners between its characters, so a line breaks after the ・ between readings and
    /// never inside one (た(べ / る)). A `Text` can do this and still cut off with "…", unlike `JapaneseText`.
    private static func unbroken(_ text: String) -> String {
        text.map(String.init).joined(separator: "\u{2060}")
    }

    static func noResults(_ query: String) -> String {
        "No results for “\(query)”"
    }
}
