import Foundation

/// What kanji practice asks about a kanji. Raw values are quiz history's `formID`: never rename one.
public enum KanjiAsk: String, CaseIterable, Sendable {
    case meaning, reading
}

/// Judges a typed meaning or reading.
///
/// - Reading: any on or kun reading, in either kana or romaji; a kun reading with or without its okurigana.
/// - Meaning: any of the kanji's meanings, without "to" or an article, forgiving a small typo in a longer
///   word unless what was typed is itself another kanji's meaning ("light" for "right").
public struct KanjiAnswerChecker: Sendable {
    public enum Verdict: Equatable, Sendable {
        case right, wrong
        /// Not an answer to this question, so not a mistake: English or half-typed romaji for a reading, or
        /// Japanese for a meaning.
        case unreadable
    }

    /// Every kanji's meanings, normalised.
    private let allMeanings: Set<String>

    public init(entries: [KanjiEntry]) {
        allMeanings = Set(entries.flatMap(\.meanings).flatMap(Self.meaningKeys))
    }

    public func check(_ text: String, for ask: KanjiAsk, of entry: KanjiEntry) -> Verdict {
        switch ask {
        case .meaning: checkMeaning(text, of: entry)
        case .reading:
            if let typed = Self.readingKey(typed: text) {
                Self.readingKeys(entry).contains(typed) ? .right : .wrong
            } else {
                .unreadable
            }
        }
    }

    /// Whether `text` is a reading of `entry`, for telling the learner which kanji they mixed up.
    public static func isReading(_ text: String, of entry: KanjiEntry) -> Bool {
        readingKey(typed: text).map(readingKeys(entry).contains) ?? false
    }

    // MARK: Readings

    /// The typed reading as compared, or nil when it isn't all kana.
    private static func readingKey(typed text: String) -> String? {
        let compact = text.filter { !$0.isWhitespace && $0 != "." && $0 != "-" }
        guard let kana = Romaji.finished(compact) else { return nil }
        let key = JapaneseNormalizer.key(kana)
        guard !key.isEmpty, key.unicodeScalars.allSatisfy({ (0x3041...0x3096).contains($0.value) || $0 == "ー" })
        else { return nil }
        return fold(key)
    }

    private static func readingKeys(_ entry: KanjiEntry) -> Set<String> {
        Set((entry.on + entry.kun).flatMap { reading -> [String] in
            let bare = reading.filter { $0 != "-" }
            return [bare.filter { $0 != "." }, String(bare.prefix { $0 != "." })]
        }.map { fold(JapaneseNormalizer.key($0)) })
    }

    /// Romaji writes づ and ず, and ぢ and じ, the same way ("tsuzuku" for つづく).
    private static func fold(_ kana: String) -> String {
        String(kana.map { $0 == "づ" ? "ず" : $0 == "ぢ" ? "じ" : $0 })
    }

    // MARK: Meanings

    private func checkMeaning(_ text: String, of entry: KanjiEntry) -> Verdict {
        guard let typed = Self.meaningKey(text), typed.allSatisfy(\.isASCII) else { return .unreadable }
        let accepted = Set(entry.meanings.flatMap(Self.meaningKeys))
        if accepted.contains(typed) { return .right }
        // "shoku" for 食: the right reading, one question too early.
        if Self.isReading(text, of: entry) { return .unreadable }
        guard !allMeanings.contains(typed) else { return .wrong }
        return accepted.contains { Self.isTypo(typed, of: $0) } ? .right : .wrong
    }

    /// "wide(ly)" is wide and widely; "fall (down)" is fall and fall down.
    private static func meaningKeys(_ meaning: String) -> [String] {
        let without = meaning.replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
        return Array(Set([without, meaning].compactMap(meaningKey)))
    }

    /// Lowercase letters and digits only, without a leading "to" or article; nil when nothing is left.
    private static func meaningKey(_ text: String) -> String? {
        var words = JapaneseNormalizer.key(text)
            .split { $0 == " " || $0 == "-" }
            .map { $0.filter { $0.isLetter || $0.isNumber } }
            .filter { !$0.isEmpty }
        while words.count > 1, let first = words.first, ["to", "a", "an", "the"].contains(first) { words.removeFirst() }
        return words.isEmpty ? nil : words.joined()
    }

    private static func isTypo(_ typed: String, of meaning: String) -> Bool {
        if typed == meaning + "s" || typed + "s" == meaning { return true }
        // A wrong digit is another number, not a typo.
        guard !meaning.contains(where: \.isNumber) else { return false }
        let allowed = meaning.count >= 9 ? 2 : meaning.count >= 5 ? 1 : 0
        return allowed > 0 && abs(typed.count - meaning.count) <= allowed
            && distance(Array(typed), Array(meaning)) <= allowed
    }

    /// Edit distance where swapping two neighbouring letters is one edit.
    private static func distance(_ a: [Character], _ b: [Character]) -> Int {
        var rows = [Array(0...b.count)]
        for i in a.indices {
            var row = [i + 1]
            for j in b.indices {
                var best = min(rows[i][j + 1] + 1, row[j] + 1, rows[i][j] + (a[i] == b[j] ? 0 : 1))
                if i > 0, j > 0, a[i] == b[j - 1], a[i - 1] == b[j] { best = min(best, rows[i - 1][j - 1] + 1) }
                row.append(best)
            }
            rows.append(row)
        }
        return rows[a.count][b.count]
    }
}
