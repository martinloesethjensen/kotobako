import SwiftUI
import VerbKit

/// The context sent with a report: the app build and the data version each file last
/// synced, and the OS and device model, so a maintainer knows what the reporter was looking at.
enum ReportContext {
    static func versions() -> String {
        let state = UserDefaultsSyncStateStore()
        return IssueReportURL.versions(
            app: UserDefaultsSyncStateStore.currentBuild,
            verbs: state.lastSyncedManifest()?.version,
            grammar: state.lastSyncedGrammarManifest()?.version,
            furigana: state.lastSyncedFuriganaManifest()?.version
        )
    }

    /// "iOS 26.1 · iPhone17,1" or "macOS 26.0 · Mac15,3".
    static func device() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        #if os(iOS)
        let system = "iOS", modelKey = "hw.machine"
        #else
        let system = "macOS", modelKey = "hw.model"
        #endif
        let osVersion = version.patchVersion == 0
            ? "\(version.majorVersion).\(version.minorVersion)"
            : "\(version.majorVersion).\(version.minorVersion).\(version.patchVersion)"
        var size = 0
        sysctlbyname(modelKey, nil, &size, nil, 0)
        var buffer = [UInt8](repeating: 0, count: max(size, 1))
        sysctlbyname(modelKey, &buffer, &size, nil, 0)
        let model = String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        return model.isEmpty ? "\(system) \(osVersion)" : "\(system) \(osVersion) · \(model)"
    }
}

/// What the feedback sheet is opened for: `item` names what is being reported
/// ("Verb: たべる (食べる)"), empty for general feedback.
struct FeedbackRequest: Identifiable, Equatable {
    let id = UUID()
    var item: String
    var kind: FeedbackKind
}

/// Opens the feedback sheet from any view, including a menu or toolbar item that is gone
/// once tapped. `feedbackHost()` provides the real handler; the default does nothing.
struct ReportProblemAction {
    var handler: (FeedbackRequest) -> Void = { _ in }

    func callAsFunction(item: String, kind: FeedbackKind = .wrongData) {
        handler(FeedbackRequest(item: item, kind: kind))
    }
}

private struct ReportProblemKey: EnvironmentKey {
    static let defaultValue = ReportProblemAction()
}

extension EnvironmentValues {
    var reportProblem: ReportProblemAction {
        get { self[ReportProblemKey.self] }
        set { self[ReportProblemKey.self] = newValue }
    }
}

extension View {
    /// Presents the feedback sheet for `reportProblem` calls made below this view. Put it on the
    /// root and on the content of any sheet that shows a report button, because a sheet can't
    /// present over another sheet from the root.
    func feedbackHost() -> some View {
        modifier(FeedbackHost())
    }
}

private struct FeedbackHost: ViewModifier {
    @State private var request: FeedbackRequest?

    func body(content: Content) -> some View {
        content
            .environment(\.reportProblem, ReportProblemAction { request = $0 })
            .sheet(item: $request) { FeedbackSheet(request: $0) }
    }
}

/// "Report a problem" in a page's menu: opens the feedback sheet about `item`.
/// Leave `item` empty for a general report. The sheet opens on `kind`; without one that is
/// wrong content for an item and a bug otherwise.
struct ReportProblemButton: View {
    let item: String
    var kind: FeedbackKind?
    @Environment(\.reportProblem) private var reportProblem

    var body: some View {
        Button("Report a problem", systemImage: "exclamationmark.bubble") {
            reportProblem(item: item, kind: kind ?? (item.isEmpty ? .bug : .wrongData))
        }
    }
}

/// The in-app feedback form: what kind of feedback, what happened, and the context the app
/// fills in. Sends to the feedback endpoint; if that fails, the text stays and the prefilled
/// GitHub form is offered instead.
struct FeedbackSheet: View {
    let request: FeedbackRequest

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.palette) private var palette
    @State private var kind: FeedbackKind
    @State private var message = ""
    @State private var email = ""
    @State private var phase = Phase.writing
    /// The last try and its id: trying the same report again reuses the id, so it is filed once.
    @State private var attempt: (report: FeedbackReport, id: UUID)?
    /// The GitHub form has been opened, so closing the sheet no longer loses anything unsent.
    @State private var opened = false
    @State private var openFailed = false
    @State private var confirmingDiscard = false

    private let versions = ReportContext.versions()
    private let device = ReportContext.device()

    private enum Phase: Equatable {
        case writing, sending, sent
        case failed(FeedbackSendError)
    }

    init(request: FeedbackRequest) {
        self.request = request
        _kind = State(initialValue: request.kind)
    }

    private var report: FeedbackReport {
        FeedbackReport(kind: kind, message: message, email: email, item: request.item, versions: versions, device: device)
    }

    private var hasDraft: Bool {
        !opened && phase != .sent && !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if phase == .sent { thanks } else { form }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .paperBackground()
            .navigationTitle("Send feedback")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(opened || phase == .sent ? "Done" : "Cancel") {
                        if hasDraft { confirmingDiscard = true } else { dismiss() }
                    }
                    .confirmationDialog("Discard your feedback?", isPresented: $confirmingDiscard, titleVisibility: .visible) {
                        Button("Discard", role: .destructive) { dismiss() }
                        Button("Keep writing", role: .cancel) {}
                    }
                }
                if phase != .sent {
                    ToolbarItem(placement: .confirmationAction) {
                        if phase == .sending {
                            ProgressView().controlSize(.small).accessibilityLabel("Sending")
                        } else {
                            Button("Send", action: send).disabled(!report.isSendable)
                        }
                    }
                }
            }
        }
        .interactiveDismissDisabled(hasDraft)
    }

    private var form: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                if case .failed(let error) = phase { failure(error) }
                kindChips
                PaperFieldSection(request.item.isEmpty ? nil : "You're reporting") {
                    if !request.item.isEmpty {
                        Text(request.item)
                            .foregroundStyle(palette.ink)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                        PaperDivider()
                    }
                    PaperField(FeedbackWording.messageLabel(kind),
                               placeholder: FeedbackWording.placeholder(kind, item: request.item),
                               text: $message, axis: .vertical)
                        .lineLimit(5...12)
                    PaperDivider()
                    PaperField("Email, if you'd like a reply (optional)", placeholder: "you@example.com", text: $email)
                        .autocorrectionDisabled()
                        #if os(iOS)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        #endif
                }
                contextNote
            }
            .padding(16)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .disabled(phase == .sending)
    }

    private var thanks: some View {
        PaperEmptyState(
            "Thank you!",
            message: report.normalized().email == nil
                ? "Your feedback was sent."
                : "Your feedback was sent. If there's something to ask or tell you, you'll get an email.",
            glyph: "礼"
        )
    }

    private func failure(_ error: FeedbackSendError) -> some View {
        PaperFieldSection {
            VStack(alignment: .leading, spacing: 10) {
                Text(FeedbackWording.failure(error))
                    .foregroundStyle(palette.ink)
                Button("Use a GitHub form instead", action: openGitHub)
                    .buttonStyle(.paperSecondaryInline)
                Text("That needs a GitHub account, and leaves your email out.")
                    .font(.footnote)
                    .foregroundStyle(palette.muted)
                if openFailed {
                    Text("GitHub didn't open. Your text is still here.").foregroundStyle(palette.ink)
                }
            }
            .padding(14)
        }
    }

    private var kindChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("WHAT IS IT ABOUT?")
                .font(.caption.weight(.semibold))
                .foregroundStyle(palette.muted)
                .padding(.horizontal, 4)
                .accessibilityAddTraits(.isHeader)
            WrappingFlowLayout(spacing: 8) {
                ForEach(FeedbackKind.allCases) { option in
                    Button { kind = option } label: {
                        FilterChip(FeedbackWording.title(option), isOn: kind == option)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var contextNote: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !report.hasUsableEmail {
                Text("That email address doesn't look complete. Fix it or clear it to send.").foregroundStyle(palette.ink)
            }
            Text("Sent with: \(versions) · \(device)")
            if FeedbackWording.isWordBank(request.item) {
                Text("Your entry's text isn't included. Add it above if it matters.")
            }
            Text("Your message and these details go on the app's public list of reports, so leave out anything private. Your email isn't shown there, and is deleted after 180 days.")
        }
        .font(.footnote)
        .foregroundStyle(palette.muted)
        .padding(.horizontal, 4)
    }

    private func send() {
        let report = report.normalized()
        let id = attempt.flatMap { $0.report == report ? $0.id : nil } ?? UUID()
        attempt = (report, id)
        phase = .sending
        openFailed = false
        Task {
            do {
                try await FeedbackSender().send(report, id: id)
                phase = .sent
                AccessibilityNotification.Announcement("Your feedback was sent. Thank you!").post()
            } catch {
                let error = error as? FeedbackSendError ?? .failed
                phase = .failed(error)
                AccessibilityNotification.Announcement(FeedbackWording.failure(error)).post()
            }
        }
    }

    private func openGitHub() {
        // The sheet stays up with the text, in case the form needs filling in again.
        openURL(IssueReportURL.report(report)) { accepted in
            opened = accepted
            openFailed = !accepted
        }
    }
}

/// The feedback sheet's words for each kind.
enum FeedbackWording {
    static func title(_ kind: FeedbackKind) -> String {
        switch kind {
        case .wrongData: "Wrong content"
        case .bug: "Something broke"
        case .idea: "An idea"
        case .other: "Something else"
        }
    }

    static func messageLabel(_ kind: FeedbackKind) -> String {
        switch kind {
        case .wrongData: "What is wrong, and what should it be?"
        case .bug: "What happened, and what did you expect?"
        case .idea: "What would you like the app to do?"
        case .other: "Your feedback"
        }
    }

    static func failure(_ error: FeedbackSendError) -> String {
        switch error {
        case .tooMany: "Too many reports are coming in right now. Your text is still here, so try again later."
        case .failed: "Your feedback wasn't sent. Your text is still here, so check your connection and try again."
        }
    }

    static func isWordBank(_ item: String) -> Bool {
        item.hasPrefix("Word Bank")
    }

    /// `item` is what the page passed to `ReportProblemButton`, so the example matches it.
    static func placeholder(_ kind: FeedbackKind, item: String) -> String {
        switch kind {
        case .wrongData: wrongDataPlaceholder(item)
        case .bug: "e.g. The quiz closed when I turned my phone."
        case .idea: "e.g. A quiz on just the te-form."
        case .other: "Anything you'd like to tell us"
        }
    }

    private static func wrongDataPlaceholder(_ item: String) -> String {
        if item.hasPrefix("Verb:") {
            "e.g. The polite past of 行く shows いきした. It should be いきました."
        } else if item.hasPrefix("Lesson:") {
            "e.g. The second example's translation says “was”, but it should be “will be”."
        } else if item.hasPrefix("Counter:") {
            "e.g. 三本 shows さんほん. It should be さんぼん."
        } else {
            "e.g. What you see, where you saw it, and what it should say."
        }
    }
}

/// Settings' Feedback section: a general report or idea, not tied to one page.
struct FeedbackSection: View {
    @Environment(\.reportProblem) private var reportProblem

    var body: some View {
        Section {
            Button("Send feedback", systemImage: "envelope") {
                reportProblem(item: "", kind: .idea)
            }
        } header: {
            Text("Feedback")
        } footer: {
            Text("Spotted a wrong conjugation, a bug or have an idea? Tell us. Each page's menu also has Report a problem, which says which verb or lesson you were on.")
        }
        .paperRow()
    }
}
