import Foundation

/// One dialect the tag picker can suggest. Read-only bundled data: a tag only
/// exists once the user creates one from a record (keeping its `id`).
public struct DialectRecord: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    /// 熊本弁
    public var name: String
    /// くまもとべん
    public var kana: String
    /// Kumamoto-ben
    public var romaji: String
    /// Other names for the same dialect (飛騨弁 ↔ 高山弁), in kanji, kana or romaji.
    public var aliases: [String]
    /// Every prefecture it is spoken in; several for 関西弁 or 東北弁.
    public var prefectures: [Prefecture]
    public var region: Region

    /// Kumamoto-ben · 熊本県 · 九州・沖縄, without naming the region twice.
    public var placeLine: String {
        let places = prefectures.count > 2 ? region.name : prefectures.map(\.name).joined(separator: "・")
        return ([romaji, places] + (places == region.name ? [] : [region.name])).joined(separator: " · ")
    }
}

/// The bundled `dialects.json`: at least one dialect per prefecture, plus the
/// well-known ones within them.
public struct DialectCatalogue: Sendable {
    public let dialects: [DialectRecord]

    private struct Document: Decodable {
        var schema: Int
        var dialects: [DialectRecord]
    }

    public init(data: Data) throws {
        dialects = try JSONDecoder().decode(Document.self, from: data).dialects
    }

    public init(dialects: [DialectRecord]) {
        self.dialects = dialects
    }

    /// The catalogue bundled with the app. A missing or malformed resource is a
    /// build error, not a runtime condition, so it stops the app.
    public static let bundled: DialectCatalogue = {
        guard let url = Bundle.module.url(forResource: "dialects", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let catalogue = try? DialectCatalogue(data: data)
        else {
            fatalError("VerbKit's bundled dialects.json is missing or malformed")
        }
        return catalogue
    }()

    /// Readings for every dialect, prefecture and region name, which the furigana dictionary
    /// mostly lacks.
    public static let furiganaReadings: [String: String] = {
        let names = bundled.dialects.map { ($0.name, $0.kana) }
            + Prefecture.allCases.map { ($0.name, $0.kana) }
            + Region.allCases.flatMap { region in
                zip(region.name.split(separator: "・"), region.kana.split(separator: "・"))
                    .map { (String($0), String($1)) }
            }
        var result: [String: String] = [:]
        for (name, kana) in names { result[name] = kana }
        return result
    }()

    /// Dialects spoken in `prefecture`, in catalogue order.
    public func dialects(in prefecture: Prefecture) -> [DialectRecord] {
        dialects.filter { $0.prefectures.contains(prefecture) }
    }

    public func dialects(in region: Region) -> [DialectRecord] {
        dialects.filter { $0.region == region }
    }
}
