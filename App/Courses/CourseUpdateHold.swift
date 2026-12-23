import SwiftUI
import VerbKit

/// The lessons on screen, opened or being edited. While there is one, a data update isn't applied to My
/// course, so nothing moves under the learner. `RootView` owns it and puts it in the environment.
@MainActor
@Observable
final class CourseUpdateHold {
    /// By screen rather than a count, so a screen that appears twice still lets go.
    private var screens: Set<UUID> = []

    var isHeld: Bool { !screens.isEmpty }

    func hold(_ screen: UUID) { screens.insert(screen) }
    func release(_ screen: UUID) { screens.remove(screen) }
}

extension View {
    /// Keeps data updates out of My course while this screen shows.
    func holdsCourseUpdates() -> some View {
        modifier(HoldsCourseUpdates())
    }

    /// Brings My course in line with the course catalogue (`CourseStore.reconcile`) now and whenever it
    /// changes, but not while a lesson or its quiz is on screen: then once that closes. Once, in `RootView`.
    func reconcilesMyCourse() -> some View {
        modifier(ReconcilesMyCourse())
    }
}

private struct HoldsCourseUpdates: ViewModifier {
    @Environment(CourseUpdateHold.self) private var hold: CourseUpdateHold?
    @State private var screen = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { hold?.hold(screen) }
            .onDisappear { hold?.release(screen) }
    }
}

private struct ReconcilesMyCourse: ViewModifier {
    /// What My course is brought in line with.
    private struct Offer: Equatable {
        var courses: [CatalogueCourse]
        var withdrawn: Set<String>
    }

    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    @Environment(CourseUpdateHold.self) private var hold
    @Environment(SheetQuiz.self) private var sheetQuiz

    /// Nil while held, so letting go counts as a change.
    private var offer: Offer? {
        hold.isHeld || sheetQuiz.isRunning ? nil : Offer(courses: catalogue.courses, withdrawn: catalogue.withdrawn)
    }

    func body(content: Content) -> some View {
        content.onChange(of: offer, initial: true) { _, offer in
            guard offer != nil else { return }
            courseStore.reconcile(in: .current(
                verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue))
        }
    }
}
