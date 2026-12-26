import SwiftUI
import VerbKit

/// Settings › Grammar › My course: choose where to start (`CoursePickerView`), then the lessons with how far
/// the learner is, by the textbook or course they come from, with the notices of updated and withdrawn
/// courses on top. A lesson opens in `CourseLessonView`; `LessonEditorSheet` edits it.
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
    /// The overview the start picker or a "Started from" row opened.
    @State private var selection: CoursePickerSelection?
    @State private var addingFromCourse = false
    @State private var whatChanged: WhatChanged?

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
        .sheet(item: $whatChanged) { WhatChangedSheet(changed: $0) }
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
        let groups = course.lessonGroups(in: context)
        let updates = course.pendingUpdates(in: context)
        return List {
            ForEach(course.withdrawnNotices) { notice in
                Section { WithdrawnNotice(notice: notice) }
            }
            .paperRow()
            ForEach(updates, id: \.course.id) { update in
                Section { CourseUpdateNotice(course: update.course, changes: update.changes, whatChanged: $whatChanged) }
            }
            .paperRow()
            Section {
                if groups.isEmpty {
                    Text("No lessons yet").foregroundStyle(palette.muted)
                } else {
                    CourseProgressBar(lessons: groups.flatMap(\.lessons))
                }
            }
            .paperRow()
            startedFrom(course, context: context)
            ForEach(groups) { group in
                ForEach(group.cards) { card in
                    Section {
                        ForEach(card.lessons) { lessonRow($0, course: course, updates: updates) }
                    } header: {
                        VStack(alignment: .leading, spacing: 4) {
                            if card.isFirst {
                                // A single group's title is already under "Started from".
                                LessonGroupHeader(
                                    title: groups.count == 1 && group.kind != .own
                                        && course.baseBookIDs.count + course.courseIDs.count == 1
                                        ? "Lessons" : title(of: group.kind, course: course, context: context),
                                    lessons: group.lessons)
                            }
                            if let origin = card.origin {
                                JapaneseText(CourseWording.origin(origin))
                                    .font(.footnote)
                                    .foregroundStyle(palette.muted)
                                    .textCase(nil)
                            }
                        }
                    }
                }
            }
            .paperRow()
            if groups.contains(where: \.isCourse) {
                Section {} footer: {
                    Text(CourseWording.courseLessonsFootnote).foregroundStyle(palette.muted)
                }
            }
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

    // MARK: - Started from

    /// What My course follows, each row opening its overview, and the way to add more. By what it follows, not
    /// by its lessons: a course whose lessons were all deleted can still be updated.
    private func startedFrom(_ course: MyCourse, context: CourseContext) -> some View {
        Section {
            ForEach(course.baseBookIDs, id: \.self) { id in
                if let book = context.textbooks.first(where: { $0.id == id }) {
                    sourceRow(book.title, detail: CourseWording.textbookSource(book), opens: .textbook(id))
                }
            }
            ForEach(course.courseIDs, id: \.self) { id in
                if let source = course.courseCopy(id, in: context) {
                    sourceRow(source.title, detail: CourseWording.courseSource(source), opens: .course(id))
                }
            }
            // No start-empty there: it would wipe this course.
            Button { addingFromCourse = true } label: {
                HStack {
                    Text("Add lessons from a course").foregroundStyle(palette.ink)
                    Spacer()
                    RowChevron()
                }
                .contentShape(Rectangle())
            }
        } header: {
            LessonGroupHeader(title: "Started from")
        }
        .paperRow()
    }

    private func sourceRow(_ title: String, detail: String, opens source: CoursePickerSelection) -> some View {
        Button { selection = source } label: { CourseSourceRow(title: title, detail: detail) }
            .buttonStyle(.plain)
    }

    // MARK: - Lessons

    private func title(of kind: LessonGroup.Kind, course: MyCourse, context: CourseContext) -> String {
        switch kind {
        case let .textbook(id): context.textbooks.first { $0.id == id }?.title ?? id
        case let .course(id): course.courseCopy(id, in: context)?.title ?? "Course"
        case .own: "Your lessons"
        }
    }

    private func lessonRow(
        _ lesson: CourseLesson, course: MyCourse, updates: [(course: CatalogueCourse, changes: CourseChanges)]
    ) -> some View {
        let marker = course.marker(for: lesson, updates: updates)
        return Button { openLesson = .myCourse(lesson.id) } label: {
            CourseLessonRow(lesson: lesson, marker: marker,
                            markerText: marker.flatMap { markerText($0, lesson: lesson, updates: updates) })
        }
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

    private func markerText(
        _ marker: LessonMarker, lesson: CourseLesson, updates: [(course: CatalogueCourse, changes: CourseChanges)]
    ) -> String? {
        guard case let .course(key) = lesson.source else { return nil }
        let source = updates.first { $0.course.id == key.course }?.course
        return CourseWording.marker(
            marker, items: lesson.items.count,
            number: source?.lessons.firstIndex { $0.id == key.lesson }.map { $0 + 1 }, author: source?.author)
    }
}

private extension LessonGroup {
    /// The group's lessons on one card, except the learner's own: those converted from a course get a card
    /// per course, under a line saying where they are from.
    struct Card: Identifiable {
        var id: UUID
        /// The group's heading goes over this one.
        var isFirst: Bool
        var origin: CourseOrigin?
        var lessons: [CourseLesson]
    }

    var cards: [Card] {
        lessons.reduce(into: []) { cards, lesson in
            if let last = cards.indices.last, cards[last].origin?.course == lesson.origin?.course {
                cards[last].lessons.append(lesson)
            } else {
                cards.append(Card(id: lesson.id, isFirst: cards.isEmpty, origin: lesson.origin, lessons: [lesson]))
            }
        }
    }

    var isCourse: Bool {
        if case .course = kind { true } else { false }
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

#if DEBUG
#Preview("My course, light") { CoursePreview.myCourse(.current) }
#Preview("My course, dark") { CoursePreview.myCourse(.current).preferredColorScheme(.dark) }
#endif
