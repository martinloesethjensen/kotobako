import SwiftUI
import VerbKit

/// What a row of the picker opens. Task 8 replaces the placeholder destination with the overview.
enum CoursePickerSelection: Hashable {
    case course(String)
    case textbook(String)
}

/// "Choose a course": textbooks, courses by teachers and native speakers, and an empty course.
struct CoursePickerView: View {
    let textbooks: [Textbook]
    var isStartEmptyDisabled = false
    /// Nil when there already is a course, which starting empty would wipe: "Your own" is left out.
    var onStartEmpty: (() -> Void)?

    @Environment(\.palette) private var palette
    @Environment(CourseCatalogueStore.self) private var catalogue
    @State private var opened = OpenedCourses(defaults: .appGroup)
    @State private var selection: CoursePickerSelection?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Pick where My course starts. You can rename, reorder and edit every lesson afterwards.")
                    .foregroundStyle(palette.muted)
                if !textbooks.isEmpty { textbookSection }
                courseSection
                if let onStartEmpty { ownSection(onStartEmpty) }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .paperBackground()
        .navigationTitle("Choose a course")
        .navigationDestination(item: $selection) { selection in
            // Task 8: the course or textbook overview.
            placeholder(selection)
        }
    }

    // MARK: - Sections

    private var textbookSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Textbooks")
            ForEach(textbooks) { book in
                Button { selection = .textbook(book.id) } label: {
                    HStack(spacing: 10) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(book.title)
                                .font(.headline)
                                .foregroundStyle(palette.ink)
                            Text(CourseWording.textbookLessons(book))
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        RowChevron()
                    }
                    .multilineTextAlignment(.leading)
                    .paperCard()
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
            footnote("Lesson numbers only, never the book's text. We match the grammar ourselves and mark a lesson unreviewed until it is checked.")
        }
    }

    private var courseSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("From teachers and native speakers")
            Text("Each one is checked by a second teacher and arrives with the app's data.")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
            switch catalogue.availability {
            case .loading:
                statusCard("Getting courses…", "The textbooks work in the meantime.")
            case .offlineWithoutFile:
                statusCard("Courses download with the app's data",
                           "They'll appear here next time you're online. Nothing to do.")
            case .ready where catalogue.courses.isEmpty:
                statusCard("No courses yet",
                           "Teachers and native speakers are writing the first ones. They arrive with a data update.")
            case .ready:
                courseList
            }
        }
    }

    @ViewBuilder
    private var courseList: some View {
        ForEach(catalogue.courses) { course in
            Button { selection = .course(course.id) } label: {
                CourseCard(course: course, isNew: opened.isNew(course.id))
            }
            .buttonStyle(.plain)
        }
        footnote("Credited the way each author chose: a public name with their role, or the role alone.")
        if let release = catalogue.latestRelease,
           let text = CourseWording.dataDate(release, isOffline: catalogue.isOffline) {
            footnote(text)
        }
    }

    private func ownSection(_ startEmpty: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader("Your own")
            Button("Start empty", action: startEmpty)
                .buttonStyle(.paperSecondary)
                .disabled(isStartEmptyDisabled)
            footnote("Make your own lessons from scratch.")
        }
    }

    // MARK: - Pieces

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.muted)
    }

    /// A quiet dashed row for a section without courses: never an error, never a button.
    private func statusCard(_ title: String, _ message: String) -> some View {
        VStack(spacing: 6) {
            Text(title)
                .font(.headline)
                .foregroundStyle(palette.ink)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(16)
        .overlay {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(palette.rule, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    @ViewBuilder
    private func placeholder(_ selection: CoursePickerSelection) -> some View {
        switch selection {
        case let .course(id):
            PaperEmptyState(catalogue.course(id: id)?.title ?? "No longer offered")
                .emptyDetailPage()
                .onAppear { opened.markOpened(id) }
        case let .textbook(id):
            PaperEmptyState(textbooks.first { $0.id == id }?.title ?? id)
                .emptyDetailPage()
        }
    }
}

#if DEBUG
/// An in-memory catalogue for the previews: nothing is read from or written to the app's data.
private enum PickerPreview {
    struct Fetcher: VerbDataFetching {
        /// The courses sync never answers, so the section stays "loading".
        var hangs = false

        func fetchCoursesManifest() async throws -> CoursesManifest? {
            if hangs { try await Task.sleep(for: .seconds(3600)) }
            return nil
        }

        func fetchCoursesData() async throws -> Data { throw VerbSyncError.offline }
        func fetchManifest() async throws -> VerbManifest { throw VerbSyncError.offline }
        func fetchVerbData() async throws -> Data { throw VerbSyncError.offline }
        func fetchGrammarManifest() async throws -> GrammarManifest? { nil }
        func fetchGrammarData() async throws -> Data { throw VerbSyncError.offline }
        func fetchFuriganaManifest() async throws -> FuriganaManifest? { nil }
        func fetchFuriganaData() async throws -> Data { throw VerbSyncError.offline }
        func fetchWordsManifest() async throws -> WordsManifest? { nil }
        func fetchWordsData() async throws -> Data { throw VerbSyncError.offline }
        func fetchCountersManifest() async throws -> CountersManifest? { nil }
        func fetchCountersData() async throws -> Data { throw VerbSyncError.offline }
        func fetchFormsManifest() async throws -> FormsManifest? { nil }
        func fetchFormsData() async throws -> Data { throw VerbSyncError.offline }
        func fetchKanjiManifest() async throws -> KanjiManifest? { nil }
        func fetchKanjiData() async throws -> Data { throw VerbSyncError.offline }
    }

    struct Persisting: CoursesPersisting {
        var file: CoursesDataFile?
        func loadCourses() throws -> CoursesDataFile? { file }
        func replaceCourses(with file: CoursesDataFile) throws {}
    }

    static let empty = CoursesDataFile(version: "1.0.0", courses: [], withdrawn: [])

    static let samples = CoursesDataFile(version: "1.0.0", courses: [
        CatalogueCourse(
            id: "sample1", revision: 1, since: "2026-11-10", title: "はじめの日本語",
            summary: "Everyday verbs and the て-form, one small step at a time.", levels: [.n5],
            author: CourseCredit(name: "Kenji", role: .teacher),
            lessons: [CatalogueLesson(id: "l1", title: "Lesson 1", goal: "say what you do", items: [])]),
        CatalogueCourse(
            id: "sample2", revision: 1, since: "2026-12-02", title: "Talking with friends",
            summary: "Casual speech for people who already know the polite forms.", levels: [.n4, .n3],
            author: CourseCredit(name: nil, role: .native),
            copiedFrom: CopiedFrom(title: "はじめの日本語", author: CourseCredit(name: "Kenji", role: .teacher)),
            lessons: []),
    ], withdrawn: [])

    static let textbooks = [
        Textbook(id: "genki-1", title: "Genki I", lessons: 12),
        Textbook(id: "genki-2", title: "Genki II", firstLesson: 13, lessons: 23),
    ]

    @MainActor
    static func picker(file: CoursesDataFile?, online: Bool = true, hangs: Bool = false) -> some View {
        let suite = UserDefaults(suiteName: "preview.coursePicker") ?? .standard
        let store = CourseCatalogueStore(
            syncService: CoursesSyncService(
                fetcher: Fetcher(hangs: hangs), syncState: UserDefaultsSyncStateStore(defaults: suite)),
            persisting: Persisting(file: file),
            isOnline: { online }
        )
        store.loadCached()
        return NavigationStack {
            CoursePickerView(textbooks: textbooks, onStartEmpty: {})
        }
        .environment(store)
        .task { await store.start() }
        .themedRoot()
    }
}

#Preview("Loading") { PickerPreview.picker(file: nil, hangs: true) }
#Preview("Offline, no file") { PickerPreview.picker(file: nil, online: false) }
#Preview("No courses yet") { PickerPreview.picker(file: PickerPreview.empty) }
#Preview("Courses") { PickerPreview.picker(file: PickerPreview.samples) }
#Preview("Offline with courses") { PickerPreview.picker(file: PickerPreview.samples, online: false) }
#endif
