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

/// A lesson in My course: done or not, its name, what it holds, and "Edited" or "unreviewed".
struct CourseLessonRow: View {
    let lesson: CourseLesson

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
                        .breaksOnlyAfter("・")
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                    Text(CourseWording.counts(lesson.items))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if lesson.isEdited || lesson.unreviewed {
                    VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 4) {
                        if lesson.isEdited { pill("Edited") }
                        if lesson.unreviewed { pill("unreviewed") }
                    }
                }
            }
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func pill(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(palette.muted)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .overlay(Capsule().strokeBorder(palette.rule, lineWidth: 1))
            .fixedSize()
    }
}
