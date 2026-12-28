import Foundation
import SwiftData

/// One card the learner reviews. A new table, so adding it to the schema is a lightweight migration.
@Model
public final class ReviewCardEntity {
    public var deckRaw: String
    public var subject: String
    public var step: Int
    public var due: Date
    public var addedAt: Date
    public var reviewedAt: Date?

    init(_ card: ReviewCard) {
        deckRaw = card.id.deck.rawValue
        subject = card.id.subject
        step = card.step
        due = card.due
        addedAt = card.addedAt
        reviewedAt = card.reviewedAt
    }

    func update(to card: ReviewCard) {
        step = card.step
        due = card.due
        reviewedAt = card.reviewedAt
    }

    /// nil for a deck this build doesn't know; callers skip such rows.
    func toCard() -> ReviewCard? {
        guard let deck = ReviewDeck(rawValue: deckRaw) else { return nil }
        return ReviewCard(
            id: ReviewCard.ID(deck: deck, subject: subject),
            step: min(max(step, 0), ReviewSchedule.intervals.count - 1),
            due: due, addedAt: addedAt, reviewedAt: reviewedAt
        )
    }
}
