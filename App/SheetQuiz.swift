import Foundation
import Observation

/// A quiz running over a sheet (a lesson of My course), which `RootView` doesn't present and so
/// couldn't see. While it runs, a link waits here for "Leave the quiz?" instead of closing the sheet
/// and the quiz with it. `RootView` owns it and puts it in the environment.
@MainActor
@Observable
final class SheetQuiz {
    /// Set by the page that shows the quiz.
    var isRunning = false {
        didSet { if !isRunning { waitingLink = nil } }
    }
    /// A link that arrived during the quiz, waiting for the learner's answer.
    var waitingLink: URL?
    /// A link to open now that the quiz has closed; `RootView` closes the sheet, opens it and clears this.
    var linkToOpen: URL?
}
