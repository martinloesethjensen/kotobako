import Foundation

/// A decoded `data/kanji.json`.
public struct KanjiDataFile: Equatable, Sendable {
    /// The major format version this build reads. A file with a newer one is refused.
    public static let supportedSchema = 1

    public enum LoadError: Error, Equatable, Sendable {
        /// Not JSON, no `schema`, a key that is not one character, or an entry without strokes.
        case malformed
        /// The file's major schema is newer than `supportedSchema`.
        case unsupportedSchema(Int)
    }

    public var entries: [Character: KanjiEntry]

    public init(entries: [Character: KanjiEntry]) {
        self.entries = entries
    }

    private struct Header: Decodable { let schema: Int }

    private struct Raw: Decodable {
        struct Entry: Decodable {
            let strokes: [String]
            let grade: Int?
            let on: [String]?
            let kun: [String]?
            let meanings: [String]?
        }
        let kanji: [String: Entry]
    }

    public static func decode(_ data: Data) throws -> KanjiDataFile {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data) else { throw LoadError.malformed }
        guard header.schema <= supportedSchema else { throw LoadError.unsupportedSchema(header.schema) }
        guard let raw = try? decoder.decode(Raw.self, from: data) else { throw LoadError.malformed }
        var entries: [Character: KanjiEntry] = [:]
        entries.reserveCapacity(raw.kanji.count)
        for (key, value) in raw.kanji {
            guard key.count == 1, let character = key.first, !value.strokes.isEmpty else { throw LoadError.malformed }
            entries[character] = KanjiEntry(
                character: character, strokes: value.strokes, grade: value.grade,
                on: value.on ?? [], kun: value.kun ?? [], meanings: Self.learnerMeanings(value.meanings ?? [])
            )
        }
        return KanjiDataFile(entries: entries)
    }

    private struct RawFacts: Decodable {
        struct Entry: Decodable {
            let grade: Int?
            let on: [String]?
            let kun: [String]?
            let meanings: [String]?
        }
        let kanji: [String: Entry]
    }

    /// The kanji in school order without their strokes, for the widget: the strokes are nearly all of the
    /// file, and a widget has little memory. Empty for a file this build can't read.
    public static func entriesWithoutStrokes(_ data: Data) -> [KanjiEntry] {
        let decoder = JSONDecoder()
        guard let header = try? decoder.decode(Header.self, from: data), header.schema <= supportedSchema,
              let raw = try? decoder.decode(RawFacts.self, from: data) else { return [] }
        return KanjiSearchIndex.schoolOrder(raw.kanji.compactMap { key, value in
            guard key.count == 1, let character = key.first else { return nil }
            return KanjiEntry(
                character: character, strokes: [], grade: value.grade, on: value.on ?? [], kun: value.kun ?? [],
                meanings: learnerMeanings(value.meanings ?? [])
            )
        })
    }

    /// The meanings without KANJIDIC2's notes for dictionary makers: radical numbers ("one radical (no.1)"),
    /// powers of ten ("10**16"), "(kokuji)" and bare signs ("-" for 負). All of them when nothing else is left.
    static func learnerMeanings(_ meanings: [String]) -> [String] {
        let kept = meanings.filter {
            !$0.contains("radical (no") && !$0.contains("**") && $0 != "(kokuji)"
                && $0.contains { $0.isLetter || $0.isNumber }
        }
        return kept.isEmpty ? meanings : kept
    }
}
