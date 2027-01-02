import SwiftUI
import VerbKit

/// A kanji page's practice card: how far the kanji is and when it comes back, or a button to start.
struct KanjiPracticeCard: View {
    let entry: KanjiEntry
    @Environment(ReviewStore.self) private var reviews
    @Environment(\.palette) private var palette
    @State private var round: KanjiPracticeRound?
    @State private var confirmingStop = false

    var body: some View {
        // Not a `Group`: learning the kanji swaps the branch while the cover is up.
        VStack(spacing: 0) {
            if let card = reviews.card(.kanji(entry.character)) {
                let isDue = card.isDue(at: Date())
                VStack(spacing: 12) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Practising")
                                .font(.body.weight(.semibold))
                                .foregroundStyle(palette.ink)
                            Text("\(KanjiDisplay.stage(card.stage)) · " + (isDue ? "Ready to review" : "Next review \(KanjiDisplay.when(card.due))"))
                                .font(.subheadline)
                                .foregroundStyle(palette.muted)
                            KanjiStageBar(stage: card.stage)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityElement(children: .combine)
                        Button("Stop") { confirmingStop = true }
                            .buttonStyle(.paperSecondaryInline)
                            .accessibilityLabel("Stop practising")
                            .confirmationDialog(
                                "Stop practising \(String(entry.character))?", isPresented: $confirmingStop,
                                    titleVisibility: .visible
                            ) {
                                Button("Stop practising", role: .destructive) { reviews.remove(.kanji(entry.character)) }
                                Button("Cancel", role: .cancel) {}
                            } message: {
                                Text("Its progress is deleted. It stays in your favourites if it is one.")
                            }
                    }
                    if isDue {
                        Button("Review now") { round = KanjiPracticeRound(kind: .review, entries: [entry]) }
                            .buttonStyle(.paper)
                    }
                }
                .paperCard(cornerRadius: 14)
            } else {
                Button("Practise this kanji", systemImage: "pencil") {
                    round = KanjiPracticeRound(kind: .learn, entries: [entry])
                }
                .buttonStyle(.paperSecondary)
            }
        }
        .kanjiPracticeCover($round)
    }
}

/// Four segments, filled up to `stage`.
struct KanjiStageBar: View {
    let stage: ReviewStage
    @Environment(\.palette) private var palette

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ReviewStage.allCases, id: \.self) { step in
                Capsule()
                    .fill(step.rawValue <= stage.rawValue ? palette.good : palette.rule)
                    .frame(width: 22, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}
