/// Formats KANJIDIC2 kun readings for display: `た.べる` → `た(べる)` (okurigana in brackets), and the
/// `-` that marks a prefix or suffix use is dropped (`-かた` → `かた`). On readings need no change.
public enum KanjiReading {
    public static func display(_ kun: String) -> String {
        var reading = kun
        while reading.hasPrefix("-") { reading.removeFirst() }
        while reading.hasSuffix("-") { reading.removeLast() }
        guard let dot = reading.firstIndex(of: ".") else { return reading }
        return reading[..<dot] + "(" + reading[reading.index(after: dot)...] + ")"
    }

    /// `readings` as shown, each once: "く(う)・た(べる)". Draw it with an interpolated `Text("\(…)")`: one made
    /// straight from the string sets a gap before "(".
    public static func joined(_ readings: [String]) -> String {
        distinct(readings.map(display)).map(unbroken).joined(separator: "・")
    }

    /// `readings` for the voice, whole and with a pause between: "くう、たべる".
    public static func spoken(_ readings: [String]) -> String {
        distinct(readings.map(plain)).joined(separator: "、")
    }

    /// The reading as a word, without KANJIDIC2's marks: `た.べる` → `たべる`.
    static func plain(_ reading: String) -> String {
        reading.filter { $0 != "." && $0 != "-" }
    }

    /// `text` with word joiners between its characters, so a line breaks after the ・ between readings and
    /// never inside one (た(べ / る)). A `Text` can do this and still cut off with "…", unlike `JapaneseText`.
    public static func unbroken(_ text: String) -> String {
        text.map(String.init).joined(separator: "\u{2060}")
    }

    /// How many readings of a kind a short list shows.
    static let previewCount = 4

    /// The first few readings, for where the whole list would be a wall. All of them when that would hide
    /// only one.
    public static func preview(_ readings: [String]) -> [String] {
        let shown = distinct(readings.map(display))
        guard shown.count > previewCount + 1 else { return readings }
        return Array(readings.filter { shown.prefix(previewCount).contains(display($0)) })
    }

    /// `readings` with those that are an app verb's dictionary form first: the data doesn't say which are
    /// common.
    public static func appVerbsFirst(_ readings: [String], verbs: [Verb]) -> [String] {
        let dictionaryForms = Set(verbs.map(\.dict))
        let isVerb = { (reading: String) in dictionaryForms.contains(plain(reading)) }
        return readings.filter(isVerb) + readings.filter { !isVerb($0) }
    }

    static func distinct(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.filter { seen.insert($0).inserted }
    }
}
