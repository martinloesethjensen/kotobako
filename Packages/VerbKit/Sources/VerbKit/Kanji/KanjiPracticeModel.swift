import Foundation
import Observation

/// Runs one round of kanji practice: each kanji's meaning and reading, typed. A missed question comes back
/// a little later until it is answered, so a round ends with everything right once.
///
/// `schedule` is called once per kanji: as soon as one of its questions is missed (`false`), or when all of
/// them were right the first time (`true`). A round left halfway therefore changes only the kanji it settled.
/// The first answer to each question goes into quiz history as a `.kanji` attempt.
@Observable
public final class KanjiPracticeModel {
    public struct Question: Hashable, Sendable {
        public let character: Character
        public let ask: KanjiAsk
    }

    public struct Answer: Equatable, Sendable {
        /// As typed; empty for "I don't know".
        public let text: String
        public fileprivate(set) var isRight: Bool
        /// A kanji the learner also practises that does have the reading they typed.
        public let mixedUpWith: Character?
    }

    public struct Result: Equatable, Sendable, Identifiable {
        public let entry: KanjiEntry
        public let passed: Bool
        /// The kanji's card after this round; nil when the round doesn't count (practising missed ones again).
        public let card: ReviewCard?
        public var id: Character { entry.character }
    }

    /// Kanji are asked a few at a time, so leaving early leaves few of them half done.
    private static let groupSize = 5
    /// How many other questions come before a missed one returns.
    private static let returnsAfter = 3

    public let entries: [KanjiEntry]
    public let questionCount: Int
    /// Questions answered right the first time, with the one on screen as soon as it is answered.
    public var score: Int {
        guard let question, answer?.isRight == true, !asked.contains(question) else { return rightCount }
        return rightCount + 1
    }
    private var rightCount = 0
    /// Questions finished: answered right, at whichever try.
    public private(set) var doneCount = 0
    public private(set) var answer: Answer?
    /// The last text typed was not an answer to this question; see `KanjiAnswerChecker.Verdict.unreadable`.
    public private(set) var isUnreadable = false
    /// Each finished kanji, in the order they were finished.
    public private(set) var results: [Result] = []

    private var queue: [Question]
    private var asked: Set<Question> = []
    private var missed: Set<Character> = []
    private var cards: [Character: ReviewCard] = [:]
    private var isCommitted = false

    private let byCharacter: [Character: KanjiEntry]
    private let practised: [KanjiEntry]
    private let checker: KanjiAnswerChecker
    private let schedule: (Character, Bool) -> ReviewCard?
    private let recorder: (QuizAttempt) -> Void
    private let now: () -> Date

    /// - Parameter practised: kanji the learner reviews, to name one they mixed up.
    public init(
        entries: [KanjiEntry], practised: [KanjiEntry] = [], checker: KanjiAnswerChecker,
        schedule: @escaping (Character, Bool) -> ReviewCard? = { _, _ in nil },
        recorder: @escaping (QuizAttempt) -> Void = { _ in },
        now: @escaping () -> Date = Date.init, shuffles: Bool = true
    ) {
        self.entries = entries
        self.practised = practised
        self.checker = checker
        self.schedule = schedule
        self.recorder = recorder
        self.now = now
        byCharacter = Dictionary(entries.map { ($0.character, $0) }, uniquingKeysWith: { first, _ in first })
        let order = shuffles ? entries.shuffled() : entries
        let questions = stride(from: 0, to: order.count, by: Self.groupSize).flatMap { start in
            let group = order[start..<min(start + Self.groupSize, order.count)].flatMap(Self.questions)
            return shuffles ? group.shuffled() : group
        }
        queue = questions
        questionCount = questions.count
    }

    /// What can be asked about a kanji: its meaning and its reading, each if the data has one.
    public static func questions(for entry: KanjiEntry) -> [Question] {
        var asks: [KanjiAsk] = []
        if !entry.meanings.isEmpty { asks.append(.meaning) }
        if !entry.on.isEmpty || !entry.kun.isEmpty { asks.append(.reading) }
        return asks.map { Question(character: entry.character, ask: $0) }
    }

    public var question: Question? { queue.first }
    public var entry: KanjiEntry? { question.flatMap { byCharacter[$0.character] } }
    public var isFinished: Bool { queue.isEmpty }
    /// Whether "Next" shows the results.
    public var isLast: Bool { queue.count == 1 && answer?.isRight == true }

    /// The text changed, so the hint about the last one is out of date.
    public func edited() {
        if isUnreadable { isUnreadable = false }
    }

    public func submit(_ text: String) {
        guard answer == nil, let question, let entry else { return }
        switch checker.check(text, for: question.ask, of: entry) {
        case .unreadable:
            isUnreadable = true
        case .right:
            settle(Answer(text: text, isRight: true, mixedUpWith: nil))
        case .wrong:
            let other = question.ask == .reading
                ? practised.first { $0.character != entry.character && KanjiAnswerChecker.isReading(text, of: $0) }
                : nil
            settle(Answer(text: text, isRight: false, mixedUpWith: other?.character))
        }
    }

    /// "I don't know": a miss.
    public func giveUp() {
        guard answer == nil, question != nil else { return }
        settle(Answer(text: "", isRight: false, mixedUpWith: nil))
    }

    /// Whether the learner may overrule a miss: only a typed meaning, as the data lists at most three.
    public var canCountAsRight: Bool {
        question?.ask == .meaning && answer.map { !$0.isRight && !$0.text.isEmpty } == true && !isCommitted
    }

    public func countAsRight() {
        if canCountAsRight { answer?.isRight = true }
    }

    public func advance() {
        guard answer != nil, let question else { return }
        commit()
        queue.removeFirst()
        if answer?.isRight == true {
            doneCount += 1
            if !queue.contains(where: { $0.character == question.character }), let entry = byCharacter[question.character] {
                results.append(Result(
                    entry: entry, passed: !missed.contains(question.character), card: cards[question.character]
                ))
            }
        } else {
            queue.insert(question, at: min(Self.returnsAfter, queue.count))
        }
        answer = nil
        isCommitted = false
    }

    /// Saves the answer on screen. `advance` does it; call it when the round is left before that.
    public func commit() {
        guard let answer, !isCommitted, let question else { return }
        isCommitted = true
        if asked.insert(question).inserted {
            if answer.isRight { rightCount += 1 }
            recorder(QuizAttempt(
                subject: String(question.character), formID: question.ask.rawValue, kind: .kanji,
                outcome: answer.isRight ? .correct : .wrong, date: now()
            ))
        }
        if !answer.isRight {
            if missed.insert(question.character).inserted {
                cards[question.character] = schedule(question.character, false)
            }
        } else if !missed.contains(question.character),
                  !queue.dropFirst().contains(where: { $0.character == question.character }) {
            cards[question.character] = schedule(question.character, true)
        }
    }

    private func settle(_ answer: Answer) {
        self.answer = answer
        isUnreadable = false
    }
}
