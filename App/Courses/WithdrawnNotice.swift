import SwiftUI
import VerbKit

/// "… is no longer offered": its lessons are the learner's own now. OK dismisses it for good.
struct WithdrawnNotice: View {
    let notice: WithdrawnCourseNotice

    @Environment(CourseStore.self) private var courseStore

    var body: some View {
        CourseNotice(title: CourseWording.withdrawn(notice.title),
                     detail: CourseWording.withdrawnDetail(notice.lessonCount)) {
            Button("OK") { courseStore.dismissWithdrawnNotice(notice.courseID) }
                .buttonStyle(.paperInline)
        }
    }
}

#if DEBUG
#Preview("Withdrawn, light") { CoursePreview.myCourse(.withdrawn) }
#Preview("Withdrawn, dark") { CoursePreview.myCourse(.withdrawn).preferredColorScheme(.dark) }
#endif
