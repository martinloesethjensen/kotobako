import Foundation

extension ReviewCard.ID {
    /// A form of a verb, by `Verb.id` and form id. The form comes first: no form id has a slash.
    public static func verbForm(verb: String, form: String) -> Self {
        Self(deck: .verbs, subject: "\(form)/\(verb)")
    }

    /// The verb and form of a card in the verbs deck; nil for another deck.
    public var verbForm: (verb: String, form: String)? {
        guard deck == .verbs, let slash = subject.firstIndex(of: "/") else { return nil }
        return (String(subject[subject.index(after: slash)...]), String(subject[..<slash]))
    }
}

/// A verb form the learner reviews, with its card.
public struct VerbReview: Equatable, Sendable {
    public let card: ReviewCard
    public let verb: Verb
    public let form: QuizForm

    /// The cards about `verbs`, in the same order. One whose verb or form the data no longer has is left out,
    /// and so is a verb missing from `verbs` (a hidden level, or not a favourite).
    public static func reviews(_ cards: [ReviewCard], among verbs: [Verb]) -> [VerbReview] {
        guard !cards.isEmpty else { return [] }
        let verbsByID = Dictionary(verbs.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let formsByID = Dictionary(QuizForm.all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return cards.compactMap { card in
            guard let pair = card.id.verbForm, let verb = verbsByID[pair.verb], let form = formsByID[pair.form],
                  form.value(in: verb.forms) != nil
            else { return nil }
            return VerbReview(card: card, verb: verb, form: form)
        }
    }
}

extension Sequence where Element == VerbReview {
    public func due(at now: Date) -> [VerbReview] { filter { $0.card.isDue(at: now) } }
}
