import SwiftUI
import VerbKit

/// Search results: the reading line, a paper card per kind, and the hidden-levels row.
struct SearchResultsList: View {
    let query: String
    let results: GlobalSearchResults
    @Binding var scope: SearchScope
    let onShowHidden: () -> Void
    /// Records the query as recent, then opens the result.
    let open: (SearchDestination) -> Void

    @Environment(WordBankStore.self) private var wordBank
    @Environment(\.palette) private var palette

    var body: some View {
        ScrollView {
            // Lazy, as is each section's card: a short query can match nearly everything (every verb
            // meaning has "to", every verb a た form), and only the rows on screen should be built.
            LazyVStack(alignment: .leading, spacing: 18) {
                SearchScopeChips(scope: $scope)
                Text(SearchDisplay.resultsLine(query: query, readingAs: results.readingAs, count: results.count))
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .padding(.horizontal, 16)

                Group {
                    if queryIsKanji { kanjiSections }
                    if !results.verbs.isEmpty {
                        section("Verbs") { ForEach(results.verbs) { verbRow($0) } }
                    }
                    if !queryIsKanji { kanjiSections }
                    if !results.grammar.isEmpty {
                        section("Grammar") { ForEach(results.grammar) { grammarRow($0) } }
                    }
                    if !results.counters.isEmpty {
                        section("Counters") { counterRows }
                    }
                    if !results.wordBank.isEmpty {
                        section("Word Bank") { ForEach(results.wordBank) { wordBankRow($0.entry) } }
                    }
                    if results.hiddenCount > 0 { hiddenRow }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 12)
        }
    }

    // MARK: Sections

    /// How many kanji show beside the other parts' results; the Kanji chip shows them all.
    private static let kanjiPreviewCount = 5

    /// Someone who types 食 is looking for that kanji, so it comes before the verbs.
    private var queryIsKanji: Bool { !query.isEmpty && query.allSatisfy(FuriganaDictionary.isKanji) }

    /// In the Kanji scope every match, the app's own kanji apart from the rest; else the best few.
    @ViewBuilder
    private var kanjiSections: some View {
        if scope == .kanji {
            let inApp = results.kanji.filter(\.isInApp)
            let others = results.kanji.filter { !$0.isInApp }
            if !inApp.isEmpty {
                section("Used in the app") { ForEach(inApp) { kanjiRow($0) } }
            }
            if !others.isEmpty {
                section(inApp.isEmpty ? "Kanji" : "Other kanji") { ForEach(others) { kanjiRow($0) } }
            }
        } else if !results.kanji.isEmpty {
            section("Kanji") { ForEach(results.kanji.prefix(Self.kanjiPreviewCount)) { kanjiRow($0) } }
            if results.kanji.count > Self.kanjiPreviewCount {
                moreRow(SearchDisplay.moreKanji(results.kanji.count - Self.kanjiPreviewCount), action: "Show all") {
                    scope = .kanji
                }
            }
        }
    }

    private func section(_ title: String, @ViewBuilder rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader(title)
            LazyVStack(spacing: 0) {
                Group(subviews: rows()) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.offset) { index, subview in
                        if index > 0 { Divider().overlay(palette.rule) }
                        subview
                    }
                }
            }
            .paperCard(cornerRadius: 14)
        }
    }

    private func row(_ destination: SearchDestination, @ViewBuilder content: () -> some View) -> some View {
        Button {
            open(destination)
        } label: {
            HStack(spacing: 12) {
                content()
                Spacer(minLength: 0)
                RowChevron()
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: Rows

    private func verbRow(_ verb: Verb) -> some View {
        row(.route(.verb(verb.id))) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    JapaneseText(units: verb.dictionaryUnits)
                        .font(.headword(.title3))
                        .foregroundStyle(palette.ink)
                    Text(verb.meaning)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                TypeLabel(verb.type, teGroup: verb.teGroup)
            }
            LevelBadge(level: verb.jlpt)
        }
    }

    private func grammarRow(_ point: GrammarPoint) -> some View {
        row(.route(.grammar(point.id))) {
            VStack(alignment: .leading, spacing: 3) {
                JapaneseText(point.title).breaksOnlyAfter("・")
                    .font(.headword(.body))
                    .foregroundStyle(palette.ink)
                JapaneseText(point.summary)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .lineLimit(1)
            }
            LevelBadge(range: point.levelRange)
        }
    }

    private func kanjiRow(_ match: KanjiMatch) -> some View {
        row(.kanji(match.entry.character)) {
            Text(String(match.entry.character))
                .font(.headword(.title))
                .foregroundStyle(palette.ink)
                .frame(minWidth: 36)
            VStack(alignment: .leading, spacing: 2) {
                if !match.entry.meanings.isEmpty {
                    Text(match.entry.meanings.joined(separator: ", "))
                        .foregroundStyle(palette.ink)
                }
                kanjiReadings(match)
                    .font(.subheadline)
                    .lineLimit(2)
                    .foregroundStyle(palette.muted)
                    .environment(\.locale, Locale(identifier: "ja"))
            }
            .multilineTextAlignment(.leading)
        }
    }

    /// The readings, the one the query matched first and in ink.
    private func kanjiReadings(_ match: KanjiMatch) -> Text {
        let readings = SearchDisplay.readings(match)
        guard let matched = readings.matched else { return Text(readings.others) }
        let marked = Text(matched).fontWeight(.semibold).foregroundStyle(palette.ink)
        return readings.others.isEmpty ? marked : Text("\(marked)・\(readings.others)")
    }

    @ViewBuilder
    private var counterRows: some View {
        ForEach(results.counters.groups) { group in
            row(.route(.counterGroup(group.id))) {
                VStack(alignment: .leading, spacing: 2) {
                    JapaneseText(group.title).foregroundStyle(palette.ink)
                    JapaneseText(group.summary).font(.subheadline).foregroundStyle(palette.muted).lineLimit(1)
                }
            }
        }
        ForEach(results.counters.counters) { counter in
            row(.route(.counter(counter.id))) {
                JapaneseText(units: [Self.unit(counter.counter, reading: counter.reading)])
                    .font(.headword(.title2))
                    .foregroundStyle(palette.ink)
                    .frame(minWidth: 36)
                Text(counter.meaning).foregroundStyle(palette.ink)
                LevelBadge(level: counter.jlpt)
            }
        }
        ForEach(Array(results.counters.forms.enumerated()), id: \.offset) { _, form in
            row(.route(.counter(form.counter.id))) {
                JapaneseText(units: [Self.unit(form.counter.written(form.number), reading: form.reading)])
                    .font(.headword(.body))
                    .foregroundStyle(palette.ink)
                Text(form.reading).foregroundStyle(palette.muted)
            }
        }
        ForEach(Array(results.counters.things.enumerated()), id: \.offset) { _, match in
            if let counter = match.counters.first {
                row(.route(.counter(counter.id))) {
                    VStack(alignment: .leading, spacing: 2) {
                        JapaneseText(units: [Self.unit(match.thing.word, reading: match.thing.kana)])
                            .foregroundStyle(palette.ink)
                        Text(match.thing.meaning).font(.subheadline).foregroundStyle(palette.muted)
                    }
                    Spacer(minLength: 8)
                    JapaneseText(units: [Self.unit(counter.counter, reading: counter.reading)])
                        .font(.headword(.title3))
                        .foregroundStyle(palette.ink)
                }
            }
        }
    }

    private func wordBankRow(_ entry: WordBankEntryValue) -> some View {
        row(.wordBankEntry(entry.id)) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    JapaneseText(entry.text)
                        .font(.headword(.title3))
                        .foregroundStyle(palette.ink)
                    if let meaning = entry.senses.first?.meaning {
                        Text(meaning).font(.subheadline).foregroundStyle(palette.muted)
                    }
                }
                if let folderID = entry.folderID {
                    JapaneseText("Folder: " + wordBank.tree.path(of: folderID).map(\.name).joined(separator: " › "))
                        .font(.caption)
                        .foregroundStyle(palette.muted)
                }
            }
        }
    }

    /// A whole word with the reading the data already gives (not looked up per kanji); no ruby for kana.
    private static func unit(_ text: String, reading: String) -> TextUnit {
        TextUnit(text: text, reading: text.contains(where: FuriganaDictionary.isKanji) ? reading : nil)
    }

    private var hiddenRow: some View {
        moreRow(SearchDisplay.hiddenLine(count: results.hiddenCount, levels: results.hiddenLevels), action: "Show",
                perform: onShowHidden)
    }

    /// A dashed row that says what is left out, with a button to show it.
    private func moreRow(_ line: String, action: String, perform: @escaping () -> Void) -> some View {
        HStack {
            Text(line)
                .font(.subheadline)
                .foregroundStyle(palette.muted)
            Spacer(minLength: 8)
            Button(action, action: perform)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.button)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(palette.rule, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
    }
}

/// Where a search result leads.
enum SearchDestination {
    case route(Route)
    case wordBankEntry(UUID)
    case kanji(Character)
}
