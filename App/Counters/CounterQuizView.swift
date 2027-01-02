import SwiftUI
import VerbKit
import WidgetKit

/// The counter quiz: pick a thing's counter, or a counted form's reading. No timer, like the
/// connection quiz. A wrong answer shows the pattern; the right reading can be heard.
struct CounterQuizView: View {
    @Environment(\.palette) private var palette
    @State private var model: CounterQuizModel
    @State private var confirmingQuit = false
    private let recorder: (QuizAttempt) -> Void
    @Environment(CountersStore.self) private var store
    @Environment(\.furiganaEnabled) private var showFurigana
    var onDone: () -> Void

    init(questions: [CounterQuestion], recorder: @escaping (QuizAttempt) -> Void, onDone: @escaping () -> Void) {
        _model = State(initialValue: CounterQuizModel(questions: questions, recorder: recorder))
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
        .countingFurigana(counters, bare: choiceCounters)
        .paperBackground()
        // The widgets read quiz history, which these answers add to.
        .onDisappear { WidgetCenter.shared.reloadAllTimelines() }
        .quizQuitDialog(isPresented: $confirmingQuit, onQuit: onDone)
    }

    /// The counters the questions are about, their readings winning over other counters'.
    private var counters: [Counter] {
        let ids = Set(model.questions.map(\.counterID))
        let all = store.counters
        return all.filter { !ids.contains($0.id) } + all.filter { ids.contains($0.id) }
    }

    /// The counters offered by a *Which counter?* question, so 人 reads にん there.
    private var choiceCounters: [Counter] {
        guard let question = model.currentQuestion, question.kind == .counterChoice else {
            return model.finished ? counters.filter { counter in
                model.missedQuestions.contains { $0.kind == .counterChoice && $0.correct == counter.counter }
            } : []
        }
        return counters.filter { question.choices.contains($0.counter) }
    }

    private func thing(_ question: CounterQuestion) -> CountedThing? {
        store.counters.lazy.flatMap(\.things).first { $0.word == question.formID }
    }

    /// The counted form of a *Read it* question, with its reading over it.
    private func formUnits(_ question: CounterQuestion) -> [TextUnit] {
        guard let counter = store.counters.first(where: { $0.id == question.counterID }),
              let number = CounterNumber(key: question.formID) else { return [TextUnit(text: question.prompt)] }
        return counter.units(for: number)
    }

    private func questionScreen(_ question: CounterQuestion) -> some View {
        ScrollView {
            VStack(spacing: 20) {
                QuizHeader(index: model.index, count: model.questions.count, score: model.score) {
                    confirmingQuit = true
                }
                prompt(question)
                QuizChoiceGrid(
                    choices: question.choices,
                    isCorrect: { question.accepted.contains($0) },
                    selected: model.selected,
                    isAnswered: model.isAnswered,
                    showsFurigana: true
                ) { choice in
                    model.choose(choice)
                }
                if model.isAnswered { feedback(question) }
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

    private func header(for kind: QuizQuestionKind) -> String {
        switch kind {
        case .counterChoice: "Which counter?"
        case .counterAsk: "Which 何 phrase?"
        default: "How do you read it?"
        }
    }

    /// A *Read it* prompt stays bare, the one exception to furigana: the reading is the answer.
    private func prompt(_ question: CounterQuestion) -> some View {
        QuizPromptCard(fillsWidth: true) {
            VStack(spacing: 8) {
                JapaneseText(header(for: question.kind))
                    .font(.caption)
                if let symbol = question.symbol {
                    Image(systemName: symbol)
                        .font(.largeTitle)
                        .foregroundStyle(palette.button)
                        .accessibilityHidden(true)
                }
                if question.kind == .counterAsk {
                    // An English sentence, not a counted form: let it wrap.
                    Text(question.prompt)
                        .font(.title2.weight(.semibold))
                        .multilineTextAlignment(.center)
                } else if question.kind == .counterChoice, let thing = thing(question) {
                    JapaneseText(units: thing.units)
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                } else {
                    Text(question.prompt)
                        .font(.system(size: 44, weight: .bold, design: .rounded))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                }
                JapaneseText(question.detail)
                    .italic()
                    .foregroundStyle(palette.muted)
            }
                if question.kind == .counterReading, CounterNumber(key: question.formID)?.isExtended == true {
                    UnreviewedLabel()
                }
        }
        .accessibilityElement(children: .combine)
    }

    private func feedback(_ question: CounterQuestion) -> some View {
        let right = model.selected.map(question.accepted.contains) ?? false
        return QuizFeedbackCard(tone: right ? .correct : .wrong) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label(right ? "Correct!" : "Not quite", systemImage: right ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.headline)
                    Spacer()
                    if question.kind == .counterReading { SpeakButton(text: question.correct) }
                }
                // Ask it always shows the Japanese sentence, right or wrong: it is the answer's context.
                if !right || question.kind == .counterAsk {
                    JapaneseText(question.explanation)
                        .font(.subheadline)
                }
            }
        }
    }

    /// The prompt and its answer, without writing a reading twice.
    @ViewBuilder private func missedHeadline(_ question: CounterQuestion) -> some View {
        switch question.kind {
        case .counterReading where showFurigana:
            JapaneseText(units: formUnits(question))
        default:
            JapaneseText("\(question.prompt)  \(question.correct)")
        }
    }

    private var results: some View {
        let missed = model.missedQuestions
        return QuizResultsSummary(
            score: model.score,
            count: model.questions.count,
            subtitle: missed.isEmpty ? "Every counter in its place." : "Worth another look:",
            hasMissed: !missed.isEmpty,
            onPractiseMissed: { model = CounterQuizModel(questions: missed, recorder: recorder) },
            onDone: onDone,
            schedulesMissed: true
        ) {
            ForEach(Array(missed.enumerated()), id: \.offset) { _, question in
                QuizMissedCard {
                    VStack(alignment: .leading, spacing: 4) {
                        missedHeadline(question).font(.headline)
                        JapaneseText(question.explanation).font(.subheadline).foregroundStyle(palette.muted)
                    }
                }
            }
        }
    }
}
