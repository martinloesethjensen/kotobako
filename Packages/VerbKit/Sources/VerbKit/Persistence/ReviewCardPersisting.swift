import Foundation
import SwiftData

@MainActor
public protocol ReviewCardPersisting {
    func loadAll() throws -> [ReviewCard]
    /// Adds the card, or replaces the one with its id.
    func save(_ card: ReviewCard) throws
    func delete(_ id: ReviewCard.ID) throws
}

@MainActor
public final class SwiftDataReviewCardPersisting: ReviewCardPersisting {
    private let modelContext: ModelContext

    public init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    public func loadAll() throws -> [ReviewCard] {
        try modelContext.fetch(FetchDescriptor<ReviewCardEntity>()).compactMap { $0.toCard() }
    }

    public func save(_ card: ReviewCard) throws {
        if let row = try rows(card.id).first {
            row.update(to: card)
        } else {
            modelContext.insert(ReviewCardEntity(card))
        }
        try modelContext.save()
    }

    public func delete(_ id: ReviewCard.ID) throws {
        for row in try rows(id) { modelContext.delete(row) }
        try modelContext.save()
    }

    private func rows(_ id: ReviewCard.ID) throws -> [ReviewCardEntity] {
        let deck = id.deck.rawValue
        let subject = id.subject
        return try modelContext.fetch(FetchDescriptor<ReviewCardEntity>(
            predicate: #Predicate { $0.deckRaw == deck && $0.subject == subject }
        ))
    }
}
