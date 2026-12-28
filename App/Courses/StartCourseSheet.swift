import SwiftUI
import VerbKit

extension View {
    /// The overview's pinned button. It starts My course, adds to it, asks which to do when it has
    /// lessons, or opens it; then `onFinish` shows My course.
    func courseStartBar(_ source: CourseSource, onFinish: @escaping () -> Void) -> some View {
        modifier(CourseStartBar(source: source, onFinish: onFinish))
    }

    /// The pinned bar under the course screens: its buttons on paper, under a hairline.
    func courseBar() -> some View {
        modifier(CourseBar())
    }
}

private struct CourseBar: ViewModifier {
    @Environment(\.palette) private var palette

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: 640)
            .padding(.horizontal)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(palette.paper)
            .overlay(alignment: .top) { PaperDivider() }
    }
}

private struct CourseStartBar: ViewModifier {
    let source: CourseSource
    let onFinish: () -> Void

    @Environment(\.palette) private var palette
    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    @State private var question: Question?
    /// Applied once the sheet has closed, so the page doesn't change under it.
    @State private var choice: StartCourseSheet.Choice?

    private struct Question: Identifiable {
        let id = UUID()
        let lessons: Int
        let sources: String
        let adding: Int
    }

    /// What the source is called on screen.
    private var noun: String {
        switch source {
        case .course: "course"
        case .book: "textbook"
        }
    }

    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    func body(content: Content) -> some View {
        let context = context
        let step = source.startStep(for: courseStore.course, in: context)
        let adding = source.lessonCount(in: context)
        content
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 6) {
                    Button(step == .open ? "Open in My course" : "Start this \(noun)") {
                        tapped(step, adding: adding, context: context)
                    }
                    .buttonStyle(.paper)
                    // A textbook has no lessons until the grammar is downloaded.
                    .disabled(step != .open && adding == 0)
                    if step != .open {
                        Text(CourseWording.startCaption(adding))
                            .font(.footnote)
                            .foregroundStyle(palette.muted)
                            .multilineTextAlignment(.center)
                    }
                }
                .courseBar()
            }
            .sheet(item: $question, onDismiss: applyChoice) { question in
                StartCourseSheet(lessons: question.lessons, sources: question.sources, adding: question.adding,
                                 noun: noun) {
                    choice = $0
                    self.question = nil
                }
            }
    }

    private func tapped(_ step: CourseSource.StartStep, adding: Int, context: CourseContext) {
        switch step {
        case .open:
            onFinish()
        case .start:
            start()
            onFinish()
        case .add:
            add(context: context)
            onFinish()
        case let .ask(lessons):
            guard let course = courseStore.course else { return }
            let sources = course.sources(in: context)
            question = Question(
                lessons: lessons,
                sources: CourseWording.sources(sources.titles, hasOwnLessons: sources.hasOwnLessons),
                adding: adding
            )
        }
    }

    private func applyChoice() {
        guard let choice else { return }
        self.choice = nil
        switch choice {
        case .add: add(context: context)
        case .startOver: start()
        }
        onFinish()
    }

    /// Starts My course from the source, replacing any lessons there are.
    private func start() {
        switch source {
        case let .course(course): courseStore.startOver(with: course)
        case let .book(id): courseStore.start(from: [id], in: context)
        }
    }

    private func add(context: CourseContext) {
        switch source {
        case let .course(course): courseStore.add(course: course, in: context)
        case let .book(id): courseStore.add(book: id, in: context)
        }
    }
}

/// Starting a course when My course already has lessons: add after them, or start over.
struct StartCourseSheet: View {
    enum Choice { case add, startOver }

    /// Lessons My course has now, and where they come from.
    let lessons: Int
    let sources: String
    /// Lessons the new source brings.
    let adding: Int
    /// "course" or "textbook".
    var noun = "course"
    let onChoose: (Choice) -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss
    @State private var choice = Choice.add
    @State private var confirmingStartOver = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    JapaneseText("You already have My course, with \(CourseWording.lessonCount(lessons)) from \(sources). What should happen to them?")
                        .foregroundStyle(palette.ink)
                    option(.add, title: "Add after your lessons",
                           detail: CourseWording.addDetail(adding: adding, to: lessons, noun: noun))
                    option(.startOver, title: "Start over with this \(noun)",
                           detail: CourseWording.startOverDetail(lessons))
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom) {
                Button(choice == .add ? "Add \(CourseWording.lessonCount(adding))" : "Start over…") {
                    if choice == .add {
                        onChoose(.add)
                    } else {
                        confirmingStartOver = true
                    }
                }
                .buttonStyle(.paper)
                .confirmationDialog("Start over with this \(noun)?", isPresented: $confirmingStartOver,
                                    titleVisibility: .visible) {
                    Button("Start over", role: .destructive) { onChoose(.startOver) }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text(CourseWording.startOverDetail(lessons))
                }
                .courseBar()
            }
            .paperBackground()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 480)
        #endif
    }

    private func option(_ value: Choice, title: String, detail: String) -> some View {
        OnboardingOption(isSelected: choice == value, action: { choice = value }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            .multilineTextAlignment(.leading)
            .padding(.vertical, 4)
        }
    }
}

#Preview("Start sheet") {
    Color.clear.sheet(isPresented: .constant(true)) {
        StartCourseSheet(lessons: 12, sources: "Genki I and your own lessons", adding: 10) { _ in }
    }
}
