import SwiftData
import XCTest
@testable import VerbKit

@MainActor
final class VerbReviewTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func store() throws -> ReviewStore {
        let context = ModelContext(try VerbModelContainer.makeInMemory())
        return ReviewStore(persisting: SwiftDataReviewCardPersisting(modelContext: context), calendar: calendar)
    }

    private func attempt(
        _ outcome: QuizOutcome, _ when: Date, verb: String = "たべる", kind: QuizQuestionKind = .conjugate
    ) -> QuizAttempt {
        QuizAttempt(subject: verb, formID: "te", kind: kind, outcome: outcome, date: when)
    }

    private func verb(_ dict: String) -> Verb {
        Verb(
            type: .ru, label: "Ru-verb", dict: dict, kanji: nil, meaning: "m", description: "d",
            forms: VerbForms(masuPos: "a", masuNeg: "b", masuPast: "c", masuPastNeg: "e", te: "t", shortPos: "s",
                             shortNeg: "sn", shortPast: "sp", shortPastNeg: "spn"),
            examples: []
        )
    }

    private let id = ReviewCard.ID.verbForm(verb: "たべる", form: "te")

    func testIDRoundTrips() {
        let pair = ReviewCard.ID.verbForm(verb: "きる:切る", form: "pot_masu_past").verbForm
        XCTAssertEqual(pair?.verb, "きる:切る")
        XCTAssertEqual(pair?.form, "pot_masu_past")
        XCTAssertNil(ReviewCard.ID.kanji("食").verbForm)
        XCTAssertFalse(QuizForm.all.contains { $0.id.contains("/") })
    }

    func testOnlyMissedVerbFormsJoin() throws {
        let store = try store()
        store.record(attempt(.correct, date(1)))
        store.record(attempt(.wrong, date(1), kind: .connect))
        XCTAssertEqual(store.cards(in: .verbs), [])
        store.record(attempt(.wrong, date(1)))
        store.record(attempt(.timedOut, date(1), verb: "みる"))
        XCTAssertEqual(store.cards(in: .verbs).count, 2)
        XCTAssertEqual(store.card(id)?.due, date(2, 0))
    }

    func testARightAnswerCountsOnlyWhenDue() throws {
        let store = try store()
        store.record(attempt(.wrong, date(1)))
        store.record(attempt(.correct, date(1, 13)))
        XCTAssertEqual(store.card(id)?.step, 0)
        store.record(attempt(.correct, date(2)))
        XCTAssertEqual(store.card(id)?.step, 1)
        XCTAssertEqual(store.card(id)?.due, date(5, 0))
    }

    func testAMissCountsEarlyButOnceADay() throws {
        let store = try store()
        store.record(attempt(.wrong, date(1)))
        for day in [2, 5, 12] { store.record(attempt(.correct, date(day))) }
        XCTAssertEqual(store.card(id)?.step, 3)
        store.record(attempt(.wrong, date(14)))
        store.record(attempt(.wrong, date(14, 15)))
        XCTAssertEqual(store.card(id)?.step, 1)
        XCTAssertEqual(store.card(id)?.due, date(15, 0))
    }

    func testReviewsSkipWhatTheDataLacks() throws {
        let store = try store()
        store.record(attempt(.wrong, date(1)))
        store.record(attempt(.wrong, date(2), verb: "みる"))
        store.record(attempt(.wrong, date(1), verb: "gone"))
        store.learn(.verbForm(verb: "たべる", form: "gone"), now: date(1))
        store.learn(.verbForm(verb: "たべる", form: "potential"), now: date(1))  // this verb has none
        let reviews = VerbReview.reviews(store.cards(in: .verbs), among: [verb("みる"), verb("たべる")])
        XCTAssertEqual(reviews.map(\.verb.dict), ["たべる", "みる"])
        XCTAssertEqual(reviews.due(at: date(2)).map(\.verb.dict), ["たべる"])
    }

    func testRemovingADeckLeavesTheOthers() throws {
        let store = try store()
        store.record(attempt(.wrong, date(1)))
        store.learn(.kanji("食"), now: date(1))
        store.removeAll(in: .verbs)
        XCTAssertEqual(store.cards(in: .verbs), [])
        XCTAssertEqual(store.cards(in: .kanji).count, 1)
    }
}
