import SwiftUI
import VerbKit

/// A kanji and its first meaning, for the kanji list's tiles; a star when it is a favourite.
struct KanjiTile: View {
    let entry: KanjiEntry
    let isFavourite: Bool
    @Environment(\.palette) private var palette

    var body: some View {
        VStack(spacing: 2) {
            Text(String(entry.character))
                .font(.headword(.title))
                .foregroundStyle(palette.ink)
            Text(entry.meanings.first ?? " ")
                .font(.caption2)
                .foregroundStyle(palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(palette.card, in: RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(palette.rule, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if isFavourite {
                Image(systemName: "star.fill")
                    .font(.caption2)
                    .foregroundStyle(.yellow)
                    .padding(5)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(String(entry.character)), \(entry.meanings.first ?? "")")
        .accessibilityValue(isFavourite ? "Favourite" : "")
        .accessibilityAddTraits(.isButton)
    }
}

/// A kanji with its meanings and readings, for search results and the kanji list's rows. `matched` is the
/// reading a search found it by, shown first and in ink.
struct KanjiRowLabel: View {
    let entry: KanjiEntry
    var matched: String?
    @Environment(\.palette) private var palette

    var body: some View {
        Text(String(entry.character))
            .font(.headword(.title))
            .foregroundStyle(palette.ink)
            .frame(minWidth: 36)
        VStack(alignment: .leading, spacing: 2) {
            if !entry.meanings.isEmpty {
                Text(entry.meanings.joined(separator: ", "))
                    .foregroundStyle(palette.ink)
            }
            readings
                .font(.subheadline)
                .foregroundStyle(palette.muted)
                .lineLimit(2)
                .environment(\.locale, Locale(identifier: "ja"))
        }
        .multilineTextAlignment(.leading)
    }

    /// Both parts are interpolated, as a `Text` made straight from the string sets a gap before "(".
    private var readings: Text {
        let others = KanjiDisplay.readings(entry, except: matched)
        guard let matched else { return Text("\(others)") }
        let marked = Text("\(KanjiDisplay.unbroken(matched))").fontWeight(.semibold).foregroundStyle(palette.ink)
        return others.isEmpty ? marked : Text("\(marked)・\(others)")
    }
}
