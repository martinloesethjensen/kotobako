import Foundation

/// Everything that is due now, over all decks, ready to ask. Only what the given data (the visible levels)
/// can still ask about counts.
public struct ReviewQueue: Sendable {
    public let verbs: [VerbReview]
    public let counters: [CounterQuestion]
    public let connections: [ConnectionQuestion]
    public let kanji: [KanjiEntry]
    /// When the next card that isn't due yet comes back.
    public let nextDue: Date?
    /// When each card in the quiz decks is due, whether now or later; for the Review reminder.
    public let quizDue: [Date]

    /// - Parameters:
    ///   - cards: a deck's cards, the longest waiting first.
    ///   - kanji: every kanji; empty until the kanji data has loaded.
    public init(
        cards: (ReviewDeck) -> [ReviewCard], verbs: [Verb], points: [GrammarPoint], words: [Word],
        counters: [Counter], groups: [CounterGroup], kanji: [KanjiEntry], now: Date
    ) {
        let verbReviews = VerbReview.reviews(cards(.verbs), among: verbs)
        let counterIDs = Set(counters.map(\.id))
        let counterCards = cards(.counters).filter { $0.id.counter.map { counterIDs.contains($0.id) } == true }
        let formIDs = Set(points.flatMap { point in
            GrammarSlot.allCases.map { ConnectionQuestion.attemptFormID(grammarID: point.id, slot: $0) }
        })
        let connectionCards = cards(.connections).filter { $0.id.connection.map { formIDs.contains($0.form) } == true }
        let kanjiCards = cards(.kanji)
        let byCharacter = kanjiCards.isEmpty ? [:]
            : Dictionary(kanji.map { (String($0.character), $0) }, uniquingKeysWith: { first, _ in first })

        func due(_ cards: [ReviewCard]) -> [ReviewCard] { cards.filter { $0.isDue(at: now) } }
        self.verbs = verbReviews.due(at: now)
        self.counters = buildCounterQuestions(reviewing: due(counterCards), counters: counters, groups: groups)
        self.connections = buildConnectionQuestions(reviewing: due(connectionCards), points: points, verbs: verbs, words: words)
        self.kanji = due(kanjiCards).compactMap { byCharacter[$0.id.subject] }
        quizDue = (verbReviews.map(\.card) + counterCards + connectionCards).map(\.due)
        nextDue = (quizDue + kanjiCards.filter { byCharacter[$0.id.subject] != nil }.map(\.due)).filter { $0 > now }.min()
    }

    public func count(_ deck: ReviewDeck) -> Int {
        switch deck {
        case .verbs: verbs.count
        case .counters: counters.count
        case .connections: connections.count
        case .kanji: kanji.count
        }
    }

    /// The decks with something due, in the order Today starts them.
    public var decks: [ReviewDeck] { (ReviewDeck.quizDecks + [.kanji]).filter { count($0) > 0 } }
    public var count: Int { decks.reduce(0) { $0 + count($1) } }
}
