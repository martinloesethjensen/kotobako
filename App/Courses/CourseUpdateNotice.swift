import SwiftUI
import VerbKit

/// "… was updated": what the author did, "See what changed" and "OK". Both acknowledge the update, so it
/// shows once. The page that shows it presents `whatChanged` (the notice is gone by then) and gives it a
/// card or a list row.
struct CourseUpdateNotice: View {
    let course: CatalogueCourse
    let changes: CourseChanges
    @Binding var whatChanged: WhatChanged?

    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue

    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    var body: some View {
        CourseNotice(title: CourseWording.updated(course.title),
                     detail: CourseWording.updateSummary(changes, author: course.author)) {
            Button("See what changed", action: seeWhatChanged)
                .buttonStyle(.paperSecondaryInline)
            Button("OK") { courseStore.acknowledge(course.id, in: context) }
                .buttonStyle(.paperInline)
        }
    }

    private func seeWhatChanged() {
        let context = context
        guard let before = courseStore.course else { return }
        courseStore.acknowledge(course.id, in: context)
        whatChanged = WhatChanged(
            course: course, changes: changes, before: before, after: courseStore.course ?? before, context: context
        ) {
            LessonItem.resolve($0, verbs: verbStore.verbs, words: wordsStore.words, grammar: verbStore.grammarPoints,
                               counters: countersStore.counters)
        }
    }
}

/// A calm notice of the course screens: a title, a sentence and its buttons, on the surface its page
/// gives it. Never red.
struct CourseNotice<Actions: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions

    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            JapaneseText(title)
                .font(.headline)
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            JapaneseText(detail)
                .font(.subheadline)
                .foregroundStyle(palette.ink)
            // One above the other when they don't fit on a line (large text).
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { actions }
                VStack(alignment: .leading, spacing: 10) { actions }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 4)
    }
}

#if DEBUG
#Preview("Updated, light") { CoursePreview.myCourse(.updated) }
#Preview("Updated, dark") { CoursePreview.myCourse(.updated).preferredColorScheme(.dark) }
#Preview("Updated, large text") { CoursePreview.myCourse(.updated).dynamicTypeSize(.accessibility2) }
#Preview("Updated, course page, light") { CoursePreview.updatedOverview() }
#Preview("Updated, course page, dark") { CoursePreview.updatedOverview().preferredColorScheme(.dark) }
#endif
