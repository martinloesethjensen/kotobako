import Foundation

extension ReviewCard.ID {
    /// The card of what a quiz question asked; nil for a kind that isn't scheduled from quiz answers.
    public init?(_ attempt: QuizAttempt) {
        if attempt.kind.isVerbQuestion {
            self = .verbForm(verb: attempt.subject, form: attempt.formID)
        } else if attempt.kind.isCounter {
            self = .counter(attempt.subject, kind: attempt.kind, form: attempt.formID)
        } else if attempt.kind == .connect {
            self = .connection(word: attempt.subject, form: attempt.formID)
        } else {
            return nil
        }
    }

    /// A counter question: `CounterQuestion.kind`, `counterID` and `formID`. Stored as
    /// `<kind>/<counter id>/<form id>`; neither of the first two has a slash.
    public static func counter(_ id: String, kind: QuizQuestionKind, form: String) -> Self {
        Self(deck: .counters, subject: "\(kind.rawValue)/\(id)/\(form)")
    }

    public var counter: (id: String, kind: QuizQuestionKind, form: String)? {
        guard deck == .counters else { return nil }
        let parts = subject.split(separator: "/", maxSplits: 2).map(String.init)
        guard parts.count == 3, let kind = QuizQuestionKind(rawValue: parts[0]), kind.isCounter else { return nil }
        return (parts[1], kind, parts[2])
    }

    /// A word (`ConnectionQuestion.wordID`) joined to a pattern and slot (`attemptFormID`). Stored as
    /// `<form id>/<word id>`; the form id has no slash.
    public static func connection(word: String, form: String) -> Self {
        Self(deck: .connections, subject: "\(form)/\(word)")
    }

    public var connection: (word: String, form: String)? {
        guard deck == .connections, let slash = subject.firstIndex(of: "/") else { return nil }
        return (String(subject[subject.index(after: slash)...]), String(subject[..<slash]))
    }
}
