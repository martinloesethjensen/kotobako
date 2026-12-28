import SwiftUI
import VerbKit

/// An update of a started course, lesson by lesson, taken when the learner asks for it: acknowledging
/// the update and later data don't change it.
struct WhatChanged: Identifiable {
    struct Lesson: Identifiable {
        let id: String
        let heading: String
        /// New, done or taken out, under the heading.
        var status: String?
        var added: [LessonItem] = []
        var removed: [LessonItem] = []
        /// The ones among `removed` that stay, because the learner had added them.
        var kept: Set<ItemRef> = []
        var notes: [String] = []
    }

    let id = UUID()
    let intro: String
    let keptNote: String
    let lessons: [Lesson]

    /// `before` and `after` are My course around acknowledging the update: what the learner had added and
    /// marked done, and which lessons the author took out are now their own.
    init(course: CatalogueCourse, changes: CourseChanges, before: MyCourse, after: MyCourse, context: CourseContext,
         resolve: ([ItemRef]) -> [LessonItem]) {
        intro = CourseWording.whatChangedIntro(course: course, startedOn: before.startedOn[course.id])
        keptNote = CourseWording.keptItem(author: course.author)
        let updates = [(course: course, changes: changes)]
        let mine = before.resolved(in: context)
        func lesson(_ id: String) -> CourseLesson? {
            let source = LessonSource.course(CourseLessonKey(course: course.id, lesson: id))
            return mine.first { $0.source == source }
        }

        // In the course's order, then the lessons it no longer has.
        var lessons = course.lessons.enumerated().compactMap { index, item -> Lesson? in
            let heading = CourseWording.whatChangedHeading(number: index + 1, title: item.title)
            let own = lesson(item.id)
            let isDone = own?.isDone ?? false
            if changes.newLessons.contains(where: { $0.id == item.id }) {
                return Lesson(id: item.id, heading: heading,
                              status: CourseWording.whatChangedStatus(isNew: true, isDone: isDone),
                              added: resolve(item.items))
            }
            guard let change = changes.changed.first(where: { $0.lessonID == item.id }) else { return nil }
            var notes: [String] = []
            if change.renamed { notes.append(CourseWording.lessonRenamed) }
            if let own, case let .updated(sinceDone, _, _)? = before.marker(for: own, updates: updates), sinceDone > 0 {
                notes.append(CourseWording.stillDone(newItems: sinceDone))
            }
            return Lesson(id: item.id, heading: heading,
                          status: CourseWording.whatChangedStatus(isNew: false, isDone: isDone),
                          added: resolve(change.added), removed: resolve(change.removed),
                          kept: Set(before.keptItems(of: change, in: course.id)), notes: notes)
        }
        lessons += changes.removedLessons.map { item in
            Lesson(
                id: item.id,
                heading: CourseWording.whatChangedHeading(number: nil, title: item.title),
                status: CourseWording.whatChangedTakenOut,
                notes: [CourseWording.removedLesson(isKept: after.keepsRemovedLesson(item.id, of: course.id))]
            )
        }
        self.lessons = lessons
    }
}

/// "What changed": per lesson, the items the author added and took out. Read only.
struct WhatChangedSheet: View {
    let changed: WhatChanged

    @Environment(\.palette) private var palette
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    JapaneseText(changed.intro)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                    ForEach(changed.lessons) { lessonCard($0) }
                    Text(CourseWording.whatChangedFootnote)
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: 640, alignment: .leading)
                .padding()
                .frame(maxWidth: .infinity)
            }
            .paperBackground()
            .navigationTitle("What changed")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .feedbackHost()
        .dismissOnLink { dismiss() }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    private func lessonCard(_ lesson: WhatChanged.Lesson) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            // The status has its own line: after a title that wraps only after ・ it would stick to its end.
            VStack(alignment: .leading, spacing: 2) {
                JapaneseText(lesson.heading)
                    .breaksBetweenPhrases()
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                if let status = lesson.status {
                    Text(status)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            ForEach(lesson.added) { row($0, isAdded: true, isKept: false) }
            ForEach(lesson.removed) { row($0, isAdded: false, isKept: lesson.kept.contains($0.ref)) }
            ForEach(lesson.notes, id: \.self) { note($0) }
        }
        .paperCard()
    }

    private func row(_ item: LessonItem, isAdded: Bool, isKept: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(isAdded ? "+" : "−")
                .font(.headline.monospaced())
                .foregroundStyle(isAdded ? palette.good : palette.muted)
                .accessibilityLabel(isAdded ? "Added" : "Taken out")
            VStack(alignment: .leading, spacing: 2) {
                LessonItemTitle(item: item)
                    .foregroundStyle(palette.ink)
                JapaneseText(item.english)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                if isKept { note(changed.keptNote) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }

    private func note(_ text: String) -> some View {
        JapaneseText(text)
            .font(.footnote)
            .foregroundStyle(palette.muted)
    }
}

#if DEBUG
#Preview("What changed, light") { CoursePreview.whatChanged() }
#Preview("What changed, dark") { CoursePreview.whatChanged().preferredColorScheme(.dark) }
#Preview("What changed, large text") { CoursePreview.whatChanged().dynamicTypeSize(.accessibility2) }
#endif
