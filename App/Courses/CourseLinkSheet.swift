import SwiftUI
import VerbKit

/// What a `kotobako://course/<id>` link opens: the course's overview, which turns into My course
/// once the learner starts it or asks to see My course.
struct CourseLinkSheet: View {
    let courseID: String

    @Environment(\.dismiss) private var dismiss
    @State private var showsMyCourse = false

    var body: some View {
        NavigationStack {
            Group {
                if showsMyCourse {
                    MyCourseView()
                } else {
                    CourseOverviewView(courseID: courseID, onFinish: { showsMyCourse = true })
                }
            }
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
