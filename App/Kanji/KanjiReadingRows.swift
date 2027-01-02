import SwiftUI
import VerbKit

/// A kanji's on and kun readings, a row each, with a button that says them.
struct KanjiReadingRows: View {
    let entry: KanjiEntry
    /// Shows only the first few of each kind, those an app verb uses first, with a button for the rest.
    var isShort = false
    @Environment(VerbStore.self) private var verbStore: VerbStore?
    @Environment(\.palette) private var palette
    @State private var showsAll = false

    private var kun: [String] {
        isShort ? KanjiReading.appVerbsFirst(entry.kun, verbs: KanjiUses(
            of: entry.character, verbs: verbStore?.verbs ?? [], counters: []
        ).verbs) : entry.kun
    }

    private func shown(_ readings: [String]) -> [String] {
        isShort && !showsAll ? KanjiReading.preview(readings) : readings
    }

    private var hidesSome: Bool {
        isShort && [entry.on, kun].contains { KanjiReading.preview($0).count < $0.count }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !entry.on.isEmpty { row("On", shown(entry.on)) }
            if !entry.on.isEmpty && !entry.kun.isEmpty { Divider().overlay(palette.rule) }
            if !entry.kun.isEmpty { row("Kun", shown(kun)) }
            if hidesSome {
                Button(showsAll ? "Show fewer readings" : "Show all readings") { showsAll.toggle() }
                    .buttonStyle(.paperSecondaryInline)
            }
        }
    }

    private func row(_ label: String, _ readings: [String]) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label)
                .font(.footnote)
                .foregroundStyle(palette.muted)
                .frame(minWidth: 28, alignment: .leading)
            Text("\(KanjiDisplay.joined(readings))")
                .foregroundStyle(palette.ink)
                .environment(\.locale, Locale(identifier: "ja"))
                .frame(maxWidth: .infinity, alignment: .leading)
            SpeakButton(text: KanjiDisplay.spoken(readings))
        }
    }
}
