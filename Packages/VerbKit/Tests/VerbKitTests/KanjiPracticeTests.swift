import XCTest
@testable import VerbKit

final class KanjiPracticeTests: XCTestCase {
    private let eat = KanjiEntry(character: "食", strokes: [], on: ["ショク", "ジキ"], kun: ["く.う", "た.べる", "-は.む"],
                                 meanings: ["eat", "food"])
    private let drink = KanjiEntry(character: "飲", strokes: [], on: ["イン"], kun: ["の.む"], meanings: ["drink", "smoke"])
    private let right = KanjiEntry(character: "右", strokes: [], on: ["ウ"], kun: ["みぎ"], meanings: ["right"])
    private let light = KanjiEntry(character: "光", strokes: [], on: ["コウ"], kun: ["ひかり"], meanings: ["light", "ray"])
    private let fall = KanjiEntry(character: "墜", strokes: [], on: ["ツイ"], meanings: ["crash", "fall (down)"])
    private let next = KanjiEntry(character: "続", strokes: [], on: ["ゾク"], kun: ["つづ.く"], meanings: ["continue", "series"])

    private var checker: KanjiAnswerChecker { KanjiAnswerChecker(entries: [eat, drink, right, light, fall, next]) }

    // MARK: Romaji

    func testTypingTurnsRomajiIntoKana() {
        var text = ""
        var steps: [String] = []
        for letter in "taberu" {
            text = Romaji.typing(text + String(letter))
            steps.append(text)
        }
        XCTAssertEqual(steps, ["t", "た", "たb", "たべ", "たべr", "たべる"])
    }

    private func type(_ letters: String) -> String {
        letters.reduce("") { Romaji.typing($0 + String($1)) }
    }

    func testTypingAnNWaits() {
        XCTAssertEqual(type("in"), "いn")
        XCTAssertEqual(type("ina"), "いな")
        XCTAssertEqual(type("konna"), "こんな")
        XCTAssertEqual(type("konnna"), "こんな")
        XCTAssertEqual(type("shinbun"), "しんぶn")
        XCTAssertEqual(type("kin'en"), "きんえn")
        XCTAssertEqual(type("kin’en"), "きんえn")
        XCTAssertEqual(type("nyuu"), "にゅう")
        XCTAssertEqual(type("gakkou"), "がっこう")
        XCTAssertEqual(type("たべる"), "たべる")
        XCTAssertEqual(type("q"), "q")
    }

    func testFinishedNeedsAllOfIt() {
        XCTAssertEqual(Romaji.finished("いn"), "いん")
        XCTAssertEqual(Romaji.finished("shoku"), "しょく")
        XCTAssertEqual(Romaji.finished("たべる"), "たべる")
        XCTAssertNil(Romaji.finished("たb"))
        XCTAssertNil(Romaji.finished("eat"))
    }

    // MARK: Answers

    func testReadings() {
        for answer in ["shoku", "ショク", "しょく", "ta", "たべる", "taberu", "た.べる", "hamu", " じき "] {
            XCTAssertEqual(checker.check(answer, for: .reading, of: eat), .right, answer)
        }
        for answer in ["いん", "たべ", "しょ"] {
            XCTAssertEqual(checker.check(answer, for: .reading, of: eat), .wrong, answer)
        }
        for answer in ["", "eat", "tabes", "食", "た1"] {
            XCTAssertEqual(checker.check(answer, for: .reading, of: eat), .unreadable, answer)
        }
        XCTAssertEqual(checker.check("tsuzuku", for: .reading, of: next), .right)
        XCTAssertEqual(checker.check("つづく", for: .reading, of: next), .right)
    }

    func testMeanings() {
        for (answer, entry) in [("eat", eat), ("To Eat", eat), ("the food", eat), ("foods", eat), ("drnik", drink),
                                ("contineu", next), ("fall", fall), ("fall down", fall)] {
            XCTAssertEqual(checker.check(answer, for: .meaning, of: entry), .right, answer)
        }
        // "light" is one letter from "right" but another kanji's meaning; short words forgive nothing.
        for (answer, entry) in [("light", right), ("ear", eat), ("drink", eat)] {
            XCTAssertEqual(checker.check(answer, for: .meaning, of: entry), .wrong, answer)
        }
        for answer in ["", "たべる", "shoku", "taberu"] {
            XCTAssertEqual(checker.check(answer, for: .meaning, of: eat), .unreadable, answer)
        }
    }

    /// Every kanji in the shipped data can be answered with what its page shows.
    func testEveryShippedKanjiAcceptsItsOwnAnswers() throws {
        let data = try Data(contentsOf: FormsJSON.repoRoot.appendingPathComponent("data/kanji.json"))
        let entries = try Array(KanjiDataFile.decode(data).entries.values)
        let checker = KanjiAnswerChecker(entries: entries)
        for entry in entries {
            XCTAssertEqual(KanjiPracticeModel.questions(for: entry).count, 2, String(entry.character))
            for reading in entry.on + entry.kun {
                XCTAssertEqual(checker.check(reading, for: .reading, of: entry), .right, "\(entry.character) \(reading)")
            }
            for meaning in entry.meanings {
                XCTAssertEqual(checker.check(meaning, for: .meaning, of: entry), .right, "\(entry.character) \(meaning)")
            }
        }
    }

    // MARK: Rounds

    private final class Log {
        var scheduled: [String] = []
        var attempts: [QuizAttempt] = []
    }

    private func model(_ entries: [KanjiEntry], practised: [KanjiEntry] = [], log: Log) -> KanjiPracticeModel {
        KanjiPracticeModel(
            entries: entries, practised: practised, checker: checker,
            schedule: { log.scheduled.append("\($0) \($1)"); return nil },
            recorder: { log.attempts.append($0) }, shuffles: false
        )
    }

    func testAKanjiPassesWhenBothAreRight() {
        let log = Log()
        let model = model([eat], log: log)
        model.submit("eat")
        XCTAssertFalse(model.isLast)
        model.advance()
        XCTAssertEqual(log.scheduled, [])
        model.submit("shoku")
        XCTAssertTrue(model.isLast)
        model.advance()
        XCTAssertTrue(model.isFinished)
        XCTAssertEqual(log.scheduled, ["食 true"])
        XCTAssertEqual(model.score, 2)
        XCTAssertEqual(model.results.map(\.passed), [true])
        XCTAssertEqual(log.attempts.map(\.formID), ["meaning", "reading"])
        XCTAssertEqual(log.attempts.map(\.kind), [.kanji, .kanji])
    }

    func testAMissComesBackAndSettlesTheKanjiOnce() {
        let log = Log()
        let model = model([eat, drink, right], log: log)
        model.submit("drink")
        model.advance()
        XCTAssertEqual(log.scheduled, ["食 false"])
        XCTAssertEqual(model.doneCount, 0)
        for answer in ["taberu", "drink", "nomu"] {
            model.submit(answer)
            model.advance()
        }
        XCTAssertEqual(model.question, .init(character: "食", ask: .meaning))
        model.giveUp()
        model.advance()
        for answer in ["right", "migi", "food"] {
            model.submit(answer)
            model.advance()
        }
        XCTAssertTrue(model.isFinished)
        XCTAssertEqual(log.scheduled, ["食 false", "飲 true", "右 true"])
        XCTAssertEqual(model.score, 5)
        XCTAssertEqual(model.doneCount, 6)
        XCTAssertEqual(log.attempts.count, 6)
        XCTAssertEqual(model.results.map(\.passed), [true, true, false])
    }

    func testLeavingKeepsTheAnswerOnScreen() {
        let log = Log()
        let model = model([eat], log: log)
        model.submit("drink")
        model.commit()
        model.commit()
        XCTAssertEqual(log.scheduled, ["食 false"])
        XCTAssertEqual(log.attempts.count, 1)
    }

    func testCountAsRightOnlyForATypedMeaning() {
        let log = Log()
        let model = model([eat], log: log)
        model.submit("meal")
        XCTAssertTrue(model.canCountAsRight)
        model.countAsRight()
        model.advance()
        model.submit("いん")
        XCTAssertFalse(model.canCountAsRight)
        model.advance()
        XCTAssertEqual(log.attempts.map(\.outcome), [.correct, .wrong])
    }

    func testTheScoreCountsAnAnswerAsSoonAsItIsShown() {
        let model = model([eat, drink], log: Log())
        model.submit("eat")
        XCTAssertEqual(model.score, 1)
        model.advance()
        XCTAssertEqual(model.score, 1)
        model.submit("shoku")
        XCTAssertEqual(model.score, 2)
        model.advance()
        model.submit("sip")
        XCTAssertEqual(model.score, 2)
        model.countAsRight()
        XCTAssertEqual(model.score, 3)
        model.commit()
        XCTAssertEqual(model.score, 3)
    }

    func testAnAnswerAtTheSecondTryDoesNotScore() {
        let model = model([eat], log: Log())
        model.giveUp()
        model.advance()
        model.submit("shoku")
        model.advance()
        model.submit("eat")
        XCTAssertEqual(model.score, 1)
    }

    /// A long list is cut to the first few, but never to hide just one.
    func testReadingPreview() {
        let readings = ["a", "b", "c", "d", "e", "f"]
        XCTAssertEqual(KanjiReading.preview(readings), ["a", "b", "c", "d"])
        XCTAssertEqual(KanjiReading.preview(Array(readings.prefix(5))), Array(readings.prefix(5)))
        XCTAssertEqual(KanjiReading.preview([]), [])
    }

    func testUnreadableIsNotAnAnswer() {
        let model = model([eat], log: Log())
        model.submit("たべる")
        XCTAssertTrue(model.isUnreadable)
        XCTAssertNil(model.answer)
        model.edited()
        XCTAssertFalse(model.isUnreadable)
    }

    func testAMixedUpReadingNamesThePractisedKanji() {
        let model = model([eat], practised: [eat, drink], log: Log())
        model.submit("eat")
        model.advance()
        model.submit("in")
        XCTAssertEqual(model.answer?.mixedUpWith, "飲")
    }
}
