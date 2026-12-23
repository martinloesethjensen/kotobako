import XCTest
@testable import VerbKit

/// Runs on the bundled data, so real readings, meanings and coverage are asserted.
final class KanjiSearchTests: XCTestCase {
    private static let index: KanjiSearchIndex = {
        let file = try! KanjiDataFile.decode(BundledKanji.load()!.data)
        return KanjiSearchIndex(entries: file.entries.values)
    }()
    private static let appKanji = FuriganaDictionary(
        file: BundledData<FuriganaDataFile>.load(named: "furigana")!.value
    ).kanji

    private func search(_ query: String) -> [KanjiMatch] {
        Self.index.search(query, appKanji: Self.appKanji)
    }

    private func characters(_ query: String) -> [Character] { search(query).map(\.id) }

    func testAKanjiFindsItselfWithoutAReading() {
        XCTAssertEqual(characters("食"), ["食"])
        XCTAssertNil(search("食").first?.reading)
    }

    func testAWordFindsItsKanjiInOrder() {
        XCTAssertEqual(characters("飲み会"), ["飲", "会"])
    }

    func testKatakanaHiraganaAndRomajiFindAnOnReading() {
        let expected = characters("ショク")
        XCTAssertEqual(expected.prefix(2), ["食", "飾"], "the app's own kanji come first")
        XCTAssertTrue(expected.contains("色"))
        XCTAssertEqual(characters("しょく"), expected)
        XCTAssertEqual(characters("shoku"), expected)
        XCTAssertEqual(search("shoku").first?.reading, "ショク")
    }

    func testAKunReadingMatchesWholeBegunOrByItsStem() {
        for query in ["たべる", "taberu", "たべ", "た"] {
            let match = search(query).first { $0.id == "食" }
            XCTAssertEqual(match?.reading, "た(べる)", query)
        }
        XCTAssertEqual(characters("たべる"), ["食"])
    }

    func testOneKanaDoesNotMatchTheStartOfAReading() {
        // 食 has じき and しょく, but neither し nor じ.
        XCTAssertFalse(characters("し").contains("食"))
    }

    func testEnglishMatchesWholeWordsOrTheirStart() {
        XCTAssertEqual(characters("eat").first, "食")
        XCTAssertEqual(characters("to eat"), characters("eat"))
        XCTAssertEqual(characters("Eat"), characters("eat"))
        XCTAssertFalse(characters("eat").contains("大"), "not inside a word")
        XCTAssertTrue(characters("decor").contains("飾"))
        XCTAssertNil(search("eat").first?.reading)
    }

    func testEnglishIsNotReadAsHalfTypedRomaji() {
        // "dog" would convert to ど.
        XCTAssertTrue(characters("dog").contains("犬"))
        XCTAssertFalse(characters("dog").contains("度"))
    }

    func testAppKanjiAreMarked() {
        XCTAssertEqual(search("食").first?.isInApp, true)
        XCTAssertEqual(search("嘱").first?.isInApp, false)
    }

    func testNothingFound() {
        XCTAssertEqual(characters("xqz"), [])
        XCTAssertEqual(characters("々"), [])
    }
}
