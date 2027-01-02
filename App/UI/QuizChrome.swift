import SwiftUI
import VerbKit

/// The parts every quiz screen repeats: the quit/score header, the answer grid, the prompt and
/// feedback cards, the pinned Next button, the quit confirmation and the "practise missed"
/// results shell. The verb quiz, counter quiz and connection quiz all use these; only their
/// question content and two model types differ.

// MARK: - Header

/// Whether quizzes speak the answer after it is given: one app preference, shown as
/// Settings › "Speak after quiz answers" and as the quiz header's speaker button.
enum QuizSound {
    /// The App Group key. Kept from before the header button so the setting carries over.
    static let defaultsKey = "speakQuizAnswers"
}

/// Quit button, question progress, the sound switch and score. Shared by every quiz screen.
struct QuizHeader: View {
    let index: Int
    let count: Int
    /// nil leaves the score out, before the first question.
    let score: Int?
    /// Shows the speaker button. Only quizzes that speak (the verb quiz) pass true.
    var showsSoundToggle = false
    let onQuit: () -> Void

    @AppStorage(QuizSound.defaultsKey, store: .appGroup) private var soundOn = true

    var body: some View {
        HStack {
            Button(action: onQuit) {
                Image(systemName: "xmark")
            }
            .buttonStyle(.glass)
            .accessibilityLabel("Quit quiz")

            Text("\(index + 1) / \(count)")
                .font(.headline)
            Spacer()
            if showsSoundToggle {
                Button {
                    soundOn.toggle()
                    if !soundOn { Speaker.shared.stop() }
                } label: {
                    Image(systemName: soundOn ? "speaker.wave.2.fill" : "speaker.slash.fill")
                        .contentTransition(.symbolEffect(.replace))
                }
                .buttonStyle(.glass)
                .accessibilityLabel("Sound")
                .accessibilityValue(soundOn ? "On" : "Off")
                .accessibilityHint("Speaks each answer after you give it")
            }
            if let score {
                Label("\(score)", systemImage: "star.fill")
                    .accessibilityLabel("Score \(score)")
            }
        }
    }
}

// MARK: - Answers

/// The two-column answer grid. `isCorrect` differs per quiz because the counter quiz accepts
/// more than one answer.
struct QuizChoiceGrid: View {
    let choices: [String]
    let isCorrect: (String) -> Bool
    let selected: String?
    let isAnswered: Bool
    /// The verb each choice is a form of, for choices written in the quiz's script; nil when
    /// the choices are other text (form names, counters, particles).
    var verb: ((String) -> Verb)? = nil
    var showsFurigana = false
    let onChoose: (String) -> Void

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
            ForEach(Array(choices.enumerated()), id: \.offset) { index, choice in
                QuizChoiceButton(
                    choice: choice, index: index, isCorrect: isCorrect(choice),
                    isSelected: choice == selected, isAnswered: isAnswered, verb: verb?(choice),
                    showsFurigana: showsFurigana
                ) {
                    onChoose(choice)
                }
            }
        }
    }
}

/// Pins the question's primary button (Next / See Results) below the scrolling content, so it
/// doesn't move below the fold as feedback appears.
extension View {
    func quizAdvanceBar(isVisible: Bool, title: String, action: @escaping () -> Void) -> some View {
        safeAreaInset(edge: .bottom) {
            if isVisible {
                Button(title, systemImage: "arrow.right", action: action)
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(.paper)
                    .controlSize(.large)
                    .padding(.horizontal)
                    .padding(.bottom, 8)
            }
        }
    }
}

// MARK: - Cards

/// The question's glass card. `fillsWidth` matches the counter and connection quizzes, whose
/// cards span the column; the verb quiz's card hugs its content.
struct QuizPromptCard<Content: View>: View {
    var fillsWidth = false
    @ViewBuilder var content: Content

    var body: some View {
        if fillsWidth {
            content
                .frame(maxWidth: .infinity)
                .padding()
                .glassEffect(in: RoundedRectangle(cornerRadius: 20))
        } else {
            content
                .padding()
                .glassEffect(in: RoundedRectangle(cornerRadius: 20))
        }
    }
}

enum QuizFeedbackTone {
    case correct
    case wrong
    case timeout

    /// The mark colour: green for correct, the theme's red for wrong and timed out.
    func tint(_ palette: ThemePalette) -> Color {
        self == .correct ? palette.good : palette.mark
    }

    func soft(_ palette: ThemePalette) -> Color {
        self == .correct ? palette.goodSoft : palette.markSoft
    }
}

/// The answered-question feedback card: the tone's soft fill outlined in its mark colour. The verb quiz centres its
/// single line; the counter and connection quizzes lead with their explanation.
struct QuizFeedbackCard<Content: View>: View {
    var tone: QuizFeedbackTone
    var alignment: Alignment = .leading
    @ViewBuilder var content: Content

    @Environment(\.palette) private var palette

    var body: some View {
        content
            .padding()
            .frame(maxWidth: .infinity, alignment: alignment)
            .foregroundStyle(palette.ink)
            .background(tone.soft(palette), in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(tone.tint(palette), lineWidth: 1.5))
    }
}

/// One missed question on the results screen.
struct QuizMissedCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .paperCard()
    }
}

// MARK: - Quit confirmation

extension View {
    func quizQuitDialog(isPresented: Binding<Bool>, onQuit: @escaping () -> Void) -> some View {
        confirmationDialog("Quit this quiz?", isPresented: isPresented, titleVisibility: .visible) {
            Button("Quit quiz", role: .destructive, action: onQuit)
            Button("Keep going", role: .cancel) {}
        }
    }
}

// MARK: - Presentation

extension View {
    /// "Leave the quiz?" while `link` holds a link that arrived during the quiz. Put it on the quiz
    /// itself: a cover can't show an alert presented from beneath it. `canResume` for the verb quiz,
    /// which keeps the learner's place.
    func leaveQuizAlert(link: Binding<URL?>, canResume: Bool = false, onLeave: @escaping (URL) -> Void) -> some View {
        alert("Leave the quiz?", isPresented: Binding(
            get: { link.wrappedValue != nil }, set: { if !$0 { link.wrappedValue = nil } }
        ), presenting: link.wrappedValue) { url in
            Button("Leave") {
                // A link that arrived while the alert was up replaces the one it was shown for.
                let latest = link.wrappedValue ?? url
                link.wrappedValue = nil
                onLeave(latest)
            }
            Button("Keep Practising", role: .cancel) {}
        } message: { _ in
            Text(canResume
                ? "Your place is saved. Pick it up again with Resume from the quiz button."
                : "This quiz ends here. The answers you have given are kept in your progress.")
        }
    }

    /// A quiz over the page while `quiz` is set: full screen on iOS, a sheet on macOS. It works from
    /// inside a sheet too, where `RootView`'s own quiz covers can't present.
    @ViewBuilder
    func quizCover<Quiz, Screen: View>(
        _ quiz: Binding<Quiz?>, onDismiss: (() -> Void)? = nil, @ViewBuilder screen: @escaping (Quiz) -> Screen
    ) -> some View {
        let isPresented = Binding(
            get: { quiz.wrappedValue != nil },
            set: { if !$0 { quiz.wrappedValue = nil } }
        )
        #if os(iOS)
        fullScreenCover(isPresented: isPresented, onDismiss: onDismiss) {
            if let asked = quiz.wrappedValue { screen(asked) }
        }
        #else
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            if let asked = quiz.wrappedValue {
                screen(asked).frame(minWidth: 560, minHeight: 640)
            }
        }
        #endif
    }
}

// MARK: - Results

/// The counter and connection quizzes' results screen: score, a subtitle, each missed question,
/// "Practise missed" and Done. The verb quiz has its own richer results (`QuizResultsView`).
struct QuizResultsSummary<Missed: View>: View {
    let score: Int
    let count: Int
    let subtitle: String
    let hasMissed: Bool
    let onPractiseMissed: () -> Void
    let onDone: () -> Void
    /// The quiz's answers are scheduled for review, so say when the missed ones come back.
    var schedulesMissed = false
    @ViewBuilder var missed: Missed
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                QuizScoreCard(score: score, count: count, lines: [subtitle])
                missed
                if hasMissed && schedulesMissed {
                    Text("They come back in your reviews tomorrow.")
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }
            .padding()
        }
        .paperBackground()
        .quizResultsActions(practise: hasMissed ? "Practise missed" : nil, onPractise: onPractiseMissed, onDone: onDone)
    }
}
