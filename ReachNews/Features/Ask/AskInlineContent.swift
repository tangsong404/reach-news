import SwiftUI

struct AskInlineProposal: View {
    let brief: Brief
    let proposal: AskProposal
    @Bindable var store: AskConversationStore
    let showDetails: () -> Void
    @Environment(\.appLocale) private var locale
    @State private var decision: String?
    @AppTypography private var typography

    private var losesAccess: Bool {
        ["channel.unsubscribe", "channel.delete"].contains(proposal.operation)
            && proposal.payload["channelId"].string == brief.channelID
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(L10n.string("ask.operation.\(proposal.operation)", locale: locale)).font(typography.heading(15))
            if let name = proposal.preview?["target"]["name"].string { Text(name).font(typography.body(15)) }
            Button(L10n.string("ask.chat.viewChanges", locale: locale), action: showDetails)
                .accessibilityIdentifier("ask-proposal-details-\(proposal.id)")
            if losesAccess && proposal.status == "pending" {
                Text(L10n.string("ask.private.accessWarning", locale: locale)).font(typography.footnote)
            }
            TimelineView(.periodic(from: .now, by: 15)) { context in
                if proposal.status == "pending" && proposal.actionable(at: context.date) {
                    HStack(spacing: 18) {
                        Button(L10n.string("ask.private.approve", locale: locale)) { decision = "approve" }
                            .accessibilityIdentifier("ask-proposal-approve-\(proposal.id)")
                        Button(L10n.string("ask.private.reject", locale: locale), role: .destructive) { decision = "reject" }
                            .accessibilityIdentifier("ask-proposal-reject-\(proposal.id)")
                    }
                    .frame(minHeight: 44)
                    .disabled(!store.canDecide(proposal, at: context.date) || store.decidingIDs.contains(proposal.id))
                } else {
                    Text(L10n.string(proposal.businessSucceeded ? "ask.private.businessCompleted" : "ask.private.status.\(proposal.status == "pending" ? "expired" : proposal.status)", locale: locale))
                        .font(typography.label(12))
                }
            }
        }
        .padding(14).background(Palette.askBubble, in: RoundedRectangle(cornerRadius: 17))
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-inline-proposal-\(proposal.id)")
        .alert(L10n.string(decision == "approve" ? "ask.private.approveConfirm" : "ask.private.rejectConfirm", locale: locale),
               isPresented: Binding(get: { decision != nil }, set: { if !$0 { decision = nil } }), presenting: decision) { choice in
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { decision = nil }
            Button(L10n.string(choice == "approve" ? "ask.private.approve" : "ask.private.reject", locale: locale)) {
                Task { await store.decide(proposal, decision: choice, sourceChannelID: brief.channelID) }
            }
        } message: { _ in
            if losesAccess { Text(L10n.string("ask.private.accessWarning", locale: locale)) }
        }
    }
}

struct AskReplyProgress: View {
    let textKey: String?
    var waiting = false
    @Environment(\.appLocale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppTypography private var typography
    var body: some View {
        Group {
            if let textKey {
                Text(L10n.string(textKey, locale: locale)).font(typography.label(13))
                    .accessibilityIdentifier("ask-inline-tool-status")
            } else {
                TimelineView(.animation(minimumInterval: 0.3, paused: reduceMotion)) { context in
                    let phase = Int(context.date.timeIntervalSinceReferenceDate / 0.4) % 3
                    HStack(spacing: 5) {
                        ForEach(0..<3) { index in
                            Circle().frame(width: 6, height: 6)
                                .opacity(reduceMotion || index == phase ? 0.9 : 0.3)
                        }
                    }
                }
                .accessibilityLabel(L10n.string(waiting ? "ask.private.queued" : "ask.chat.replying", locale: locale))
                .accessibilityIdentifier("ask-reply-dots")
            }
        }
        .foregroundStyle(Palette.inkSecondary)
        .padding(12).frame(minHeight: 40)
        .background(Palette.askBubble, in: RoundedRectangle(cornerRadius: 16))
    }
}

struct AskFilePreview: View {
    @Bindable var store: AskConversationStore
    @Environment(\.appLocale) private var locale
    @State private var shareURL: URL?
    @AppTypography private var typography
    var body: some View {
        NavigationStack {
            ScrollView {
                Text(store.fileText ?? "").font(typography.body(15)).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(16)
            }
            .navigationTitle(store.fileArtifact?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.string("common.done", locale: locale)) { store.closeFile() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { shareURL = try? store.fileForExport() } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(L10n.string("ask.private.export", locale: locale))
                }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil && !store.inaccessible }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL { AskFileShare(url: shareURL) }
            }
            .onChange(of: store.inaccessible) { _, revoked in if revoked { shareURL = nil } }
            .accessibilityElement(children: .contain).accessibilityIdentifier("ask-file-preview")
        }
    }
}
private struct AskFileShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
