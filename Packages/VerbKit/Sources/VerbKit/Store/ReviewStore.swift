import Foundation
import Observation

/// The learner's review cards. Like quiz history, a failed save never interrupts practice.
@MainActor
@Observable
public final class ReviewStore {
    private var byID: [ReviewCard.ID: ReviewCard]

    private let persisting: ReviewCardPersisting
    private let calendar: Calendar

    public init(persisting: ReviewCardPersisting, calendar: Calendar = .current) {
        self.persisting = persisting
        self.calendar = calendar
        byID = Dictionary(((try? persisting.loadAll()) ?? []).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    }

    public func card(_ id: ReviewCard.ID) -> ReviewCard? { byID[id] }

    /// A deck's cards, the longest waiting first.
    public func cards(in deck: ReviewDeck) -> [ReviewCard] {
        byID.values.filter { $0.id.deck == deck }
            .sorted { ($0.due, $0.addedAt, $0.id.subject) < ($1.due, $1.addedAt, $1.id.subject) }
    }

    /// Starts reviewing something just learned. A card that is already there keeps its place.
    @discardableResult
    public func learn(_ id: ReviewCard.ID, now: Date = Date()) -> ReviewCard {
        if let card = byID[id] { return card }
        return keep(ReviewCard(id: id, learnedAt: now, calendar: calendar))
    }

    /// Records a review of a card that is due. Practising one early changes nothing.
    @discardableResult
    public func review(_ id: ReviewCard.ID, passed: Bool, now: Date = Date()) -> ReviewCard? {
        guard let card = byID[id] else { return nil }
        guard card.isDue(at: now) else { return card }
        return keep(card.reviewed(passed: passed, at: now, calendar: calendar))
    }

    /// Stops reviewing it and forgets its progress.
    public func remove(_ id: ReviewCard.ID) {
        byID[id] = nil
        try? persisting.delete(id)
    }

    private func keep(_ card: ReviewCard) -> ReviewCard {
        byID[card.id] = card
        try? persisting.save(card)
        return card
    }
}
