import Foundation

/// What a review card is about. Raw values are stored, and in
/// `kotobako://practice/<deck>` links: never rename one.
public enum ReviewDeck: String, CaseIterable, Sendable {
    /// `subject` is the kanji itself.
    case kanji
    /// A form of a verb, from the verb quiz; `subject` is `ReviewCard.ID.verbForm(verb:form:)`'s.
    case verbs
    /// A counter question from the counter quiz; see `ReviewCard.ID.counter`.
    case counters
    /// A word joined to a grammar pattern, from the connection quiz; see `ReviewCard.ID.connection`.
    case connections

    /// The decks that quiz answers fill (`ReviewStore.record`), in the order Today starts them.
    public static let quizDecks: [ReviewDeck] = [.verbs, .counters, .connections]
}

/// How far along a card is, for showing progress.
public enum ReviewStage: Int, CaseIterable, Sendable {
    case new, learning, gettingThere, known
}

/// One thing the learner reviews at growing intervals, and when it is next due.
public struct ReviewCard: Equatable, Sendable, Identifiable {
    public struct ID: Hashable, Sendable {
        public let deck: ReviewDeck
        public let subject: String

        public init(deck: ReviewDeck, subject: String) {
            self.deck = deck
            self.subject = subject
        }
    }

    public let id: ID
    /// Index into `ReviewSchedule.intervals`.
    public internal(set) var step: Int
    /// The start of the day the card is due, so everything due on a day is ready from its morning.
    public internal(set) var due: Date
    public let addedAt: Date
    public internal(set) var reviewedAt: Date?

    init(id: ID, step: Int, due: Date, addedAt: Date, reviewedAt: Date? = nil) {
        self.id = id
        self.step = step
        self.due = due
        self.addedAt = addedAt
        self.reviewedAt = reviewedAt
    }

    /// A card for something just learned: first reviewed the next day.
    public init(id: ID, learnedAt now: Date, calendar: Calendar = .current) {
        self.init(id: id, step: 0, due: ReviewSchedule.due(afterStep: 0, from: now, calendar: calendar), addedAt: now)
    }

    public var stage: ReviewStage { ReviewSchedule.stage(ofStep: step) }

    public func isDue(at now: Date) -> Bool { due <= now }

    /// The card after a review: a pass moves it one step up; a miss moves it two steps back and
    /// brings it back the next day, whatever that step's interval.
    public func reviewed(passed: Bool, at now: Date, calendar: Calendar = .current) -> ReviewCard {
        var card = self
        card.step = passed ? min(step + 1, ReviewSchedule.intervals.count - 1) : max(step - 2, 0)
        card.due = ReviewSchedule.due(afterStep: passed ? card.step : 0, from: now, calendar: calendar)
        card.reviewedAt = now
        return card
    }
}

/// The review intervals. Every deck uses the same ones.
public enum ReviewSchedule {
    /// Days until the next review, by step.
    public static let intervals = [1, 3, 7, 14, 30, 90, 180]

    static func due(afterStep step: Int, from now: Date, calendar: Calendar) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: intervals[step], to: today) ?? today
    }

    static func stage(ofStep step: Int) -> ReviewStage {
        switch step {
        case ..<1: .new
        case 1...2: .learning
        case 3...4: .gettingThere
        default: .known
        }
    }
}
