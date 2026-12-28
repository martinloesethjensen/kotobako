import SwiftUI
import VerbKit

/// "In Kotobako": the verbs, counters and counted words written with a kanji, each opening its page. The
/// kanji page and the stroke-order sheet show the same list.
struct KanjiUsesSection: View {
    let character: Character

    @Environment(VerbStore.self) private var verbStore: VerbStore?
    @Environment(CountersStore.self) private var countersStore: CountersStore?
    @Environment(\.openRoute) private var openRoute
    @Environment(\.palette) private var palette

    var body: some View {
        let counters = countersStore?.counters ?? []
        let uses = KanjiUses(of: character, verbs: verbStore?.verbs ?? [], counters: counters)
        if !uses.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader("In Kotobako")
                VStack(spacing: 0) {
                    ForEach(uses.verbs) { verb in
                        row(.verb(verb.id), units: verb.dictionaryUnits, meaning: verb.meaning,
                            isFirst: verb == uses.verbs.first)
                    }
                    ForEach(uses.counters) { counter in
                        row(.counter(counter.id), units: counter.headwordUnits,
                            meaning: "Counter: \(counter.shortMeaning)",
                            isFirst: uses.verbs.isEmpty && counter == uses.counters.first)
                    }
                    // A counted word has no page of its own, so its row names the counter it opens.
                    ForEach(uses.things) { use in
                        row(.counter(use.counterID),
                            units: [TextUnit(text: use.thing.word, reading: use.thing.kana)],
                            meaning: use.thing.meaning,
                            countedWith: counters.first { $0.id == use.counterID },
                            isFirst: uses.verbs.isEmpty && uses.counters.isEmpty && use == uses.things.first)
                    }
                }
                .paperCard(cornerRadius: 14)
            }
        }
    }

    private func row(_ route: Route, units: [TextUnit], meaning: String, countedWith: Counter? = nil,
                     isFirst: Bool) -> some View {
        VStack(spacing: 0) {
            if !isFirst { Divider().overlay(palette.rule) }
            Button { openRoute(route) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    JapaneseText(units: units)
                        .flushLeading()
                        .font(.headword(.title3))
                        .foregroundStyle(palette.ink)
                        .fixedSize(horizontal: true, vertical: false)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(meaning)
                            .font(.subheadline)
                        if let countedWith {
                            HStack(alignment: .firstTextBaseline, spacing: 4) {
                                Text(KanjiDisplay.countedWith)
                                JapaneseText(units: countedWith.headwordUnits)
                            }
                            .font(.caption)
                        }
                    }
                    .foregroundStyle(palette.muted)
                    .multilineTextAlignment(.leading)
                    Spacer(minLength: 0)
                    RowChevron()
                }
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}
