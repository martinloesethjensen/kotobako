import SwiftUI
import VerbKit

/// The lesson of My course an editor sheet is open for.
struct EditedLesson: Identifiable {
    let id: UUID
}

/// "Edit lesson": every item of one lesson of My course, to take out or reorder, plus Add grammar,
/// Rename and Delete. A course or textbook lesson's taken-out items are listed to put back. Each
/// change is saved as it is made.
struct LessonEditorSheet: View {
    let lessonID: UUID

    @Environment(\.dismiss) private var dismiss
    @Environment(\.palette) private var palette
    @Environment(VerbStore.self) private var verbStore
    @Environment(WordsStore.self) private var wordsStore
    @Environment(CountersStore.self) private var countersStore
    @Environment(CourseStore.self) private var courseStore
    @Environment(CourseCatalogueStore.self) private var catalogue
    @State private var addingGrammar = false
    @State private var dialogs = LessonDialogs()

    private var context: CourseContext {
        .current(verbStore: verbStore, wordsStore: wordsStore, countersStore: countersStore, catalogue: catalogue)
    }

    var body: some View {
        let context = context
        let lesson = courseStore.course?.resolved(in: context).first { $0.id == lessonID }
        NavigationStack {
            Group {
                if let lesson {
                    editor(lesson, context: context)
                } else {
                    // Just deleted here: plain paper while the sheet closes.
                    Color.clear.emptyDetailPage()
                }
            }
            .navigationTitle("Edit lesson")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                // Not "Done": Edit turns into that while reordering.
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                #if os(iOS)
                if lesson?.items.isEmpty == false {
                    ToolbarItem(placement: .topBarTrailing) { EditButton() }
                }
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 420, minHeight: 520)
        #endif
    }

    private func editor(_ lesson: CourseLesson, context: CourseContext) -> some View {
        let items = LessonItem.resolve(
            lesson.items, verbs: verbStore.verbs, words: wordsStore.words, grammar: verbStore.grammarPoints,
            counters: countersStore.counters
        )
        let removed = LessonItem.resolve(
            courseStore.course?.removedItems(from: lessonID, in: context) ?? [], verbs: verbStore.verbs,
            words: wordsStore.words, grammar: verbStore.grammarPoints, counters: countersStore.counters
        )
        return List {
            Section {
                Button { dialogs.rename(lesson) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Name").font(.caption).foregroundStyle(palette.muted)
                            JapaneseText(lesson.name).breaksOnlyAfter("・").foregroundStyle(palette.ink)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text("Rename…")
                    }
                    .contentShape(Rectangle())
                }
            }
            .paperRow()
            Section {
                if items.isEmpty { Text("No items").foregroundStyle(palette.muted) }
                ForEach(items) { LessonEditorRow(item: $0) }
                    .onDelete { offsets in
                        let refs = offsets.map { items[$0].ref }
                        courseStore.edit { course in
                            for ref in refs { course.remove(ref, from: lessonID, in: context) }
                        }
                    }
                    .onMove { source, destination in
                        var refs = items.map(\.ref)
                        refs.move(fromOffsets: source, toOffset: destination)
                        courseStore.edit { $0.setOrder(refs, in: lessonID, in: context) }
                    }
                Button("Add grammar…") { addingGrammar = true }
                    .disabled(verbStore.grammarPoints.isEmpty)
            } header: {
                Text("In teaching order")
            }
            .paperRow()
            if !removed.isEmpty {
                Section {
                    ForEach(removed) { item in
                        HStack(spacing: 12) {
                            LessonEditorRow(item: item)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Put back") {
                                courseStore.edit { $0.add(item.ref, to: lessonID, in: context) }
                            }
                            // Only the button acts, not the whole row.
                            .buttonStyle(.borderless)
                        }
                    }
                } header: {
                    Text("Removed")
                }
                .paperRow()
            }
            Section {
                Button("Delete lesson", role: .destructive) { dialogs.delete(lesson) }
            }
            .paperRow()
        }
        .paperBackground()
        .lessonDialogs($dialogs, onDelete: { dismiss() })
        .sheet(isPresented: $addingGrammar) {
            GrammarPointPicker(points: verbStore.grammarPoints, existing: Set(lesson.grammarIDs)) { ids in
                courseStore.edit { course in
                    for id in ids { course.add(.grammar(id), to: lessonID, in: context) }
                }
            }
        }
    }
}

/// An item in the editor: its kind over the item itself.
private struct LessonEditorRow: View {
    let item: LessonItem

    @Environment(\.palette) private var palette
    @Environment(\.furiganaDictionary) private var furigana

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(CourseWording.singular(item.ref.kind))
                .font(.caption)
                .foregroundStyle(palette.muted)
            Group {
                switch item.content {
                case let .verb(verb): JapaneseText(units: verb.dictionaryUnits)
                case let .word(word): JapaneseText(units: word.headwordUnits)
                case let .grammar(point): JapaneseText(point.title).breaksOnlyAfter("・")
                case let .counter(counter): JapaneseText(units: counter.headwordUnits)
                case let .verbExample(example, _): JapaneseText(example.jp)
                case let .grammarExample(example, _): JapaneseText(example.jp)
                case let .counterExample(example, _):
                    JapaneseText(example.jp)
                        .environment(\.furiganaDictionary, furigana.map { example.furigana(over: $0) })
                }
            }
            .foregroundStyle(palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}
