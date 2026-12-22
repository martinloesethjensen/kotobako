import SwiftUI
import VerbKit

/// A textbook before it is started: the lessons that have mapped grammar. Lesson numbers only.
struct TextbookOverviewView: View {
    let book: Textbook
    let onFinish: () -> Void

    @Environment(\.palette) private var palette
    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue

    var body: some View {
        let context = CourseContext.current(
            verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue
        )
        let lessons = MyCourse.starting(from: [book.id], in: context).resolved(in: context)
        let isInMyCourse = CourseSource.book(book.id).startStep(for: courseStore.course, in: context) == .open
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Textbook")
                        .font(.caption.weight(.bold))
                        .textCase(.uppercase)
                        .foregroundStyle(palette.muted)
                    Text(book.title)
                        .font(.title.weight(.bold))
                        .foregroundStyle(palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(CourseWording.textbookLessons(book))
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                VStack(alignment: .leading, spacing: 10) {
                    SectionHeader("Lessons") {
                        Text("in teaching order")
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                    ForEach(lessons) { lesson in
                        if let key = lesson.textbookLesson {
                            lessonRow(key.lesson, grammar: lesson.grammarIDs.count, unreviewed: lesson.unreviewed)
                        }
                    }
                    if !isInMyCourse {
                        Text("Nothing is added to My course until you tap Start.")
                            .font(.footnote)
                            .foregroundStyle(palette.muted)
                    }
                }
            }
            .frame(maxWidth: 640, alignment: .leading)
            .padding()
            .frame(maxWidth: .infinity)
        }
        .paperBackground()
        .courseStartBar(.book(book.id), onFinish: onFinish)
        .navigationTitle("Textbook")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func lessonRow(_ number: Int, grammar: Int, unreviewed: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Lesson \(number)")
                    .font(.headline)
                    .foregroundStyle(palette.ink)
                if unreviewed {
                    Text("unreviewed")
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(grammar) grammar")
                .font(.subheadline)
                .foregroundStyle(palette.muted)
        }
        .paperCard()
        .accessibilityElement(children: .combine)
    }
}

#if DEBUG
#Preview("Textbook") {
    CoursePreview.host(file: CoursePreview.samples) {
        TextbookOverviewView(book: CoursePreview.textbooks[0], onFinish: {})
    }
}
#endif
