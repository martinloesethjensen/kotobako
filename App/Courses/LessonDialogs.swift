import SwiftUI
import VerbKit

/// Which lesson of My course is being renamed or deleted. Shared by My course's rows, a lesson's menu
/// and the lesson editor, through `lessonDialogs`.
struct LessonDialogs {
    fileprivate var renaming: CourseLesson?
    fileprivate var name = ""
    fileprivate var deleting: CourseLesson?

    mutating func rename(_ lesson: CourseLesson) {
        name = lesson.name
        renaming = lesson
    }

    mutating func delete(_ lesson: CourseLesson) {
        deleting = lesson
    }
}

extension View {
    /// The rename alert and the delete confirmation for `dialogs`. The callbacks run after the change is saved.
    func lessonDialogs(
        _ dialogs: Binding<LessonDialogs>, onRename: @escaping () -> Void = {}, onDelete: @escaping () -> Void = {}
    ) -> some View {
        modifier(LessonDialogsModifier(dialogs: dialogs, onRename: onRename, onDelete: onDelete))
    }
}

private struct LessonDialogsModifier: ViewModifier {
    @Binding var dialogs: LessonDialogs
    let onRename: () -> Void
    let onDelete: () -> Void

    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue

    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    func body(content: Content) -> some View {
        content
            .confirmationDialog(
                dialogs.deleting.map { "Delete “\($0.name)”?" } ?? "Delete lesson?",
                isPresented: Binding(get: { dialogs.deleting != nil }, set: { if !$0 { dialogs.deleting = nil } }),
                titleVisibility: .visible, presenting: dialogs.deleting
            ) { lesson in
                Button("Delete lesson", role: .destructive) {
                    courseStore.edit { $0.deleteLesson(lesson.id, in: context) }
                    dialogs.deleting = nil
                    onDelete()
                }
                Button("Cancel", role: .cancel) { dialogs.deleting = nil }
            } message: { lesson in
                Text(deleteWarning(lesson))
            }
            .alert("Rename lesson", isPresented: Binding(
                get: { dialogs.renaming != nil }, set: { if !$0 { dialogs.renaming = nil } }
            ), presenting: dialogs.renaming) { lesson in
                TextField("Name", text: $dialogs.name)
                Button("Rename") {
                    let name = dialogs.name.trimmingCharacters(in: .whitespaces)
                    dialogs.renaming = nil
                    guard !name.isEmpty else { return }
                    courseStore.edit { $0.rename(lesson.id, to: name, in: context) }
                    onRename()
                }
                Button("Cancel", role: .cancel) { dialogs.renaming = nil }
            }
    }

    /// What deleting `lesson` loses, and how to get a linked one back.
    private func deleteWarning(_ lesson: CourseLesson) -> String {
        let lost = "This lesson and your edits to it will be removed."
        switch lesson.source {
        case nil:
            return "The lesson and its list of items will be removed."
        case .textbook:
            return "\(lost) To get it back, add the textbook again once all its lessons are deleted, or use Reset course."
        case let .course(key) where catalogue.isWithdrawn(key.course):
            return "\(lost) Its course is no longer offered, so it can't come back."
        case .course:
            return "\(lost) To get it back, add the course again once all its lessons are deleted, or use Reset course."
        }
    }
}
