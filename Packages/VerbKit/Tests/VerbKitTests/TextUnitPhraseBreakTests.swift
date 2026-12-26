import XCTest
@testable import VerbKit

final class TextUnitPhraseBreakTests: XCTestCase {
    /// The text cut where a line may wrap.
    private func phrases(_ text: String, readings: [String: String] = [:]) -> [String] {
        let units = FuriganaDictionary(readings: readings).units(for: text)
        return TextUnit.breakingBetweenPhrases(units).reduce(into: []) { phrases, unit in
            if unit.glueToPrevious, !phrases.isEmpty {
                phrases[phrases.count - 1] += unit.text
            } else {
                phrases.append(unit.text)
            }
        }
    }

    func testALongTitleBreaksBetweenWordsNeverInsideOne() {
        XCTAssertEqual(phrases("友だちと学ぶコース"), ["友だちと", "学ぶ", "コース"])
    }

    func testItBreaksAfterADotAndASpace() {
        XCTAssertEqual(phrases("朝・Morning routine"), ["朝・", "Morning ", "routine"])
    }

    func testReadingsStayWithTheirKanjiAndOkurigana() {
        XCTAssertEqual(phrases("銀行で手続きをする", readings: ["銀行": "ぎんこう"]),
                       ["銀行で", "手続きをする"])
    }

    func testKanaAloneAndPatternTitlesStayWhole() {
        XCTAssertEqual(phrases("はじめてのコース"), ["はじめての", "コース"])
        XCTAssertEqual(phrases("〜てみる・〜と思う"), ["〜てみる・", "〜と思う"])
    }
}
