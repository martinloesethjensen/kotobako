public extension TextUnit {
    /// `units` that may wrap only after `separator`: a lesson title such as 〜でしょう・〜と思う breaks
    /// between its patterns, never inside one. A plain unit with the separator inside it splits
    /// just after it; readings stay with their kanji. Every unit glues to the one before it unless
    /// that one ends with the separator.
    static func breakingOnlyAfter(_ units: [TextUnit], separator: Character) -> [TextUnit] {
        var pieces: [TextUnit] = []
        for unit in units {
            guard unit.reading == nil, unit.text.dropLast().contains(separator) else {
                pieces.append(unit)
                continue
            }
            var current = ""
            for character in unit.text {
                current.append(character)
                if character == separator {
                    pieces.append(TextUnit(text: current, isEmphasized: unit.isEmphasized))
                    current = ""
                }
            }
            if !current.isEmpty {
                pieces.append(TextUnit(text: current, isEmphasized: unit.isEmphasized))
            }
        }
        return pieces.enumerated().map { index, unit in
            var glued = unit
            glued.glueToPrevious = index > 0 && pieces[index - 1].text.last != separator
            return glued
        }
    }

    /// `units` that may wrap only between phrases, for a title written by an author: after ・, a space
    /// or Japanese punctuation, and where kana gives way to kanji or katakana (友だちと|学ぶ|コース). So a
    /// line never breaks inside コース. A pattern title (with 〜) keeps to ・ alone, so 〜と思う stays whole.
    static func breakingBetweenPhrases(_ units: [TextUnit]) -> [TextUnit] {
        if units.contains(where: { $0.text.contains("〜") }) {
            return breakingOnlyAfter(units, separator: "・")
        }
        var pieces: [TextUnit] = []
        for unit in units {
            guard unit.reading == nil else {
                pieces.append(unit)
                continue
            }
            var current = ""
            for character in unit.text {
                if let last = current.last, startsPhrase(character, after: last) {
                    pieces.append(TextUnit(text: current, isEmphasized: unit.isEmphasized))
                    current = ""
                }
                current.append(character)
            }
            pieces.append(TextUnit(text: current, isEmphasized: unit.isEmphasized))
        }
        return pieces.enumerated().map { index, unit in
            var glued = unit
            glued.glueToPrevious = index == 0
                ? false
                : !startsPhrase(unit.text.first ?? " ", after: pieces[index - 1].text.last ?? " ")
            return glued
        }
    }

    private static func startsPhrase(_ next: Character, after previous: Character) -> Bool {
        if "、。・".contains(next) || next.isWhitespace { return false }
        if "、。・".contains(previous) || previous.isWhitespace { return true }
        func isHiragana(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x3041...0x3096).contains($0.value) } }
        func isKatakana(_ c: Character) -> Bool { c.unicodeScalars.allSatisfy { (0x30A1...0x30FA).contains($0.value) } }
        return isHiragana(previous) && (isKatakana(next) || FuriganaDictionary.isKanji(next))
    }

    /// `text` without readings, cut into short units the way the furigana dictionary cuts plain
    /// text: for laying out text with chosen breaks when there is nothing to annotate.
    static func plain(_ text: String) -> [TextUnit] {
        FuriganaDictionary.empty.units(for: text)
    }
}
