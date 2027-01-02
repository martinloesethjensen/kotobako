import Foundation

public extension Route {
    /// The custom URL scheme the app registers; widgets use it to open a verb.
    static let urlScheme = "kotobako"

    /// `kotobako://verb/<id>`, `grammar/<id>`, `counter/<id>`, `counters/<id>` (a group),
    /// `course/<id>`, `kanji/<character>` or `practice/<deck>` (a `ReviewDeck` raw value: `practice/kanji`, `practice/verbs`) or `today`, with the id percent-encoded. A grammar route's pitfall anchor is in-app only and not
    /// part of the URL.
    var url: URL {
        var components = URLComponents()
        components.scheme = Self.urlScheme
        switch self {
        case let .verb(id):
            components.host = "verb"
            components.percentEncodedPath = "/" + Self.encode(id)
        case let .grammar(id, _):
            components.host = "grammar"
            components.percentEncodedPath = "/" + Self.encode(id)
        case let .counter(id):
            components.host = "counter"
            components.percentEncodedPath = "/" + Self.encode(id)
        case let .counterGroup(id):
            components.host = "counters"
            components.percentEncodedPath = "/" + Self.encode(id)
        case let .course(id):
            components.host = "course"
            components.percentEncodedPath = "/" + Self.encode(id)
        case let .kanji(character):
            components.host = "kanji"
            components.percentEncodedPath = "/" + Self.encode(String(character))
        case let .practice(deck):
            components.host = "practice"
            components.path = "/" + deck.rawValue
        case .today:
            components.host = "today"
        }
        return components.url!
    }

    /// nil for anything that is not one of this app's links.
    init?(url: URL) {
        guard url.scheme?.lowercased() == Self.urlScheme, let host = url.host?.lowercased() else { return nil }
        if host == "today" {
            self = .today
            return
        }
        let path = url.path   // already percent-decoded
        guard path.hasPrefix("/"), path.count > 1 else { return nil }
        let id = String(path.dropFirst())
        switch host {
        case "verb": self = .verb(id)
        case "grammar": self = .grammar(id)
        case "counter": self = .counter(id)
        case "counters": self = .counterGroup(id)
        case "course": self = .course(id)
        case "kanji":
            guard id.count == 1, let character = KanjiExtraction.kanji(in: [id]).first else { return nil }
            self = .kanji(character)
        case "practice":
            guard let deck = ReviewDeck(rawValue: id) else { return nil }
            self = .practice(deck)
        default: return nil
        }
    }

    private static func encode(_ id: String) -> String {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return id.addingPercentEncoding(withAllowedCharacters: allowed) ?? id
    }
}
