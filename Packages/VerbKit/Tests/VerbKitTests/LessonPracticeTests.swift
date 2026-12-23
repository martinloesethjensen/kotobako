import XCTest
@testable import VerbKit

final class LessonPracticeTests: XCTestCase {
    private func verb(_ dict: String, jlpt: JLPTLevel? = .n5, examples: [VerbExample] = []) -> Verb {
        let stem = String(dict.dropLast())
        let forms = VerbForms(
            masuPos: stem + "ます", masuNeg: stem + "ません", masuPast: stem + "ました",
            masuPastNeg: stem + "ませんでした", te: stem + "て", shortPos: dict, shortNeg: stem + "ない",
            shortPast: stem + "た", shortPastNeg: stem + "なかった"
        )
        return Verb(type: .ru, label: "Ru-verb", dict: dict, kanji: nil, meaning: "m",
                    description: "", jlpt: jlpt, forms: forms, examples: examples)
    }

    private var taberu: Verb { verb("たべる") }
    private var neru: Verb { verb("ねる") }

    private func blankedVerb(_ dict: String) -> Verb {
        verb(dict, examples: [VerbExample(
            id: "ex-\(dict)", form: .masuPos, jp: "パンをたべます。", en: "e",
            particleBlanks: [ParticleBlank(particle: "を", at: 2)]
        )])
    }

    private var word: Word {
        Word(wordClass: .naAdjective, dict: "しずか", meaning: "m", description: "", forms: Conjugations([
            "short_pos": "しずかだ", "short_neg": "しずかじゃない", "stem": "しずか", "te": "しずかで",
        ]))
    }

    private func point(_ id: String, rules: [AttachmentRule] = [], blanks: Bool = false) -> GrammarPoint {
        let example = GrammarExample(
            id: "ex-\(id)", jp: "京都に住んでいます。", en: "e",
            particleBlanks: blanks ? [ParticleBlank(particle: "に", at: 2)] : []
        )
        return GrammarPoint(
            id: id, title: id, summary: "", usages: [GrammarUsage(heading: "h", explanation: "e", examples: [example])],
            attachment: rules, conjugations: [], pitfalls: [], related: []
        )
    }

    private var verbRule: AttachmentRule {
        AttachmentRule(wordClass: .verb, pattern: "p", example: "e", slots: [.plainPast], then: "ほうがいいです")
    }

    private func counter(_ id: String, readable: Bool = true) -> Counter {
        Counter(
            id: id, counter: id, reading: "r", meaning: "m", jlpt: .n5, sound: "none", symbol: "circle",
            readings: readable ? ["1": ["いち\(id)"], "2": ["に\(id)"], "3": ["さん\(id)"]] : [:]
        )
    }

    private func item(_ kind: ItemKind, _ id: String) -> ItemRef { ItemRef(kind: kind, id: id) }

    private func options(
        _ items: [ItemRef], verbs: [Verb] = [], words: [Word] = [], grammar: [GrammarPoint] = [],
        counters: [Counter] = [], levels: LevelSettings = LevelSettings()
    ) -> [LessonPracticeOption] {
        LessonPractice.options(for: items, verbs: verbs, words: words, grammar: grammar,
                               counters: counters, levels: levels)
    }

    // MARK: Options

    func testVerbsOnlyGivesVerbForms() {
        XCTAssertEqual(options([item(.verb, "たべる")], verbs: [neru, taberu]),
                       [.verbForms(verbIDs: ["たべる"])])
    }

    func testGrammarWithBlanksGivesParticles() {
        XCTAssertEqual(options([.grammar("ni")], grammar: [point("ni", blanks: true)]),
                       [.particles(grammarIDs: ["ni"], verbIDs: [])])
    }

    func testAVerbWithBlanksGivesParticlesToo() {
        XCTAssertEqual(
            options([item(.verb, "たべる")], verbs: [blankedVerb("たべる")]),
            [.verbForms(verbIDs: ["たべる"]), .particles(grammarIDs: [], verbIDs: ["たべる"])]
        )
    }

    func testGrammarWithoutConnectionsGivesNoConnections() {
        let tagOnly = point("teiru", rules: [AttachmentRule(wordClass: .verb, pattern: "p", example: "e", slots: [.te])])
        XCTAssertEqual(options([.grammar("teiru")], verbs: [taberu], grammar: [tagOnly]), [])
    }

    func testWordsAndExamplesGiveNothing() {
        let items = [item(.word, "しずか"), ItemRef(kind: .example, id: "ex-たべる", source: .verbs)]
        XCTAssertEqual(options(items, verbs: [blankedVerb("たべる")], words: [word]), [])
        XCTAssertEqual(options([]), [])
    }

    func testOrderIsVerbsParticlesConnectionsCounters() {
        let items = [item(.counter, "hon"), .grammar("g"), item(.verb, "ねる"), item(.verb, "たべる")]
        XCTAssertEqual(
            options(items, verbs: [taberu, neru], grammar: [point("g", rules: [verbRule], blanks: true)],
                    counters: [counter("hon")]),
            [
                .verbForms(verbIDs: ["ねる", "たべる"]),
                .particles(grammarIDs: ["g"], verbIDs: []),
                .connections(grammarIDs: ["g"]),
                .counters(counterIDs: ["hon"]),
            ]
        )
    }

    func testOnlyContributingItemsAreListedOnce() {
        let grammar = [point("plain"), point("ni", blanks: true), point("hou", rules: [verbRule])]
        let items: [ItemRef] = [
            .grammar("plain"), .grammar("ni"), .grammar("ni"), .grammar("hou"), .grammar("hou"),
            .grammar("missing"), item(.counter, "mute"), item(.counter, "hon"), item(.counter, "hon"),
            item(.verb, "missing"), item(.verb, "たべる"), item(.verb, "たべる"),
        ]
        XCTAssertEqual(
            options(items, verbs: [taberu], grammar: grammar,
                    counters: [counter("mute", readable: false), counter("hon")]),
            [
                .verbForms(verbIDs: ["たべる"]),
                .particles(grammarIDs: ["ni"], verbIDs: []),
                .connections(grammarIDs: ["hou"]),
                .counters(counterIDs: ["hon"]),
            ]
        )
    }

    func testLevelsFilterOnlyTheConnectionMaterial() {
        let hideN5 = LevelSettings(hidden: [.n5])
        let items: [ItemRef] = [item(.verb, "たべる"), .grammar("g")]
        XCTAssertEqual(
            options(items, verbs: [taberu], grammar: [point("g", rules: [verbRule])], levels: hideN5),
            [.verbForms(verbIDs: ["たべる"])],
            "the lesson's own N5 verb is practised; no verb is left to build connections with"
        )
    }

    /// Only one verb in many has the form the rule spells out, so a random draw usually misses it.
    func testAvailabilityAndTheQuizNeverFlap() {
        var eligible = taberu
        eligible.forms.masuVolitional = "たべましょう"
        let others = "あいうえおかきくけこさしすせそたちつてとなにぬねのはひふへほ".map { verb("\($0)る") }
        let rule = AttachmentRule(wordClass: .verb, pattern: "p", example: "e", slots: [.stem], then: "ましょう")
        let grammar = [point("volitional", rules: [rule])]
        let verbs = others + [eligible]
        for _ in 0..<50 {
            XCTAssertEqual(options([.grammar("volitional")], verbs: verbs, grammar: grammar),
                           [.connections(grammarIDs: ["volitional"])])
            let questions = LessonPractice.connectionQuestions(
                grammarIDs: ["volitional"], grammar: grammar, verbs: verbs, words: [], levels: LevelSettings(), count: 1)
            XCTAssertEqual(questions.map(\.correct), ["たべましょう"])
        }
    }

    func testANaAdjectiveRuleWithAWordGivesConnections() {
        let rule = AttachmentRule(wordClass: .naAdjective, pattern: "p", example: "e", slots: [.plain], daToNa: true, then: "ので")
        let grammar = [point("node", rules: [rule])]
        XCTAssertEqual(options([.grammar("node")], words: [word], grammar: grammar), [.connections(grammarIDs: ["node"])])
        XCTAssertEqual(options([.grammar("node")], grammar: grammar), [], "nothing to conjugate without the word")
    }

    // MARK: Builders

    /// The random deal misses most of these; the quiz still asks every answer there is, up to the count.
    func testConnectionQuestionsFindEveryRareAnswerUpToTheCount() {
        let eligible = ["たべる", "ねる", "みる"].map { dict in
            var verb = verb(dict)
            verb.forms.masuVolitional = String(dict.dropLast()) + "ましょう"
            return verb
        }
        let others = "あいうえおかきくけこさしすせそたちつてとなにぬのはひふへほ".map { verb("\($0)る") }
        let rule = AttachmentRule(wordClass: .verb, pattern: "p", example: "e", slots: [.stem], then: "ましょう")
        for _ in 0..<50 {
            func answers(_ count: Int) -> [String] {
                LessonPractice.connectionQuestions(
                    grammarIDs: ["volitional"], grammar: [point("volitional", rules: [rule])],
                    verbs: others + eligible, words: [], levels: LevelSettings(), count: count).map(\.correct)
            }
            XCTAssertEqual(answers(5).sorted(), ["たべましょう", "ねましょう", "みましょう"])
            XCTAssertEqual(Set(answers(2)).count, 2)
        }
    }

    func testVerbQuestionsAskOnlyTheGivenVerbsUpToTheCount() {
        let questions = LessonPractice.verbQuestions(verbIDs: ["ねる"], verbs: [taberu, neru], count: 4)
        XCTAssertEqual(questions.count, 4)
        XCTAssertTrue(questions.allSatisfy { $0.verb.id == "ねる" })
        XCTAssertTrue(LessonPractice.verbQuestions(verbIDs: ["ねる"], verbs: [neru], count: 0).isEmpty)
    }

    func testParticleQuestionsStayInTheLessonAndLinkToAnyParticleLesson() {
        var teaches = point("particle-ni")
        teaches.topic = .particles
        teaches.title = "に"
        let grammar = [point("a", blanks: true), point("b", blanks: true), teaches]
        let questions = LessonPractice.particleQuestions(
            grammarIDs: ["a"], verbIDs: ["たべる"], grammar: grammar,
            verbs: [blankedVerb("たべる"), blankedVerb("ねる")], count: 10)
        XCTAssertEqual(Set(questions.map(\.blankID)), ["ex-a#0", "ex-たべる#0"])
        XCTAssertEqual(questions.first { $0.blankID == "ex-a#0" }?.source, .grammar("particle-ni"))
        XCTAssertEqual(LessonPractice.particleQuestions(
            grammarIDs: ["a"], verbIDs: ["たべる"], grammar: grammar, verbs: [blankedVerb("たべる")], count: 1).count, 1)
        XCTAssertTrue(LessonPractice.particleQuestions(
            grammarIDs: ["a"], verbIDs: [], grammar: grammar, verbs: [], count: 0).isEmpty)
    }

    func testConnectionQuestionsUseOnlyTheGivenPoints() {
        let other = AttachmentRule(wordClass: .verb, pattern: "p", example: "e", slots: [.te], then: "ください")
        let grammar = [point("hou", rules: [verbRule]), point("kudasai", rules: [other])]
        let questions = LessonPractice.connectionQuestions(
            grammarIDs: ["hou"], grammar: grammar, verbs: [taberu, neru], words: [], levels: LevelSettings(), count: 1)
        XCTAssertEqual(questions.map(\.grammarID), ["hou"])
        XCTAssertTrue(LessonPractice.connectionQuestions(
            grammarIDs: ["hou"], grammar: grammar, verbs: [taberu], words: [], levels: LevelSettings(), count: 0).isEmpty)
    }

    func testCounterQuestionsCombineTheLessonsCountersUpToTheCount() {
        let counters = [counter("hon"), counter("mai"), counter("hai")]
        let all = LessonPractice.counterQuestions(counterIDs: ["hon", "mai"], counters: counters, count: 20)
        XCTAssertEqual(all.count, 6)
        XCTAssertEqual(Set(all.map(\.counterID)), ["hon", "mai"])
        XCTAssertTrue(all.allSatisfy { $0.kind == .counterReading })
        XCTAssertEqual(LessonPractice.counterQuestions(counterIDs: ["hon", "mai"], counters: counters, count: 4).count, 4)
        XCTAssertTrue(LessonPractice.counterQuestions(counterIDs: ["hon"], counters: counters, count: 0).isEmpty)
        XCTAssertTrue(LessonPractice.counterQuestions(counterIDs: ["hon"], counters: counters, count: -1).isEmpty)
    }
}
