import SwiftData
import XCTest
@testable import VerbKit

@MainActor
final class ReviewStoreTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12, month: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour))!
    }

    private let id = ReviewCard.ID.kanji("食")

    private func persisting() throws -> SwiftDataReviewCardPersisting {
        SwiftDataReviewCardPersisting(modelContext: ModelContext(try VerbModelContainer.makeInMemory()))
    }

    func testAPassMovesUpThroughEveryInterval() {
        var card = ReviewCard(id: id, learnedAt: date(1), calendar: calendar)
        XCTAssertEqual(card.due, date(2, 0))
        var stages = [card.stage]
        for interval in [3, 7, 14, 30, 90, 180, 180] {
            let now = card.due
            card = card.reviewed(passed: true, at: now, calendar: calendar)
            XCTAssertEqual(card.due, calendar.date(byAdding: .day, value: interval, to: now))
            stages.append(card.stage)
        }
        XCTAssertEqual(stages, [.new, .learning, .learning, .gettingThere, .gettingThere, .known, .known, .known])
    }

    func testAMissGoesTwoStepsBackAndIsDueTomorrow() {
        let known = ReviewCard(id: id, step: 4, due: date(1, 0), addedAt: date(1, month: 10))
        let missed = known.reviewed(passed: false, at: date(5, 23), calendar: calendar)
        XCTAssertEqual(missed.step, 2)
        XCTAssertEqual(missed.due, date(6, 0))
        let new = ReviewCard(id: id, learnedAt: date(1), calendar: calendar)
        XCTAssertEqual(new.reviewed(passed: false, at: date(2), calendar: calendar).step, 0)
    }

    func testStoreKeepsCardsAcrossLaunches() throws {
        let persisting = try persisting()
        let store = ReviewStore(persisting: persisting, calendar: calendar)
        store.learn(id, now: date(1))
        store.learn(.kanji("飲"), now: date(1))
        store.learn(.kanji("見"), now: date(1))
        store.review(id, passed: true, now: date(2))
        store.remove(.kanji("見"))

        let again = ReviewStore(persisting: persisting, calendar: calendar)
        XCTAssertEqual(again.cards(in: .kanji), store.cards(in: .kanji))
        XCTAssertEqual(again.cards(in: .kanji).map(\.id.subject), ["飲", "食"])
        XCTAssertEqual(again.card(id)?.step, 1)
        XCTAssertEqual(again.card(id)?.reviewedAt, date(2))
    }

    func testEarlyReviewsAndRelearningChangeNothing() throws {
        let store = ReviewStore(persisting: try persisting(), calendar: calendar)
        store.learn(id, now: date(1))
        XCTAssertEqual(store.review(id, passed: true, now: date(1, 23))?.step, 0)
        store.review(id, passed: true, now: date(2, 0))
        XCTAssertEqual(store.learn(id, now: date(3)).step, 1)
        XCTAssertNil(store.review(.kanji("飲"), passed: true, now: date(3)))
    }

    func testUnknownDeckIsSkipped() throws {
        let context = ModelContext(try VerbModelContainer.makeInMemory())
        let row = ReviewCardEntity(ReviewCard(id: id, learnedAt: date(1), calendar: calendar))
        row.deckRaw = "later"
        context.insert(row)
        try context.save()
        XCTAssertEqual(try SwiftDataReviewCardPersisting(modelContext: context).loadAll(), [])
    }

    func testSummary() {
        let entries = ["一", "食", "飲", "見"].map {
            KanjiEntry(character: Character($0), strokes: [], on: ["ア"], meanings: ["m"])
        }
        func card(_ character: Character, step: Int, due: Date) -> ReviewCard {
            ReviewCard(id: .kanji(character), step: step, due: due, addedAt: date(1))
        }
        let cards = [card("食", step: 0, due: date(2, 0)), card("鬱", step: 0, due: date(2, 0)),
                     card("飲", step: 3, due: date(9, 0))]
        let favourites = FavouriteKanji(characters: ["見", "一", "食"])

        let now = KanjiPracticeSummary(cards: cards, entries: entries, favourites: favourites, now: date(2))
        XCTAssertEqual(now.due.map(\.character), ["食"])
        XCTAssertEqual(now.dueQuestionCount, 2)
        XCTAssertNil(now.nextDue)
        XCTAssertEqual(now.practised.map(\.character), ["食", "飲"])
        XCTAssertEqual(now.new.map(\.character), ["一", "見"])
        XCTAssertEqual(now.stages, [.new: 1, .gettingThere: 1])

        let before = KanjiPracticeSummary(cards: cards, entries: entries, favourites: favourites, now: date(1))
        XCTAssertEqual(before.due, [])
        XCTAssertEqual(before.nextDue, date(2, 0))
        XCTAssertEqual(before.nextCount, 1)
    }
}
