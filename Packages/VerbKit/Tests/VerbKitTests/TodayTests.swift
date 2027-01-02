import SwiftData
import XCTest
@testable import VerbKit

@MainActor
final class TodayTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Copenhagen")!
        return calendar
    }

    private func date(_ day: Int, _ hour: Int = 12) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 12, day: day, hour: hour))!
    }

    private func point(_ id: String, _ level: JLPTLevel?, rules: [AttachmentRule] = []) -> GrammarPoint {
        GrammarPoint(id: id, title: id, summary: "", jlpt: level, usages: [], attachment: rules,
                     conjugations: [], pitfalls: [], related: [])
    }

    private let shizuka = Word(
        wordClass: .naAdjective, dict: "しずか", meaning: "quiet", description: "",
        forms: Conjugations(["short_pos": "しずかだ", "short_neg": "しずかじゃない", "stem": "しずか", "te": "しずかで"])
    )

    private var node: GrammarPoint {
        point("node", .n5, rules: [AttachmentRule(
            wordClass: .naAdjective, pattern: "p", example: "e", slots: [.plain, .plainNeg], daToNa: true, then: "ので"
        )])
    }

    private func counter(_ id: String, _ written: String, things: [String]) -> Counter {
        Counter(
            id: id, counter: written, reading: written, meaning: id, jlpt: .n5, sound: "plain", symbol: "circle",
            readings: ["1": ["いち" + id], "3": ["さん" + id]], changed: [], distractors: ["3": ["x"]], countsObjects: true,
            things: things.map { CountedThing(word: $0, kana: $0, meaning: $0, fit: .primary, symbol: "star") },
            askings: []
        )
    }

    private func store() throws -> ReviewStore {
        let context = ModelContext(try VerbModelContainer.makeInMemory())
        return ReviewStore(persisting: SwiftDataReviewCardPersisting(modelContext: context), calendar: calendar)
    }

    private func miss(_ kind: QuizQuestionKind, _ subject: String, _ form: String) -> QuizAttempt {
        QuizAttempt(subject: subject, formID: form, kind: kind, outcome: .wrong, date: date(1))
    }

    private func queue(_ store: ReviewStore, at now: Date, points: [GrammarPoint]? = nil) -> ReviewQueue {
        ReviewQueue(
            cards: { store.cards(in: $0) }, verbs: [], points: points ?? [node], words: [shizuka],
            counters: [counter("hon", "本", things: ["傘"]), counter("mai", "枚", things: ["紙"])], groups: [],
            kanji: [KanjiEntry(character: "食", strokes: [], on: ["ショク"], meanings: ["eat"])], now: now
        )
    }

    func testEveryDeckAsksItsMissedQuestionsAgain() throws {
        let store = try store()
        store.record(miss(.counterReading, "hon", "3"))
        store.record(miss(.counterChoice, "hon", "傘"))
        store.record(miss(.counterReading, "gone", "3"))
        store.record(miss(.connect, "しずか", "connect:node:plainNeg"))
        store.record(miss(.connect, "しずか", "connect:gone:plain"))
        store.record(miss(.particle, "x#0", "に"))
        store.learn(.kanji("食"), now: date(1))

        let tomorrow = queue(store, at: date(2))
        XCTAssertEqual(tomorrow.decks, [.counters, .connections, .kanji])
        XCTAssertEqual(Set(tomorrow.counters.map(\.formID)), ["3", "傘"])
        XCTAssertEqual(tomorrow.connections.map(\.correct), ["しずかじゃないので"])
        XCTAssertEqual(tomorrow.connections.first?.attemptFormID, "connect:node:plainNeg")
        XCTAssertEqual(tomorrow.count, 4)
        XCTAssertEqual(tomorrow.quizDue.count, 3)
        XCTAssertNil(tomorrow.nextDue)

        let today = queue(store, at: date(1))
        XCTAssertEqual(today.count, 0)
        XCTAssertEqual(today.nextDue, date(2, 0))
        XCTAssertEqual(queue(store, at: date(2), points: []).count(.connections), 0, "a hidden lesson is not asked")
    }

    /// Answering a rebuilt question must land on the same card, or it would stay due for ever.
    func testReviewingMovesTheSameCard() throws {
        let store = try store()
        store.record(miss(.counterChoice, "hon", "傘"))
        store.record(miss(.connect, "しずか", "connect:node:plain"))
        let due = queue(store, at: date(2))
        let now = date(2)
        let counters = CounterQuizModel(questions: due.counters, recorder: { store.record($0) }, now: { now })
        counters.choose(due.counters[0].correct)
        let connections = ConnectionQuizModel(questions: due.connections, recorder: { store.record($0) }, now: { now })
        connections.choose(due.connections[0].correct)
        XCTAssertEqual(queue(store, at: now).count, 0)
        XCTAssertEqual(store.cards(in: .counters).map(\.step), [1])
        XCTAssertEqual(store.cards(in: .connections).map(\.step), [1])
    }

    func testLessonsComeOnceEachEasiestFirst() {
        let points = [point("b", .n4), point("c", nil), point("a", .n5)]
        var progress = TodayProgress()
        func pick(_ day: Int) -> TodayLesson? {
            TodayLesson.pick(course: [], points: points, progress: progress, now: date(day), calendar: calendar)
        }
        var ids: [String?] = []
        for day in 1...3 {
            let lesson = pick(day)
            ids.append(lesson?.id)
            progress.open(lesson!, now: date(day))
            XCTAssertEqual(pick(day), lesson, "the day's lesson stays")
            XCTAssertEqual(progress.openedID(on: date(day, 23), calendar: calendar), lesson?.id)
            XCTAssertNil(progress.openedID(on: date(day + 1, 0), calendar: calendar))
        }
        XCTAssertEqual(ids, ["grammar:a", "grammar:b", "grammar:c"])
        XCTAssertNotNil(pick(4))
        XCTAssertNil(TodayLesson.pick(course: [], points: [], progress: progress, now: date(4), calendar: calendar))
    }

    func testProgressRoundTrips() {
        var progress = TodayProgress()
        progress.open(.grammar(point("a", .n5)), now: date(1))
        XCTAssertEqual(TodayProgress(rawValue: progress.rawValue), progress)
        XCTAssertEqual(TodayProgress(rawValue: "nonsense"), TodayProgress())
    }
}
