import SwiftUI
import VerbKit

/// A counter as a list row in search results: the counter, its reading and meaning, its symbol and level.
struct CounterRow: View {
    @Environment(\.palette) private var palette
    let counter: Counter
    @AppStorage(FuriganaSetting.defaultsKey, store: .appGroup) private var showFurigana = true

    var body: some View {
        HStack(spacing: 12) {
            JapaneseText(units: counter.headwordUnits)
                .font(.headword(.title))
                .foregroundStyle(palette.ink)
                .frame(minWidth: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // With furigana on, the reading is already over the counter.
                    if !showFurigana || counter.reading == counter.counter {
                        Text(counter.reading)
                            .font(.body)
                    }
                    LevelBadge(level: counter.jlpt)
                }
                Text(counter.meaning)
                    .font(.caption)
                    .foregroundStyle(palette.muted)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: counter.symbol)
                .foregroundStyle(palette.muted)
                .accessibilityHidden(true)
            RowChevron()
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
