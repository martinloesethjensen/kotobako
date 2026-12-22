import SwiftUI
import VerbKit
import WidgetKit

/// Giving and receiving: a sentence, then who gave or who received. The English shows only after
/// answering, as it would give the answer away. No timer.
struct GivingQuizView: View {
    @Environment(\.palette) private var palette
    @State private var model: GivingQuizModel
    @State private var confirmingQuit = false
    private let lessonID: String
    private let recorder: (QuizAttempt) -> Void
    var onDone: () -> Void

    init(questions: [GivingQuestion], lessonID: String,
         recorder: @escaping (QuizAttempt) -> Void, onDone: @escaping () -> Void) {
        _model = State(initialValue: GivingQuizModel(questions: questions, lessonID: lessonID, recorder: recorder))
        self.lessonID = lessonID
        self.recorder = recorder
        self.onDone = onDone
    }

    var body: some View {
        Group {
            if model.finished {
                results
            } else if let question = model.currentQuestion {
                questionScreen(question)
            }
        }
        .paperBackground()
        // The widgets read quiz history, which these answers add to.
        .onDisappear { WidgetCenter.shared.reloadAllTimelines() }
        .quizQuitDialog(isPresented: $confirmingQuit, onQuit: onDone)
    }

    private func questionScreen(_ question: GivingQuestion) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                QuizHeader(index: model.index, count: model.questions.count, score: model.score) {
                    confirmingQuit = true
                }
                QuizPromptCard(fillsWidth: true) {
                    VStack(spacing: 12) {
                        JapaneseText(question.sentence, emphasizing: question.scene.emphasis)
                            .font(.title3.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text(Self.ask(question))
                            .font(.headline)
                            .accessibilityAddTraits(.isHeader)
                    }
                }
                QuizChoiceGrid(
                    choices: question.choices, isCorrect: question.isCorrect,
                    selected: model.selected, isAnswered: model.isAnswered,
                    showsFurigana: true, onChoose: model.choose
                )
                .font(.title2.weight(.semibold))
                if model.isAnswered {
                    feedback(question)
                }
            }
            .padding()
        }
        .quizAdvanceBar(
            isVisible: model.isAnswered,
            title: model.index + 1 >= model.questions.count ? "See Results" : "Next"
        ) {
            model.advance()
        }
    }

    private func feedback(_ question: GivingQuestion) -> some View {
        let right = model.answeredCorrectly == true
        return QuizFeedbackCard(tone: right ? .correct : .wrong) {
            VStack(alignment: .leading, spacing: 8) {
                Label(right ? "Correct!" : "Not quite", systemImage: right ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .font(.headline)
                roles(question.scene)
                    .font(.headline)
                if question.scene.omitsPerson {
                    JapaneseText("\(question.scene.person.name)\(question.scene.personParticle) is left out: くれる only comes to me or my family.")
                        .font(.subheadline)
                } else {
                    JapaneseText(Self.clue(question.scene))
                        .font(.subheadline)
                }
                Text(question.scene.english)
                    .font(.subheadline)
            }
            .accessibilityElement(children: .combine)
        }
    }

    static func ask(_ question: GivingQuestion) -> String {
        switch (question.scene.kind, question.asks) {
        case (.gift, .gave): "Who gave the flowers?"
        case (.gift, .received): "Who received the flowers?"
        case (.favour, .gave): "Who taught?"
        case (.favour, .received): "Who was taught?"
        }
    }

    /// Who gave and who received, labelled, each with the particle they take. Lines rather than
    /// an arrow, whose order can run against the sentence's.
    private func roles(_ scene: GivingScene) -> some View {
        let person = "\(scene.person.name)（\(scene.personParticle)）"
        let partner = "\(GivingScene.partner)（\(scene.partnerParticle)）"
        let labels = scene.kind == .gift ? ("Gave", "Received") : ("Taught", "Was taught")
        return VStack(alignment: .leading, spacing: 4) {
            JapaneseText("\(labels.0): \(scene.personGives ? person : partner)")
            JapaneseText("\(labels.1): \(scene.personGives ? partner : person)")
        }
    }

    /// The rule that answers the question, from the verb.
    static func clue(_ scene: GivingScene) -> String {
        let favour = scene.kind == .favour ? "て" : ""
        return switch scene.verb {
        case .ageru: "With \(favour)あげる, the subject (は) gives, and に marks who receives."
        case .kureru: "With \(favour)くれる, the subject (が) gives, and に marks me or my family."
        case .morau: "With \(favour)もらう, the subject (は) receives, and に marks who it comes from."
        }
    }

    private var results: some View {
        let missed = model.missedQuestions
        return QuizResultsSummary(
            score: model.score,
            count: model.questions.count,
            subtitle: missed.isEmpty ? "You followed every one." : "Worth another look:",
            hasMissed: !missed.isEmpty,
            onPractiseMissed: { model = GivingQuizModel(questions: missed, lessonID: lessonID, recorder: recorder) },
            onDone: onDone
        ) {
            ForEach(missed) { question in
                QuizMissedCard {
                    VStack(alignment: .leading, spacing: 4) {
                        JapaneseText(question.sentence, emphasizing: question.scene.emphasis).font(.headline)
                        Text(Self.ask(question))
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                        JapaneseText(question.answer)
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
