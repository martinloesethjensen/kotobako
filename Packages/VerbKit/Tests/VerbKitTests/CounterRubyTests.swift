import XCTest
@testable import VerbKit

final class CounterRubyTests: XCTestCase {
    private func counter(_ text: String, _ reading: String, readings: [String: [String]] = [:],
                         things: [CountedThing] = []) -> Counter {
        Counter(id: text, counter: text, reading: reading, meaning: "m", sound: "plain", symbol: "s",
                readings: readings, things: things)
    }

    func testTenWithTsuIsWrittenAsTheNumeralAlone() {
        let tsu = counter("つ", "つ")
        XCTAssertEqual(tsu.written(.n(10)), "十")
        XCTAssertEqual(tsu.written(.n(3)), "三つ")
        XCTAssertEqual(tsu.written(.what), "何つ")
    }

    func testCountedFormUnitsCarryTheCountersOwnReading() {
        let hon = counter("本", "ほん", readings: ["3": ["さんぼん"]])
        XCTAssertEqual(hon.units(for: .n(3)), [TextUnit(text: "三本", reading: "さんぼん")])
        let tsu = counter("つ", "つ", readings: ["3": ["みっつ"]])
        XCTAssertEqual(tsu.units(for: .n(3)),
                       [TextUnit(text: "三", reading: "みっ"), TextUnit(text: "つ", glueToPrevious: true)])
        XCTAssertEqual(hon.units(for: .n(4)), [TextUnit(text: "四本")])
    }

    func testThingUnitsSkipRubyOnKana() {
        XCTAssertEqual(CountedThing(word: "傘", kana: "かさ", meaning: "umbrella", fit: .primary).units,
                       [TextUnit(text: "傘", reading: "かさ")])
        XCTAssertEqual(CountedThing(word: "ノート", kana: "ノート", meaning: "notebook", fit: .primary).units,
                       [TextUnit(text: "ノート")])
    }

    func testFuriganaReadingsCoverCountedFormsAndThingsButNotBareCounters() {
        let nin = counter("人", "にん", readings: ["2": ["ふたり"]],
                          things: [CountedThing(word: "先生", kana: "せんせい", meaning: "teacher", fit: .primary)])
        let readings = Counter.furiganaReadings(nin.asList)
        XCTAssertEqual(readings["二人"], "ふたり")
        XCTAssertEqual(readings["先生"], "せんせい")
        XCTAssertEqual(readings["何"], "なん")
        XCTAssertNil(readings["人"])
    }

    func testBareCountersShownAsChoicesReadAsCounters() {
        let nin = counter("人", "にん")
        XCTAssertEqual(Counter.furiganaReadings([], bare: [nin])["人"], "にん")
    }

    func testFuriganaReadingsCoverDigitSpellingsOfCountedForms() {
        let nin = counter("人", "にん", readings: ["4": ["よにん"]])
        XCTAssertEqual(Counter.furiganaReadings(nin.asList)["4人"], "よにん")
    }
}

private extension Counter {
    var asList: [Counter] { [self] }
}
