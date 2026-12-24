import SwiftUI
import VerbKit

/// The overview a picker row opens: a reviewer's course or a textbook. `onFinish` runs once the
/// learner should be looking at My course.
struct CourseSelectionView: View {
    let selection: CoursePickerSelection
    let onFinish: () -> Void

    @Environment(VerbStore.self) private var verbStore

    var body: some View {
        switch selection {
        case let .course(id):
            CourseOverviewView(courseID: id, onFinish: onFinish)
        case let .textbook(id):
            if let book = verbStore.textbooks.first(where: { $0.id == id }) {
                TextbookOverviewView(book: book, onFinish: onFinish)
            }
        }
    }
}

/// A course before it is started: who wrote it, what is in it, and the lessons in teaching order.
/// Read only: nothing changes My course until Start.
struct CourseOverviewView: View {
    let courseID: String
    let onFinish: () -> Void

    @Environment(\.palette) private var palette
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    /// The lesson being looked at, with the course as it was when it opened.
    @State private var openLesson: CourseLessonView.Place?
    @State private var whatChanged: WhatChanged?

    var body: some View {
        // A real container, so an update that changes the branch leaves an open lesson alone.
        ZStack {
            if let course = catalogue.course(id: courseID) {
                overview(course)
            } else {
                unavailable
            }
        }
        .navigationDestination(item: $openLesson) { CourseLessonView($0) }
        // Out here, so it stays open when the notice it came from goes away.
        .sheet(item: $whatChanged) { WhatChangedSheet(changed: $0) }
    }

    /// Withdrawn, or not known (yet): a link must not claim a course is gone before it has arrived.
    @ViewBuilder
    private var unavailable: some View {
        Group {
            switch catalogue.availability {
            case .loading:
                PaperEmptyState("Getting courses…", message: "The textbooks work in the meantime.")
            case .offlineWithoutFile:
                PaperEmptyState("Courses download with the app's data",
                                message: "They'll appear here next time you're online. Nothing to do.")
            case .ready:
                let mine = courseStore.course
                // Courses sync late, so an unknown id, or a course My course follows, may simply not have
                // arrived yet.
                if catalogue.isWithdrawn(courseID) || mine?.wasWithdrawn(courseID) == true {
                    PaperEmptyState("No longer offered",
                                    message: CourseWording.noLongerOffered(mine?.knownTitle(ofCourse: courseID))) {
                        Button("Open My course", action: onFinish)
                    }
                } else {
                    PaperEmptyState("Course not found", message: "It may arrive with the next data update.") {
                        Button("Open My course", action: onFinish)
                    }
                }
            }
        }
        .emptyDetailPage()
    }

    private func overview(_ course: CatalogueCourse) -> some View {
        let context = CourseContext.current(
            verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue
        )
        let known = context.known
        let isInMyCourse = CourseSource.course(course).startStep(for: courseStore.course, in: context) == .open
        let update = courseStore.course?.pendingUpdates(in: context).first { $0.course.id == course.id }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let update {
                    CourseUpdateNotice(course: update.course, changes: update.changes, whatChanged: $whatChanged)
                        .paperCard()
                }
                header(course)
                counts(course, known: known)
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader("Lessons") {
                        Text("in teaching order")
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    ForEach(Array(course.lessons.enumerated()), id: \.element.id) { index, lesson in
                        Button { openLesson = .preview(course, index: index) } label: {
                            lessonRow(lesson, number: index + 1, items: lesson.items(knownTo: known).count)
                        }
                        .buttonStyle(.plain)
                    }
                    footnote(isInMyCourse
                        ? "Open a lesson to look at it."
                        : "Open a lesson to look before you start. Nothing is added to My course until you tap Start.")
                }
                VStack(alignment: .leading, spacing: 4) {
                    JapaneseText("Written by \(CourseWording.authorInSentence(course.author)). Checked by a second teacher before it shipped.")
                        .font(.footnote)
                        .foregroundStyle(palette.muted)
                    footnote("In the app since \(CourseWording.since(course.since)) · updated with the app's data.")
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .paperBackground()
        .courseStartBar(.course(course), onFinish: onFinish)
        .navigationTitle("Course")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear {
            var opened = OpenedCourses(defaults: .appGroup)
            opened.markOpened(course.id)
        }
    }

    private func header(_ course: CatalogueCourse) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Course")
                .font(.caption.weight(.bold))
                .textCase(.uppercase)
                .foregroundStyle(palette.muted)
            JapaneseText(course.title)
                .breaksBetweenPhrases()
                .font(.title.weight(.bold))
                .foregroundStyle(palette.ink)
                .accessibilityAddTraits(.isHeader)
            WrappingFlowLayout(spacing: 6) {
                JapaneseText(CourseWording.credit(course.author))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                ForEach(course.levels, id: \.self) { LevelBadge(level: $0, emphasis: .header) }
                Text(CourseWording.lessonCount(course.lessons.count))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
            }
            JapaneseText(course.summary)
                .foregroundStyle(palette.ink)
        }
    }

    private func counts(_ course: CatalogueCourse, known: KnownItems) -> some View {
        let cells: [(ItemKind, String)] = [
            (.verb, "verbs"), (.word, "words"), (.grammar, "grammar"), (.counter, "counters"), (.example, "examples"),
        ]
        // Five columns don't fit accessibility sizes: one row per kind there.
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(spacing: 4))
        // A kind the course has none of is left out, not shown as 0.
        let present = cells.filter { course.count(of: $0.0, knownTo: known) > 0 }
        return layout {
            ForEach(present, id: \.0) { kind, label in
                let count = course.count(of: kind, knownTo: known)
                VStack(spacing: 2) {
                    Text("\(count)")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    Text(label)
                        .font(.caption2)
                        .foregroundStyle(palette.muted)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, alignment: typeSize.isAccessibilitySize ? .leading : .center)
                .accessibilityElement(children: .combine)
            }
        }
        .paperCard()
    }

    private func lessonRow(_ lesson: CatalogueLesson, number: Int, items: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text("\(number)")
                .font(.headline.monospacedDigit())
                .foregroundStyle(palette.muted)
            VStack(alignment: .leading, spacing: 4) {
                JapaneseText(lesson.title)
                    .breaksBetweenPhrases()
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                JapaneseText(lesson.goal)
                    .font(.subheadline)
                    .foregroundStyle(palette.ink)
                Text(CourseWording.itemCount(items))
                    .font(.caption)
                    .foregroundStyle(palette.muted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            RowChevron()
        }
        .multilineTextAlignment(.leading)
        .paperCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(palette.muted)
    }
}

#if DEBUG
#Preview("Course") {
    CoursePreview.host(file: CoursePreview.samples) {
        CourseOverviewView(courseID: "sample1", onFinish: {})
    }
}

#Preview("Course not found") {
    CoursePreview.host(file: CoursePreview.samples) {
        CourseOverviewView(courseID: "gone00", onFinish: {})
    }
}
#endif
