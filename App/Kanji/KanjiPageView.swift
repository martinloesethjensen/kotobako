import SwiftUI
import VerbKit

/// One kanji's page: how it is written, its meanings and readings, and the app's pages with words that use it.
struct KanjiPageView: View {
    let character: Character

    @Environment(KanjiStore.self) private var store: KanjiStore?
    @Environment(\.palette) private var palette
    @AppStorage(FavouriteKanji.defaultsKey, store: .appGroup) private var favouritesRaw = ""
    @State private var strokeOrder: KanjiSheetRequest?

    private var isFavourite: Bool { FavouriteKanji(rawValue: favouritesRaw).contains(character) }

    var body: some View {
        Group {
            if let entry = store?.entry(for: character) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        header(entry)
                        if !entry.on.isEmpty || !entry.kun.isEmpty { readings(entry) }
                        KanjiUsesSection(character: character)
                        Text(KanjiDisplay.credit)
                            .font(.caption2)
                            .foregroundStyle(palette.muted)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                }
            } else {
                PaperEmptyState("No data for \(String(character))")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .paperBackground()
        .navigationTitle(String(character))
        #if os(iOS)
        // The header already shows the kanji large; the title stays set for the back button and VoiceOver.
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(removing: .title)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(isFavourite ? "Remove from favourites" : "Add to favourites",
                       systemImage: isFavourite ? "star.fill" : "star") {
                    var favourites = FavouriteKanji(rawValue: favouritesRaw)
                    favourites.toggle(character)
                    favouritesRaw = favourites.rawValue
                }
            }
        }
        .kanjiSheet($strokeOrder)
        .dismissOnLink { strokeOrder = nil }
    }

    // MARK: Header

    private func header(_ entry: KanjiEntry) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 16) {
                drawing(entry).frame(width: 148, height: 148)
                summary(entry).frame(minWidth: 160, maxWidth: .infinity, alignment: .leading)
            }
            VStack(alignment: .leading, spacing: 12) {
                drawing(entry).frame(width: 148, height: 148)
                summary(entry)
            }
        }
    }

    private func drawing(_ entry: KanjiEntry) -> some View {
        KanjiStrokeCanvas(strokes: entry.parsedStrokes, shown: entry.strokes.count, highlightsCurrent: false,
                          showsNumbers: false, showsStartDot: false)
            .padding(4)
            .background(palette.card, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(palette.rule, lineWidth: 1))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(String(character))
    }

    private func summary(_ entry: KanjiEntry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if !entry.meanings.isEmpty {
                Text(entry.meanings.joined(separator: ", "))
                    .font(.title2.weight(.bold))
                    .foregroundStyle(palette.ink)
            }
            Text(KanjiDisplay.strokeSummary(entry))
                .font(.subheadline)
                .foregroundStyle(palette.muted)
            Button("Stroke order", systemImage: "play") {
                strokeOrder = KanjiSheetRequest(character: character)
            }
            .buttonStyle(.paperSecondaryInline)
            .padding(.top, 8)
        }
    }

    // MARK: Readings

    private func readings(_ entry: KanjiEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Readings")
            VStack(alignment: .leading, spacing: 10) {
                if !entry.on.isEmpty { readingRow("On", entry.on) }
                if !entry.on.isEmpty && !entry.kun.isEmpty { Divider().overlay(palette.rule) }
                if !entry.kun.isEmpty { readingRow("Kun", entry.kun) }
            }
            .paperCard(cornerRadius: 14)
        }
    }

    private func readingRow(_ label: String, _ readings: [String]) -> some View {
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
