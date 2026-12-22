import SwiftUI
import VerbKit

/// A reviewer's course in the picker: title, credit, levels, size, summary and where it was copied from.
struct CourseCard: View {
    let course: CatalogueCourse
    /// Shows the "New" pill until the course has been opened once.
    let isNew: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                // Not a flow layout: a long title has to wrap inside its own width.
                HStack(alignment: .top, spacing: 8) {
                    JapaneseText(course.title)
                        .font(.headline)
                        .foregroundStyle(palette.ink)
                    if isNew { newPill }
                }
                JapaneseText(CourseWording.credit(course.author))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                WrappingFlowLayout(spacing: 6) {
                    ForEach(course.levels, id: \.self) { LevelBadge(level: $0) }
                    Text(CourseWording.lessonCount(course.lessons.count))
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
                JapaneseText(course.summary)
                    .font(.subheadline)
                    .foregroundStyle(palette.ink)
                if let source = course.copiedFrom {
                    JapaneseText(CourseWording.copied(source))
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .paperCard()
        .contentShape(Rectangle())
    }

    private var newPill: some View {
        Text("New")
            .font(.caption2.weight(.bold))
            .foregroundStyle(palette.onButton)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(palette.button, in: Capsule())
    }
}
