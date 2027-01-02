import SwiftUI
import VerbKit

/// The practice page: the reviews ready now, favourites to learn next and how far every kanji is.
struct KanjiPracticeHome: View {
    /// Opens the kanji list, to pick kanji.
    let onChoose: () -> Void

    @Environment(KanjiStore.self) private var store: KanjiStore?
    @Environment(ReviewStore.self) private var reviews
    @Environment(\.palette) private var palette
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(FavouriteKanji.defaultsKey, store: .appGroup) private var favouritesRaw = ""
    @State private var round: KanjiPracticeRound?
    @State private var now = Date()

    var body: some View {
        ScrollView {
            if let entries = store?.searchIndex?.entries {
                let summary = KanjiPracticeSummary(
                    cards: reviews.cards(in: .kanji), entries: entries,
                    favourites: FavouriteKanji(rawValue: favouritesRaw), now: now
                )
                VStack(alignment: .leading, spacing: 20) {
                    if summary.practised.isEmpty { intro } else { dueCard(summary) }
                    newSection(summary)
                    if !summary.practised.isEmpty { stages(summary) }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            } else {
                ProgressView().frame(maxWidth: .infinity).padding(.top, 40)
            }
        }
        .paperBackground()
        .navigationTitle("Practice")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.large)
        #endif
        .kanjiPracticeCover($round)
        // Reviews become due at midnight, and a round changes what is due.
        .onAppear { now = Date() }
        .onChange(of: scenePhase) { now = Date() }
        .onChange(of: round == nil) { now = Date() }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Learn a few, keep them")
                .font(.headword(.title2))
                .foregroundStyle(palette.ink)
            Text("Type each kanji’s meaning and a reading. The ones you know come back less and less often, the ones you miss come back tomorrow.")
                .foregroundStyle(palette.muted)
        }
        .paperCard(cornerRadius: 16, ruled: true)
    }

    // MARK: Reviews

    @ViewBuilder
    private func dueCard(_ summary: KanjiPracticeSummary) -> some View {
        let count = summary.dueQuestionCount
        VStack(alignment: .leading, spacing: 14) {
            if count > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text("\(count)")
                            .font(.headword(.largeTitle, scale: 1.5))
                        Text(count == 1 ? "review ready" : "reviews ready")
                            .font(.title3.weight(.semibold))
                    }
                    .foregroundStyle(palette.ink)
                    .accessibilityElement(children: .combine)
                    Text("\(KanjiDisplay.count(summary.due.count)), a meaning and a reading each")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                }
                Button("Start reviews") { round = KanjiPracticeRound(kind: .review, entries: summary.due) }
                    .buttonStyle(.paper)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("No reviews now")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(palette.ink)
                    if let next = summary.nextDue {
                        Text("\(KanjiDisplay.count(summary.nextCount)) \(summary.nextCount == 1 ? "comes" : "come") back \(KanjiDisplay.when(next, now: now)).")
                            .font(.subheadline)
                            .foregroundStyle(palette.muted)
                    }
                }
            }
        }
        .paperCard(cornerRadius: 16, ruled: true)
    }

    // MARK: New

    private func newSection(_ summary: KanjiPracticeSummary) -> some View {
        let next = Array(summary.new.prefix(KanjiPracticeSummary.newPerRound))
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("New from your favourites") {
                Button("Choose", action: onChoose)
                    .font(.subheadline)
                    .foregroundStyle(palette.muted)
                    .accessibilityHint("Opens the kanji list")
            }
            if next.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Text(summary.practised.isEmpty
                         ? "Star the kanji you want to learn, and they wait here."
                         : "You practise all your favourites. Star more kanji to learn new ones.")
                        .foregroundStyle(palette.muted)
                    Text("To star one, open it and tap the star, or press and hold it in the list.")
                        .font(.subheadline)
                        .foregroundStyle(palette.muted)
                    Button("Pick kanji", action: onChoose).buttonStyle(.paperSecondaryInline)
                }
                .paperCard(cornerRadius: 14)
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        glyphs(next)
                        Spacer(minLength: 8)
                        learnButton(next)
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) { glyphs(next) }
                        learnButton(next)
                    }
                }
                .paperCard(cornerRadius: 14)
            }
        }
    }

    private func glyphs(_ entries: [KanjiEntry]) -> some View {
        ForEach(entries, id: \.character) { entry in
            Text(String(entry.character))
                .font(.headword(.title2))
                .foregroundStyle(palette.ink)
                .fixedSize()
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(palette.rule, lineWidth: 1))
        }
    }

    private func learnButton(_ entries: [KanjiEntry]) -> some View {
        Button("Learn \(entries.count)") { round = KanjiPracticeRound(kind: .learn, entries: entries) }
            .buttonStyle(.paperSecondaryInline)
            .fixedSize()
            .accessibilityLabel("Learn \(entries.count) new kanji")
    }

    // MARK: Stages

    private func stages(_ summary: KanjiPracticeSummary) -> some View {
        let most = max(summary.stages.values.max() ?? 1, 1)
        return VStack(alignment: .leading, spacing: 8) {
            SectionHeader("Your \(KanjiDisplay.count(summary.practised.count))")
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 14) {
                ForEach(ReviewStage.allCases, id: \.self) { stage in
                    let count = summary.stages[stage] ?? 0
                    GridRow {
                        Text(KanjiDisplay.stage(stage)).foregroundStyle(palette.ink)
                        Capsule()
                            .fill(palette.rule)
                            .overlay(alignment: .leading) {
                                GeometryReader { bar in
                                    Capsule()
                                        .fill(palette.accent)
                                        .frame(width: bar.size.width * CGFloat(count) / CGFloat(most))
                                }
                            }
                            .frame(height: 8)
                            .accessibilityHidden(true)
                        Text("\(count)")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(palette.ink)
                            .gridColumnAlignment(.trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 4)
            .paperCard(cornerRadius: 14)
        }
    }
}
