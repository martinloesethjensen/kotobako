import Foundation

/// Where a counted number sits in a counter's example sentence, so the page can underline it: a number
/// (digits, full-width digits or kanji numerals, or 何) joined to the counter, or one of the counter's
/// kana readings for 1 to 10 and 何. A bare counter (本 in 本を読む) is not a count.
public enum CounterHighlight {
    private static let numerals = Set("0123456789０１２３４５６７８９一二三四五六七八九十百千万何")

    /// A character range over the first counted number, the longest when two start together; nil when
    /// the sentence has none.
    public static func range(in sentence: String, counter: Counter) -> Range<Int>? {
        let chars = Array(sentence)
        let mark = Array(counter.counter)
        // Kana readings of three or more characters: shorter ones (とお) are ordinary words too.
        let readings = Set(CounterNumber.allCases.flatMap { counter.readings(for: $0) })
            .map(Array.init)
            .filter { $0.count >= 3 }
        var best: Range<Int>?
        for start in chars.indices {
            if let found = best, found.lowerBound < start { break }
            var end = start
            while end < chars.count, numerals.contains(chars[end]) { end += 1 }
            if end > start, end + mark.count <= chars.count, Array(chars[end..<(end + mark.count)]) == mark {
                best = longer(best, start..<(end + mark.count))
            }
            for reading in readings where start + reading.count <= chars.count
                && Array(chars[start..<(start + reading.count)]) == reading {
                best = longer(best, start..<(start + reading.count))
            }
        }
        return best
    }

    private static func longer(_ current: Range<Int>?, _ candidate: Range<Int>) -> Range<Int> {
        guard let current else { return candidate }
        return candidate.count > current.count ? candidate : current
    }
}

extension Counter {
    /// The counter as ruby units with its own `reading` (人 → にん, 頭 → とう), never the general
    /// furigana dictionary's, which reads counters as words (ひと, あたま). Kana the counter shares
    /// with its reading at either end stays plain: か月 is か + 月 (げつ); つ has no ruby.
    public var headwordUnits: [TextUnit] {
        TextUnit.ruby(counter, reading: reading)
    }

    /// A counted form (三本) as ruby units with the counter's preferred reading. A counter that
    /// starts with kana (つ, か月) keeps it apart from the number when the reading ends the usual
    /// way: 三つ is 三 (みっ) + つ.
    public func units(for number: CounterNumber) -> [TextUnit] {
        let form = written(number)
        guard let preferred = readings(for: number).first else { return [TextUnit(text: form)] }
        let head = headwordUnits
        if head.first?.reading == nil, form.hasSuffix(counter), preferred.hasSuffix(reading),
           preferred.count > reading.count {
            var tail = head
            tail[0].glueToPrevious = true
            return TextUnit.ruby(String(form.dropLast(counter.count)), reading: String(preferred.dropLast(reading.count))) + tail
        }
        return TextUnit.ruby(form, reading: preferred)
    }

    /// Dictionary entries for text that mentions these counters' forms and things (quiz choices and
    /// explanations): 何本 reads なんぼん, not なに + ほん. A counter on its own is added only for
    /// `bare` ones (quiz choices), since 人 alone is otherwise the word ひと.
    public static func furiganaReadings(_ counters: [Counter], bare: [Counter] = []) -> [String: String] {
        var result = ["何": "なん"]
        func add(_ units: [TextUnit]) {
            for (index, unit) in units.enumerated() {
                guard let reading = unit.reading else { continue }
                // The dictionary keys a kanji with the kana after it (三つ, 三か).
                let next = index + 1 < units.count && units[index + 1].reading == nil ? units[index + 1].text : ""
                result[unit.text + next] = reading
            }
        }
        for counter in counters {
            for thing in counter.things { add(thing.units) }
            for number in CounterNumber.allCases + counter.extendedNumbers {
                let units = counter.units(for: number)
                add(units)
                // The same form written with digits (4人), as explanations write it.
                if number != .what, units.contains(where: { $0.reading != nil }),
                   counter.counter.allSatisfy(FuriganaDictionary.isKanji) {
                    result[number.key + counter.counter] = units.map { $0.reading ?? $0.text }.joined()
                }
            }
        }
        for counter in bare { add(counter.headwordUnits) }
        return result
    }
}

public extension CounterNumber {
    /// The number as a table heading or strip label: digits, or 何 with its reading.
    var labelUnit: TextUnit {
        self == .what ? TextUnit(text: "何", reading: "なん") : TextUnit(text: key)
    }
}

public extension CountedThing {
    /// The word as ruby units with its own kana; no ruby on a kana word.
    var units: [TextUnit] { TextUnit.ruby(word, reading: kana) }
}

extension TextUnit {
    /// `text` with `reading` over its kanji. Kana shared by both at either end stays plain: か月 is
    /// か + 月 (げつ); つ has no ruby.
    public static func ruby(_ text: String, reading: String) -> [TextUnit] {
        let text = Array(text), kana = Array(reading)
        func isKana(_ c: Character) -> Bool {
            c.unicodeScalars.allSatisfy { (0x3040...0x30FF).contains($0.value) }
        }
        var lead = 0
        while lead < text.count, lead < kana.count, isKana(text[lead]), text[lead] == kana[lead] { lead += 1 }
        var trail = 0
        while trail < text.count - lead, trail < kana.count - lead,
              isKana(text[text.count - 1 - trail]), text[text.count - 1 - trail] == kana[kana.count - 1 - trail] { trail += 1 }
        let core = String(text[lead..<(text.count - trail)])
        let coreReading = String(kana[lead..<(kana.count - trail)])
        var units: [TextUnit] = []
        if lead > 0 { units.append(TextUnit(text: String(text[..<lead]))) }
        if !core.isEmpty {
            units.append(TextUnit(text: core, reading: core.allSatisfy(isKana) || coreReading.isEmpty ? nil : coreReading))
        }
        if trail > 0 { units.append(TextUnit(text: String(text[(text.count - trail)...]))) }
        return units
    }
}

public extension Counter {
    /// The meaning's lead, for a small tile: "bound things" from "bound things: books, magazines,
    /// notebooks". A meaning without a colon is whole.
    var shortMeaning: String {
        guard let colon = meaning.range(of: ": ") else { return meaning }
        return String(meaning[..<colon.lowerBound])
    }

    /// Several counters as one line of ruby units, "個 回 階 か月" with each reading above: a written
    /// form once (日 is two counters), `separator` between them. A counter's units never wrap
    /// apart, the separator stays at the end of its line, and a line breaks only after it.
    static func listUnits(_ counters: [Counter], separator: String) -> [TextUnit] {
        var seen = Set<String>()
        var units: [TextUnit] = []
        for counter in counters where seen.insert(counter.counter).inserted {
            if !units.isEmpty { units.append(TextUnit(text: separator, glueToPrevious: true)) }
            for (index, unit) in counter.headwordUnits.enumerated() {
                var glued = unit
                glued.glueToPrevious = index > 0
                units.append(glued)
            }
        }
        return units
    }
}
