import SwiftUI
import VerbKit

/// What the counter quiz sheet reports.
enum CounterQuizSelection {
    case whichCounter, readIt, askIt, biggerNumbers, mixed, weakSpots
}

/// Asks what to practise before a counter quiz starts. A row is disabled when it would build no
/// question under the current level settings; Weak spots comes first.
struct CounterQuizSheet: View {
    @Environment(\.palette) private var palette
    /// How many questions each row can build, and how many weak reading pairs there are.
    let whichCounterAvailable: Bool
    let readItAvailable: Bool
    let askItAvailable: Bool
    let biggerNumbersAvailable: Bool
    let weakSpotCount: Int
    var onStart: (CounterQuizSelection) -> Void
    var onCancel: () -> Void

    @State private var choice: CounterQuizSelection = .mixed

    private var mixedAvailable: Bool { whichCounterAvailable || readItAvailable || askItAvailable || biggerNumbersAvailable }

    private func isAvailable(_ value: CounterQuizSelection) -> Bool {
        switch value {
        case .weakSpots: weakSpotCount > 0
        case .whichCounter: whichCounterAvailable
        case .readIt: readItAvailable
        case .askIt: askItAvailable
        case .biggerNumbers: biggerNumbersAvailable
        case .mixed: mixedAvailable
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("Practise") {
                    row("Weak spots", detail: weakSpotsDetail, value: .weakSpots)
                    row("Which counter?", detail: "Pick 本 for 傘", value: .whichCounter)
                    row("Read it", detail: "三本 is さんぼん", value: .readIt)
                    row("Ask it", detail: "何人 for \"How many people?\"", value: .askIt)
                    row("Bigger numbers", detail: "三十分 is さんじゅっぷん", value: .biggerNumbers)
                    row("Mixed", detail: "All of them", value: .mixed)
                }
                .paperRow()
            }
            .paperBackground()
            .navigationTitle("Counter quiz")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") { onStart(choice) }
                        .disabled(!isAvailable(choice))
                }
            }
        }
        .presentationDetents([.medium, .large])
        .onAppear {
            if !isAvailable(choice) { choice = [.whichCounter, .readIt, .askIt, .biggerNumbers].first(where: isAvailable) ?? .mixed }
        }
    }

    /// The readings of the examples in the rows below.
    private static let exampleReadings = FuriganaDictionary(readings: [
        "本": "ほん", "傘": "かさ", "三本": "さんぼん", "何人": "なんにん", "三十分": "さんじゅっぷん",
    ])

    private var weakSpotsDetail: String {
        weakSpotCount > 0 ? "\(weakSpotCount) \(weakSpotCount == 1 ? "reading" : "readings")" : "Answer some questions first"
    }

    private func row(_ title: String, detail: String, value: CounterQuizSelection) -> some View {
        let enabled = isAvailable(value)
        return Button {
            choice = value
        } label: {
            HStack {
                // The detail sits under the title, so an example never has to wrap inside a reading.
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundStyle(enabled ? palette.ink : palette.muted)
                    JapaneseText(detail)
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                        .environment(\.furiganaDictionary, Self.exampleReadings)
                }
                Spacer()
                Image(systemName: choice == value ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(choice == value ? palette.button : palette.muted)
            }
            // On the label, so the gap between title and detail is tappable too.
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
