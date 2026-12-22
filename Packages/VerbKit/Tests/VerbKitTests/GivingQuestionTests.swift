import XCTest
@testable import VerbKit

final class GivingQuestionTests: XCTestCase {
    private func all(_ kind: GivingScene.Kind = .gift) -> [GivingQuestion] {
        buildGivingQuestions(kind: kind, count: 100)
    }

    func testEveryQuestionHasASentenceAndItsAnswerAmongTwoPeople() {
        for kind in GivingScene.Kind.allCases {
            let questions = all(kind)
            // 3 verbs × 3 people, less くれる between outsiders, plus the omitted one, asked two ways.
            XCTAssertEqual(questions.count, 18)
            for question in questions {
                XCTAssertFalse(question.sentence.isEmpty)
                XCTAssertEqual(question.choices.count, 2)
                XCTAssertEqual(question.choices.filter(question.isCorrect).count, 1)
            }
        }
    }

    func testWhoGaveAndWhoReceived() {
        func answer(_ verb: GivingScene.Verb, _ asks: GivingQuestion.Asks) -> String {
            GivingQuestion(scene: GivingScene(kind: .gift, verb: verb, person: .family), asks: asks, choices: []).answer
        }
        XCTAssertEqual(answer(.ageru, .gave), "妹")
        XCTAssertEqual(answer(.ageru, .received), "田中さん")
        XCTAssertEqual(answer(.kureru, .gave), "田中さん")
        XCTAssertEqual(answer(.morau, .received), "妹")
    }

    func testALeftOutPersonIsAlwaysWatashiWithKureru() {
        let omitted = all().filter(\.scene.omitsPerson)
        XCTAssertEqual(omitted.count, 2)
        for question in omitted {
            XCTAssertEqual(question.sentence, "田中さんが花をくれました。")
            XCTAssertEqual(question.scene.person, .me)
            XCTAssertTrue(question.formID.hasSuffix(".omitted"))
        }
    }

    func testTheCountIsCappedAndNoQuestionRepeats() {
        XCTAssertEqual(buildGivingQuestions(kind: .gift, count: 10).count, 10)
        XCTAssertTrue(buildGivingQuestions(kind: .gift, count: 0).isEmpty)
        XCTAssertEqual(Set(all().map { $0.sentence + $0.asks.rawValue }).count, 18)
    }

    func testAnswersAreRecordedAndOnlyTheMissedCanBePractised() {
        var attempts: [QuizAttempt] = []
        let questions = Array(all().prefix(2))
        let model = GivingQuizModel(questions: questions, lessonID: "giving-receiving") { attempts.append($0) }
        model.choose(questions[0].answer)
        model.choose(questions[0].answer)
        model.advance()
        model.choose(questions[1].choices.first { !questions[1].isCorrect($0) }!)
        model.advance()
        XCTAssertTrue(model.finished)
        XCTAssertEqual(model.score, 1)
        XCTAssertEqual(model.missedQuestions.map(\.id), [questions[1].id])
        XCTAssertEqual(attempts.map(\.kind), [.giving, .giving])
        XCTAssertEqual(attempts.map(\.formID), questions.map(\.formID))
        XCTAssertEqual(attempts.map(\.outcome), [.correct, .wrong])
        XCTAssertFalse(QuizQuestionKind.giving.isVerbQuestion)
        XCTAssertFalse(QuizQuestionKind.giving.isCounter)
    }
}
