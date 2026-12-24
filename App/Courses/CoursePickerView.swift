import SwiftUI
import VerbKit

/// What a row of the picker opens: the host shows `CourseSelectionView` for it.
enum CoursePickerSelection: Hashable {
    case course(String)
    case textbook(String)
}

/// "Choose a course": textbooks, courses by teachers and native speakers, and an empty course.
struct CoursePickerView: View {
    let textbooks: [Textbook]
    /// The host owns the overview's destination, so it outlives the picker when My course appears.
    @Binding var selection: CoursePickerSelection?
    var isStartEmptyDisabled = false
    /// Nil when there already is a course, which starting empty would wipe: "Your own" is left out.
    var onStartEmpty: (() -> Void)?

    @Environment(\.palette) private var palette
    @Environment(CourseCatalogueStore.self) private var catalogue
    @State private var opened = OpenedCourses(defaults: .appGroup)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text(CourseWording.pickerIntro(isAdding: isAdding))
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
        .navigationTitle(isAdding ? "Add lessons" : "Choose a course")
        // An overview marks its course opened; read that again on the way back.
        .onAppear { opened = OpenedCourses(defaults: .appGroup) }
        .onChange(of: selection) { opened = OpenedCourses(defaults: .appGroup) }
    }

    /// There already is a course: what is picked is added to it, or replaces it.
    private var isAdding: Bool { onStartEmpty == nil }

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
                .strokeBorder(palette.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
        }
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Loading") { CoursePreview.picker(file: nil, hangs: true) }
#Preview("Offline, no file") { CoursePreview.picker(file: nil, online: false) }
#Preview("No courses yet") { CoursePreview.picker(file: CoursePreview.empty) }
#Preview("Courses") { CoursePreview.picker(file: CoursePreview.samples) }
#Preview("Offline with courses") { CoursePreview.picker(file: CoursePreview.samples, online: false) }
#endif
