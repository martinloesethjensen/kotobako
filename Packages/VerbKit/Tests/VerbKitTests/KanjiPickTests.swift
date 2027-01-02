import XCTest
@testable import VerbKit

final class KanjiPickTests: XCTestCase {
    private func entry(_ character: Character, kun: [String] = []) -> KanjiEntry {
        KanjiEntry(character: character, strokes: [], kun: kun, meanings: ["m"])
    }

    private var entries: [KanjiEntry] { [entry("一"), entry("食"), entry("嘱")] }

    private func pool(mine: Set<Character>, app: Set<Character> = ["一", "食"], onlyMine: Bool = true) -> [Character] {
        KanjiPick.pool(entries: entries, mine: mine, appKanji: app, onlyMine: onlyMine).map(\.character)
    }

    func testPool() {
        XCTAssertEqual(pool(mine: ["嘱", "食"]), ["食", "嘱"])
        XCTAssertEqual(pool(mine: []), ["一", "食"])
        XCTAssertEqual(pool(mine: ["嘱"], onlyMine: false), ["一", "食"])
        XCTAssertEqual(pool(mine: [], app: []), ["一", "食", "嘱"])
    }

    func testTheFirstReadingIsTheExampleWords() throws {
        let verbs = try RealVerbs.load()
        let fact = KanjiFact(entry: entry("食", kun: ["く.う", "く.らう", "た.べる"]), verbs: verbs, counters: [])
        XCTAssertEqual(fact.kun, ["た.べる", "く.う", "く.らう"])
        XCTAssertEqual(fact.word?.text, "食べる")
        let none = KanjiFact(entry: entry("嘱", kun: ["しょく.する"]), verbs: verbs, counters: [])
        XCTAssertNil(none.word)
        XCTAssertEqual(none.kun, ["しょく.する"])
    }

    func testAWordFromTheWordListWhenNoVerbOrCounterHasTheKanji() throws {
        let data = try Data(contentsOf: FormsJSON.repoRoot.appendingPathComponent("data/words.json"))
        let words = try JSONDecoder().decode(WordsDataFile.self, from: data).words
        let fact = KanjiFact(entry: entry("上", kun: ["うえ"]), verbs: [], counters: [], words: words)
        XCTAssertEqual(fact.word?.text, "上手")
        XCTAssertEqual(fact.word?.meaning, "skilful")
        XCTAssertNil(KanjiFact(entry: entry("嘱"), verbs: [], counters: [], words: words).word)
    }

    func testAWordsReadingStopsWhereTheKanaBegin() {
        XCTAssertEqual(KanjiFact.units(written: "大きい", kana: "おおきい"),
                       [TextUnit(text: "大", reading: "おお"), TextUnit(text: "きい")])
        XCTAssertEqual(KanjiFact.units(written: "上手", kana: "じょうず"), [TextUnit(text: "上手", reading: "じょうず")])
    }

    func testDataWithoutStrokesHasEveryKanji() throws {
        let data = try Data(contentsOf: FormsJSON.repoRoot.appendingPathComponent("data/kanji.json"))
        let full = KanjiSearchIndex(entries: try KanjiDataFile.decode(data).entries.values).entries
        let light = KanjiDataFile.entriesWithoutStrokes(data)
        XCTAssertEqual(light.map(\.character), full.map(\.character))
        XCTAssertEqual(light.map(\.meanings), full.map(\.meanings))
        XCTAssertEqual(light.map(\.kun), full.map(\.kun))
        XCTAssertTrue(light.allSatisfy(\.strokes.isEmpty))
        XCTAssertEqual(KanjiDataFile.entriesWithoutStrokes(Data("{}".utf8)), [])
    }

    func testKanjiLinkRoundTrips() {
        XCTAssertEqual(Route.kanji("食").url.absoluteString, "kotobako://kanji/%E9%A3%9F")
        XCTAssertEqual(Route(url: Route.kanji("食").url), .kanji("食"))
        for link in ["kotobako://kanji/a", "kotobako://kanji/%E9%A3%9F%E9%A3%B2", "kotobako://kanji"] {
            XCTAssertNil(Route(url: URL(string: link)!), link)
        }
        XCTAssertEqual(Route.kanji("食").resolve(verbs: [], grammarPoints: []), .kanji("食"))
    }
}
