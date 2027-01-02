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

    /// Schedules a verb form from an answer in the verb quiz, whichever topic asked it. A form joins when it
    /// is missed (or timed out); one answered right without a card needs no review. A right answer counts
    /// only when the card is due. A miss always counts, unless the form is back by tomorrow anyway, so missing
    /// it again the same day takes nothing more away. Attempts of other kinds are ignored.
    public func record(_ attempt: QuizAttempt) {
        guard attempt.kind.isVerbQuestion else { return }
        let id = ReviewCard.ID.verbForm(verb: attempt.subject, form: attempt.formID)
        guard attempt.outcome.isMiss else {
            review(id, passed: true, now: attempt.date)
            return
        }
        guard let card = byID[id] else {
            learn(id, now: attempt.date)
            return
        }
        let missed = card.reviewed(passed: false, at: attempt.date, calendar: calendar)
        if card.isDue(at: attempt.date) || missed.due < card.due { keep(missed) }
    }

    /// Forgets a whole deck.
    public func removeAll(in deck: ReviewDeck) {
        for card in cards(in: deck) { remove(card.id) }
    }

    /// Stops reviewing it and forgets its progress.
    public func remove(_ id: ReviewCard.ID) {
        byID[id] = nil
        try? persisting.delete(id)
    }

    @discardableResult
    private func keep(_ card: ReviewCard) -> ReviewCard {
        byID[card.id] = card
        try? persisting.save(card)
        return card
    }
}
