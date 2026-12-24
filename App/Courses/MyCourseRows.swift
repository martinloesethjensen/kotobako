import SwiftUI
import VerbKit

/// How far the learner is in My course: "3 of 12 lessons done · Next: …" over a bar with one segment
/// per lesson.
struct CourseProgressBar: View {
    let lessons: [CourseLesson]

    @Environment(\.palette) private var palette

    private var text: String {
        CourseWording.progress(done: lessons.filter(\.isDone).count, of: lessons.count,
                               next: lessons.first { !$0.isDone }?.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            JapaneseText(text)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.ink)
            HStack(spacing: lessons.count > 30 ? 1 : 3) {
                ForEach(lessons) { lesson in
                    Capsule().fill(lesson.isDone ? palette.good : palette.rule)
                }
            }
            .frame(height: 6)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
    }
}

/// A lesson in My course: done or not, its name, what it holds, and "Edited" or "unreviewed". While an
/// update of its course is waiting to be looked at, its marker's pill and what is new.
struct CourseLessonRow: View {
    let lesson: CourseLesson
    var marker: LessonMarker?
    /// The marker in words, instead of the counts.
    var markerText: String?

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: lesson.isDone ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(lesson.isDone ? palette.good : palette.muted)
                .accessibilityLabel(lesson.isDone ? "Done" : "Not done")
            // The pills go under the text at accessibility sizes, where there is no room beside it.
            let layout = typeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
                : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            layout {
                VStack(alignment: .leading, spacing: 3) {
                    JapaneseText(lesson.name)
                        .breaksBetweenPhrases()
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                    // An author's name in the marker may be Japanese.
                    JapaneseText(markerText ?? CourseWording.counts(lesson.items))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if marker != nil || lesson.isEdited || lesson.unreviewed {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                        if let marker { marker == .new ? CoursePill.new : CoursePill.updated }
                        if lesson.isEdited { CoursePill("Edited", style: .quiet) }
                        if lesson.unreviewed { CoursePill("unreviewed", style: .quiet) }
                    }
                }
            }
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A textbook or course under "Started from": its title and what it is. Opens its overview.
struct CourseSourceRow: View {
    let title: String
    let detail: String

    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                JapaneseText(title)
                    .breaksBetweenPhrases()
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                JapaneseText(detail)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A section heading of My course: one source's title and how many of its lessons are done, or a title alone.
struct LessonGroupHeader: View {
    let title: String
    var lessons: [CourseLesson]?

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        layout {
            JapaneseText(title)
                .breaksBetweenPhrases()
                .font(.headline)
                .foregroundStyle(palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let lessons {
                Text(CourseWording.groupProgress(lessons))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
        }
        .textCase(nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
