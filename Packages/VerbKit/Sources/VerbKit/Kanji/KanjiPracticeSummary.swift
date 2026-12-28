import Foundation

extension ReviewCard.ID {
    public static func kanji(_ character: Character) -> Self { Self(deck: .kanji, subject: String(character)) }
}

/// What the practice page shows: the kanji to review now, new ones to learn and how far the rest are.
public struct KanjiPracticeSummary: Equatable, Sendable {
    /// How many new kanji are learned at a time.
    public static let newPerRound = 3

    /// Every kanji being practised, the longest waiting first.
    public let practised: [KanjiEntry]
    /// Those to review now.
    public let due: [KanjiEntry]
    /// The next day something is due, when nothing is now, and how many kanji that day.
    public let nextDue: Date?
    public let nextCount: Int
    public let stages: [ReviewStage: Int]
    /// Favourites not practised yet, in school order.
    public let new: [KanjiEntry]

    /// - Parameters:
    ///   - cards: the kanji deck, the longest waiting first. A card without data is left out.
    ///   - entries: every kanji, in school order.
    public init(cards: [ReviewCard], entries: [KanjiEntry], favourites: FavouriteKanji, now: Date) {
        let byCharacter = Dictionary(entries.map { (String($0.character), $0) }, uniquingKeysWith: { first, _ in first })
        let known = cards.compactMap { card in byCharacter[card.id.subject].map { (card: card, entry: $0) } }
        practised = known.map(\.entry)
        due = known.filter { $0.card.isDue(at: now) }.map(\.entry)
        let next = due.isEmpty ? known.map(\.card.due).min() : nil
        nextDue = next
        nextCount = known.filter { $0.card.due == next }.count
        stages = Dictionary(known.map { ($0.card.stage, 1) }, uniquingKeysWith: +)
        let taken = Set(practised.map(\.character))
        new = entries.filter { favourites.contains($0.character) && !taken.contains($0.character) }
    }

    /// How many questions the due kanji make.
    public var dueQuestionCount: Int { due.reduce(0) { $0 + KanjiPracticeModel.questions(for: $1).count } }
}
