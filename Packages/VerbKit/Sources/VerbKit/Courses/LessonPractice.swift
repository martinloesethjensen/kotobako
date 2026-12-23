import Foundation

/// One existing quiz a course lesson can be practised with, limited to the lesson. The ids are
/// only the items that contribute a question, in lesson order, without duplicates.
public enum LessonPracticeOption: Hashable, Sendable {
    case verbForms(verbIDs: [String])
    /// Either list may be empty, not both.
    case particles(grammarIDs: [String], verbIDs: [String])
    case connections(grammarIDs: [String])
    case counters(counterIDs: [String])
}

/// Which quizzes a lesson's items support, and those quizzes' questions. Both come from the same
/// code, so an option that is offered always has a question to ask. `verbs`, `words`, `grammar`
/// and `counters` are all the loaded data; the ids pick the lesson's. Example and word items make
/// no option.
public enum LessonPractice {
    /// The options in display order: verb forms, particles, connections, counters. `levels` limits
    /// only the words the connection quiz conjugates, never the lesson's own items.
    public static func options(
        for items: [ItemRef], verbs: [Verb], words: [Word], grammar: [GrammarPoint], counters: [Counter],
        levels: LevelSettings = LevelSettings()
    ) -> [LessonPracticeOption] {
        func ids(_ kind: ItemKind) -> [String] {
            var seen = Set<String>()
            return items.filter { $0.kind == kind && seen.insert($0.id).inserted }.map(\.id)
        }
        let verbIDs = ids(.verb)
        let grammarIDs = ids(.grammar)

        let formVerbs = verbIDs.filter { id in
            !verbQuestions(verbIDs: [id], verbs: verbs, count: 1).isEmpty
        }
        let particlePoints = grammarIDs.filter { id in
            !particleQuestions(grammarIDs: [id], verbIDs: [], grammar: grammar, verbs: [], count: 1).isEmpty
        }
        let particleVerbs = verbIDs.filter { id in
            !particleQuestions(grammarIDs: [], verbIDs: [id], grammar: grammar, verbs: verbs, count: 1).isEmpty
        }
        let connectionPoints = grammarIDs.filter { id in
            !connectionQuestions(grammarIDs: [id], grammar: grammar, verbs: verbs, words: words,
                                 levels: levels, count: 1).isEmpty
        }
        let countable = ids(.counter).filter { id in
            !counterQuestions(counterIDs: [id], counters: counters, count: 1).isEmpty
        }

        var options: [LessonPracticeOption] = []
        if !formVerbs.isEmpty { options.append(.verbForms(verbIDs: formVerbs)) }
        if !particlePoints.isEmpty || !particleVerbs.isEmpty {
            options.append(.particles(grammarIDs: particlePoints, verbIDs: particleVerbs))
        }
        if !connectionPoints.isEmpty { options.append(.connections(grammarIDs: connectionPoints)) }
        if !countable.isEmpty { options.append(.counters(counterIDs: countable)) }
        return options
    }

    /// Conjugate, identify and fill-in questions on the given verbs, over every topic.
    public static func verbQuestions(verbIDs: [String], verbs: [Verb], count: Int) -> [QuizQuestion] {
        buildQuestions(verbs: picked(verbIDs, from: verbs), topics: Set(QuizTopic.allCases), count: count,
                       kinds: QuizQuestionKind.verbKinds)
    }

    /// The particle quiz over the given lessons' and verbs' marked blanks. Links go to the
    /// particle lesson that teaches each particle, found among all of `grammar`.
    public static func particleQuestions(
        grammarIDs: [String], verbIDs: [String], grammar: [GrammarPoint], verbs: [Verb], count: Int
    ) -> [ParticleQuestion] {
        buildParticleQuestions(grammar: picked(grammarIDs, from: grammar), verbs: picked(verbIDs, from: verbs),
                               levels: LevelSettings(), count: count, linkingTo: grammar)
    }

    /// The connection quiz of the given lessons, conjugating the words `levels` shows.
    public static func connectionQuestions(
        grammarIDs: [String], grammar: [GrammarPoint], verbs: [Verb], words: [Word], levels: LevelSettings,
        count: Int
    ) -> [ConnectionQuestion] {
        buildConnectionQuestions(points: picked(grammarIDs, from: grammar).filter(\.hasConnections),
                                 verbs: verbs.visible(in: levels), words: words.visible(in: levels), count: count)
    }

    /// Read it questions about the given counters.
    public static func counterQuestions(counterIDs: [String], counters: [Counter], count: Int) -> [CounterQuestion] {
        guard count > 0 else { return [] }
        let questions = picked(counterIDs, from: counters).flatMap { buildCounterQuestions(for: $0, count: count) }
        return Array(questions.shuffled().prefix(count))
    }

    /// The elements with `ids`, in the order of `ids`.
    private static func picked<Element: Identifiable<String>>(_ ids: [String], from all: [Element]) -> [Element] {
        let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return ids.compactMap { byID[$0] }
    }
}
