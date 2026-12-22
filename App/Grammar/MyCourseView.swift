import SwiftUI
import VerbKit

/// Settings › Grammar › My course: choose where to start (`CoursePickerView`), then the lessons with how far
/// the learner is. A lesson opens in `CourseLessonView`; `LessonEditorSheet` edits it.
struct MyCourseView: View {
    @Environment(\.palette) private var palette
    @Environment(VerbStore.self) private var verbStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    @State private var confirmingReset = false
    @State private var addingLesson = false
    @State private var newLessonName = ""
    @State private var dialogs = LessonDialogs()
    @State private var editing: EditedLesson?
    @State private var openLesson: CourseLessonView.Place?
    /// The overview the start picker opened.
    @State private var selection: CoursePickerSelection?
    @State private var addingFromCourse = false

    private var textbooks: [Textbook] { verbStore.textbooks }
    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    var body: some View {
        // A real container, not a Group: a Group would hand the destinations below to whichever
        // branch is showing, and Start swaps the branch while the overview is open.
        ZStack {
            if let course = courseStore.course {
                courseList(course)
            } else {
                startPicker
            }
        }
        .paperBackground()
        // Here rather than on the picker: Start replaces the picker with the lessons.
        .navigationDestination(item: $selection) { selection in
            CourseSelectionView(selection: selection) { self.selection = nil }
        }
        .navigationDestination(item: $openLesson) { CourseLessonView($0) }
        // Closing this pops the picker and any overview above it, back to the lessons.
        .navigationDestination(isPresented: $addingFromCourse) {
            AddFromCourseView(textbooks: textbooks) { addingFromCourse = false }
        }
    }

    // MARK: - No course

    private var startPicker: some View {
        CoursePickerView(
            textbooks: textbooks,
            selection: $selection,
            isStartEmptyDisabled: verbStore.grammarPoints.isEmpty,
            onStartEmpty: { courseStore.start(from: [], in: context) }
        )
    }

    // MARK: - Course

    private func courseList(_ course: MyCourse) -> some View {
        let context = context
        let lessons = course.resolved(in: context)
        return List {
            if lessons.isEmpty {
                Section { Text("No lessons yet").foregroundStyle(palette.muted) }
                    .paperRow()
            } else {
                Section {
                    CourseProgressBar(
                        lessons: lessons, done: course.progress(in: context).done, next: course.nextLesson(in: context)
                    )
                }
                .paperRow()
                Section { ForEach(lessons) { lessonRow($0) } }
                    .paperRow()
            }
            Section {
                // No start-empty there: it would wipe this course.
                Button { addingFromCourse = true } label: {
                    HStack {
                        Text("Add lessons from a course").foregroundStyle(palette.ink)
                        Spacer()
                        RowChevron()
                    }
                    .contentShape(Rectangle())
                }
            }
            .paperRow()
            Section {
                Button("Reset course", role: .destructive) { confirmingReset = true }
            }
            .paperRow()
        }
        .navigationTitle("My course")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add lesson") { newLessonName = ""; addingLesson = true }
            }
        }
        .confirmationDialog("Reset My course? Your lessons, edits and done marks will be removed.",
                            isPresented: $confirmingReset, titleVisibility: .visible) {
            Button("Reset course", role: .destructive) { courseStore.clear() }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Add lesson", isPresented: $addingLesson) {
            TextField("Name", text: $newLessonName)
            Button("Add") {
                let name = newLessonName.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return }
                courseStore.edit { _ = $0.addLesson(named: name) }
            }
            Button("Cancel", role: .cancel) {}
        }
        .lessonDialogs($dialogs)
        .sheet(item: $editing) { LessonEditorSheet(lessonID: $0.id) }
    }

    private func lessonRow(_ lesson: CourseLesson) -> some View {
        Button { openLesson = .myCourse(lesson.id) } label: { CourseLessonRow(lesson: lesson) }
            .buttonStyle(.plain)
            // Delete has no role: that would take the row away before the learner confirms.
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete", systemImage: "trash") { dialogs.delete(lesson) }.tint(.red)
                Button("Rename", systemImage: "pencil") { dialogs.rename(lesson) }.tint(.gray)
                Button("Edit", systemImage: "list.bullet") { editing = EditedLesson(id: lesson.id) }.tint(.gray)
            }
            .contextMenu {
                Button("Edit lesson…", systemImage: "list.bullet") { editing = EditedLesson(id: lesson.id) }
                Button("Rename…", systemImage: "pencil") { dialogs.rename(lesson) }
                Button("Delete lesson", systemImage: "trash", role: .destructive) { dialogs.delete(lesson) }
            }
    }
}

/// The picker pushed from the lessons: the same rows and overviews, without "Start empty".
private struct AddFromCourseView: View {
    let textbooks: [Textbook]
    let onFinish: () -> Void

    @State private var selection: CoursePickerSelection?

    var body: some View {
        CoursePickerView(textbooks: textbooks, selection: $selection)
            .navigationDestination(item: $selection) { selection in
                CourseSelectionView(selection: selection, onFinish: onFinish)
            }
    }
}
