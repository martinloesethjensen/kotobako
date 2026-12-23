import Foundation

/// The kanji the user has starred. Stored as one string in the shared defaults (sorted, no separator, as each
/// is one character). A kanji the data no longer has is harmless.
public struct FavouriteKanji: Equatable, Sendable {
    public static let defaultsKey = "favouriteKanji"

    public var characters: Set<Character>

    public init(characters: Set<Character> = []) {
        self.characters = characters
    }

    /// Parses the stored string; anything that is not a kanji is ignored.
    public init(rawValue: String?) {
        characters = Set(KanjiExtraction.kanji(in: [rawValue ?? ""]))
    }

    public var rawValue: String { String(characters.sorted()) }

    public var isEmpty: Bool { characters.isEmpty }

    public func contains(_ character: Character) -> Bool { characters.contains(character) }

    public mutating func toggle(_ character: Character) {
        if characters.contains(character) { characters.remove(character) } else { characters.insert(character) }
    }
}
