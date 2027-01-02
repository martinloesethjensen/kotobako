import SwiftUI

/// A lesson of My course on its own, opened from the Today card.
struct TodayLessonSheet: View {
    let lesson: UUID

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            CourseLessonView(.myCourse(lesson))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 640)
        #endif
    }
}
