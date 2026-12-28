import XCTest
@testable import VerbKit

final class KanjiListTests: XCTestCase {
    private func entry(_ character: Character, _ grade: Int?) -> KanjiEntry {
        KanjiEntry(character: character, strokes: ["M0,0"], grade: grade)
    }

    /// In school order whatever order they come in.
    private var entries: [KanjiEntry] {
        KanjiSearchIndex(entries: [entry("誰", nil), entry("嘱", 8), entry("食", 2), entry("色", 2), entry("一", 1)]).entries
    }

    private func sections(_ filter: KanjiListFilter, favourites: Set<Character> = []) -> [KanjiListSection] {
        filter.sections(of: entries, appKanji: ["食", "一", "誰"], favourites: FavouriteKanji(characters: favourites))
    }

    func testStartsWithTheAppsKanjiByGrade() {
        let shown = sections(KanjiListFilter())
        XCTAssertEqual(shown.map(\.grade), [1, 2, nil])
        XCTAssertEqual(shown.map { $0.entries.map(\.character) }, [["一"], ["食"], ["誰"]])
        XCTAssertEqual(Set(shown.map(\.id)).count, shown.count)
    }

    func testAGradeRunsFromFewestStrokes() {
        func drawn(_ character: Character, _ strokes: Int) -> KanjiEntry {
            KanjiEntry(character: character, strokes: Array(repeating: "M0,0", count: strokes), grade: 1)
        }
        let entries = [drawn("三", 3), drawn("上", 3), drawn("九", 2), drawn("二", 2), drawn("一", 1)]
        let shown = KanjiListFilter(appOnly: false).sections(of: entries, appKanji: [], favourites: FavouriteKanji(characters: []))
        // Equal counts keep the order they came in.
        XCTAssertEqual(shown.first?.entries.map(\.character), ["一", "九", "二", "三", "上"])
    }

    func testAllKanjiAndOneGrade() {
        XCTAssertEqual(sections(KanjiListFilter(appOnly: false)).map(\.grade), [1, 2, 8, nil])
        let second = sections(KanjiListFilter(appOnly: false, grade: 2))
        XCTAssertEqual(second.map { Set($0.entries.map(\.character)) }, [["食", "色"]])
    }

    func testFavouritesShowEvenWhenTheAppDoesNotUseThem() {
        let shown = sections(KanjiListFilter(favouritesOnly: true), favourites: ["嘱", "食"])
        XCTAssertEqual(shown.flatMap(\.entries).map(\.character), ["食", "嘱"])
        XCTAssertEqual(sections(KanjiListFilter(favouritesOnly: true)), [])
    }

    func testPractisingShowsEvenWhenTheAppDoesNotUseThem() {
        let shown = KanjiListFilter(practisingOnly: true).sections(
            of: entries, appKanji: ["食"], favourites: FavouriteKanji(), practising: ["嘱", "食"]
        )
        XCTAssertEqual(shown.flatMap(\.entries).map(\.character), ["食", "嘱"])
    }

    func testFavouriteKanjiRoundTrip() {
        var favourites = FavouriteKanji(rawValue: nil)
        XCTAssertTrue(favourites.isEmpty)
        favourites.toggle("食")
        favourites.toggle("一")
        XCTAssertEqual(favourites.rawValue, "一食")
        XCTAssertEqual(FavouriteKanji(rawValue: favourites.rawValue), favourites)
        favourites.toggle("食")
        XCTAssertFalse(favourites.contains("食"))
        XCTAssertEqual(FavouriteKanji(rawValue: "食 a\n々").characters, ["食"])
    }

    func testMeaningsLeaveOutDictionaryNotes() {
        XCTAssertEqual(KanjiDataFile.learnerMeanings(["one", "one radical (no.1)"]), ["one"])
        XCTAssertEqual(KanjiDataFile.learnerMeanings(["capital", "10**16"]), ["capital"])
        XCTAssertEqual(KanjiDataFile.learnerMeanings(["root", "radical", "head (pimple)"]), ["root", "radical", "head (pimple)"])
        XCTAssertEqual(KanjiDataFile.learnerMeanings(["(kokuji)"]), ["(kokuji)"])
        XCTAssertEqual(KanjiDataFile.learnerMeanings(["defeat", "-"]), ["defeat"])
    }

    /// On the bundled data: 出 is in several verbs and in the counted word 出口.
    func testUsesFindVerbsCountersAndCountedWords() {
        let verbs = BundledData<VerbDataFile>.load(named: "verbs")!.value.verbs
        let counters = BundledData<CountersDataFile>.load(named: "counters")!.value.counters
        let uses = KanjiUses(of: "出", verbs: verbs, counters: counters)
        XCTAssertTrue(Set(uses.verbs.compactMap(\.kanji)).isSuperset(of: ["出る", "出す"]))
        XCTAssertTrue(uses.things.contains { $0.thing.word == "出口" })
        XCTAssertEqual(Set(uses.things.map(\.id)).count, uses.things.count)
        XCTAssertTrue(KanjiUses(of: "本", verbs: verbs, counters: counters).counters.contains { $0.counter == "本" })
        XCTAssertTrue(KanjiUses(of: "嘱", verbs: verbs, counters: counters).isEmpty)
    }
}
