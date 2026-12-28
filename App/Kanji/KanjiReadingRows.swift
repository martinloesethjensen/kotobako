import SwiftUI
import VerbKit

/// A kanji's on and kun readings, a row each, with a button that says them.
struct KanjiReadingRows: View {
    let entry: KanjiEntry
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if !entry.on.isEmpty { row("On", entry.on) }
            if !entry.on.isEmpty && !entry.kun.isEmpty { Divider().overlay(palette.rule) }
            if !entry.kun.isEmpty { row("Kun", entry.kun) }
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
