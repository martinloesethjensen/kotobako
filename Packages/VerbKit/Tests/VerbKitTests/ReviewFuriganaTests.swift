import XCTest
@testable import VerbKit

final class ReviewFuriganaTests: XCTestCase {
    func testDigitsAndKanjiWithAReadingAreOneRubyUnit() {
        let dictionary = FuriganaDictionary(readings: ["人": "ひと", "4人": "よにん"])
        let units = dictionary.units(for: "4人 is")
        XCTAssertEqual(units.first, TextUnit(text: "4人", reading: "よにん"))
        XCTAssertEqual(units.map(\.text).joined(), "4人 is")
    }

    func testDigitsWithoutSuchAReadingStayPlain() {
        let dictionary = FuriganaDictionary(readings: ["人": "ひと", "4人": "よにん"])
        XCTAssertEqual(dictionary.units(for: "14人").map(\.reading), [nil, "ひと"])
    }

    func testFillingNeverOverridesAnEntry() {
        let filled = FuriganaDictionary(readings: ["中国": "base"]).filling(["中国": "extra", "表": "ひょう"])
        XCTAssertEqual(filled.readings, ["中国": "base", "表": "ひょう"])
    }

    func testEveryDialectPrefectureAndRegionNameIsFullyRead() {
        let dictionary = FuriganaDictionary.empty.filling(DialectCatalogue.furiganaReadings)
        let names = DialectCatalogue.bundled.dialects.map(\.name)
            + Prefecture.allCases.map(\.name) + Region.allCases.map(\.name)
        XCTAssertEqual(names.filter { dictionary.hasUnreadKanji(in: $0) }, [])
    }

    func testPlaceLineDoesNotRepeatTheRegion() throws {
        let catalogue = DialectCatalogue.bundled
        let kansai = try XCTUnwrap(catalogue.dialects.first { $0.name == "関西弁" })
        XCTAssertEqual(kansai.placeLine, "Kansai-ben · 関西")
        let osaka = try XCTUnwrap(catalogue.dialects.first { $0.name == "大阪弁" })
        XCTAssertEqual(osaka.placeLine, "Osaka-ben · 大阪府 · 関西")
    }
}
