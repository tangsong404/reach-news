import SwiftUI
import UniformTypeIdentifiers

struct AskWorkPanel: View {
    let brief: Brief
    @Bindable var store: AskConversationStore
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var tab = 0
    @State private var proposalPath: [String] = []
    @State private var shareURL: URL?
    @AppTypography private var typography

    var body: some View {
        NavigationStack(path: $proposalPath) {
            VStack(spacing: 0) {
                Picker(L10n.string("ask.private.work", locale: locale), selection: $tab) {
                    Text(L10n.string("ask.private.activities", locale: locale)).tag(0)
                    Text(L10n.string("ask.private.confirmations", locale: locale)).tag(1)
                    Text(L10n.string("ask.private.files", locale: locale)).tag(2)
                }
                .pickerStyle(.segmented).padding(12).accessibilityIdentifier("ask-work-tabs")
                if store.inaccessible {
                    Text(L10n.string(store.noticeKey ?? "ask.private.inaccessible", locale: locale)).padding()
                } else {
                    List {
                        if let error = store.errorKey {
                            Text(L10n.string(error, locale: locale)).foregroundStyle(Palette.failedForeground)
                        }
                        switch tab {
                        case 0: activityRows
                        case 1: proposalRows
                        default: fileRows
                        }
                    }
                    .listStyle(.plain).scrollContentBackground(.hidden)
                }
            }
            .background(Palette.askBackground)
            .navigationTitle(L10n.string("ask.private.work", locale: locale))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.string("common.done", locale: locale)) { dismiss() }
                }
            }
            .navigationDestination(for: String.self) { proposalID in
                AskProposalDetail(brief: brief, proposalID: proposalID, store: store)
            }
            .sheet(isPresented: Binding(get: { store.fileText != nil }, set: { if !$0 { store.closeFile() } })) {
                filePreview
            }
            .onChange(of: store.inaccessible) { _, revoked in if revoked { proposalPath = []; shareURL = nil } }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-work-panel")
        }
        .presentationDetents([.large])
    }

    @ViewBuilder private var activityRows: some View {
        ForEach(store.activeExecutions) { execution in
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    if let message = store.messages.first(where: { $0.id == execution.messageId }) {
                        Text(message.text).font(typography.body(15)).lineLimit(2)
                    }
                    Text(L10n.string("ask.private.status.\(execution.cancelRequestedAt == nil ? execution.status : "stopping")", locale: locale))
                        .font(typography.label(11)).foregroundStyle(Palette.inkSecondary)
                }
                Spacer()
                Button(L10n.string("ask.private.stop", locale: locale)) { Task { await store.cancel(execution) } }
                    .disabled(store.cancellingIDs.contains(execution.id) || execution.cancelRequestedAt != nil)
                    .accessibilityIdentifier("ask-execution-cancel-\(execution.id)")
            }
        }
        if store.activities.isEmpty { Text(L10n.string("ask.private.noActivities", locale: locale)) }
        ForEach(store.activities) { activity in
            DisclosureGroup {
                LabeledContent(L10n.string("ask.private.created", locale: locale), value: displayDate(activity.createdAt))
                if let end = activity.finishedAt {
                    LabeledContent(L10n.string("ask.private.finished", locale: locale), value: displayDate(end))
                }
                // Only a known safe error code, never raw args/result/tool logs.
                if let code = activity.result?["code"].string {
                    Text(L10n.string(code == "search_not_configured" ? "ask.private.searchUnavailable" : "ask.private.activityFailed", locale: locale))
                }
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(activity.title).font(typography.body(15))
                    Text(L10n.string("ask.private.status.\(activity.status)", locale: locale))
                        .font(typography.label(11)).foregroundStyle(Palette.inkSecondary)
                }
            }
        }
        ForEach(store.executions.filter { !$0.active }) { execution in
            if execution.status == "failed" || execution.status == "cancelled" {
                Text(L10n.string(execution.error == "interrupted" ? "ask.private.interrupted" : "ask.private.status.\(execution.status)", locale: locale))
                    .foregroundStyle(Palette.inkSecondary)
            }
        }
    }
    @ViewBuilder private var proposalRows: some View {
        if store.proposals.isEmpty { Text(L10n.string("ask.private.noProposals", locale: locale)) }
        ForEach(store.proposals) { proposal in
            NavigationLink(value: proposal.id) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(L10n.string("ask.operation.\(proposal.operation)", locale: locale)).font(typography.body(15))
                    Text(L10n.string("ask.private.status.\(proposal.status)", locale: locale))
                        .font(typography.label(11)).foregroundStyle(Palette.inkSecondary)
                }
            }
            .buttonStyle(.plain).accessibilityIdentifier("ask-proposal-\(proposal.id)")
        }
    }
    @ViewBuilder private var fileRows: some View {
        if store.artifacts.isEmpty { Text(L10n.string("ask.private.noFiles", locale: locale)) }
        ForEach(store.artifacts) { artifact in
            Button { Task { await store.preview(artifact) } } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(artifact.name).font(typography.body(15))
                    Text("\(artifact.mime) · \(ByteCountFormatter.string(fromByteCount: Int64(artifact.bytes), countStyle: .file))")
                        .font(typography.label(11)).foregroundStyle(Palette.inkSecondary)
                }
            }
            .disabled(store.isDownloading).accessibilityIdentifier("ask-file-\(artifact.id)")
        }
        if store.isDownloading { ProgressView() }
    }
    private var filePreview: some View {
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
                    Button {
                        do { shareURL = try store.fileForExport() } catch { shareURL = nil }
                    } label: { Image(systemName: "square.and.arrow.up") }
                    .accessibilityLabel(L10n.string("ask.private.export", locale: locale))
                }
            }
            .sheet(isPresented: Binding(get: { shareURL != nil && !store.inaccessible }, set: { if !$0 { shareURL = nil } })) {
                if let shareURL { AskFileShare(url: shareURL) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-file-preview")
        }
    }
    private func displayDate(_ value: String) -> String {
        JSONDate.parse(value).map { DisplayTime.monthDayTime($0, locale: locale) } ?? "—"
    }
}

private struct AskFileShare: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct AskProposalDetail: View {
    let brief: Brief
    let proposalID: String
    @Bindable var store: AskConversationStore
    @Environment(\.appLocale) private var locale
    @State private var decision: String?
    @AppTypography private var typography

    private var proposal: AskProposal? { store.proposals.first { $0.id == proposalID } }
    private var sourceAccessWarning: Bool {
        guard let proposal else { return false }
        return ["channel.unsubscribe", "channel.delete"].contains(proposal.operation)
            && proposal.payload["channelId"].string == brief.channelID
    }
    var body: some View {
        List {
            if store.inaccessible {
                Text(L10n.string(store.noticeKey ?? "ask.private.inaccessible", locale: locale))
            } else if let proposal {
                Section {
                    Text(L10n.string("ask.operation.\(proposal.operation)", locale: locale)).font(typography.heading(17))
                    Text(L10n.string("ask.private.status.\(proposal.status)", locale: locale))
                    if let target = proposal.preview?["target"]["name"].string {
                        Text(target).accessibilityIdentifier("ask-proposal-target-name")
                    }
                    if let targetID = proposal.preview?["target"]["id"].string { Text(targetID).font(typography.label(11)) }
                }
                if let preview = proposal.preview {
                    Section(L10n.string("ask.private.changes", locale: locale)) {
                        ForEach(Array(preview["changes"].array.enumerated()), id: \.offset) { _, change in
                            if let field = change["field"].string, publicFields.contains(field) {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(L10n.string("ask.field.\(field)", locale: locale)).font(typography.label(12))
                                    Text(displayValue(change["before"])).foregroundStyle(Palette.inkSecondary)
                                    Text(displayValue(change["after"])).foregroundStyle(Palette.ink)
                                }
                                .textSelection(.enabled)
                            }
                        }
                    }
                    if !preview["sources"].array.isEmpty {
                        Section(L10n.string("collector.sources", locale: locale)) {
                            ForEach(Array(preview["sources"].array.enumerated()), id: \.offset) { _, source in
                                Text(source["name"].string ?? source["id"].string ?? "—")
                            }
                        }
                    }
                    Section {
                        if let published = preview["after"]["published"].bool {
                            LabeledContent(L10n.string("ask.field.published", locale: locale),
                                           value: L10n.string(published ? "common.on" : "common.off", locale: locale))
                        }
                        if let enabled = preview["enabled"].bool {
                            LabeledContent(L10n.string("collector.enable", locale: locale), value: L10n.string(enabled ? "common.on" : "common.off", locale: locale))
                        }
                        if case .object = preview["schedule"] {
                            LabeledContent(L10n.string("channelEdit.schedule", locale: locale), value: displayValue(preview["schedule"]))
                        }
                        if let zone = preview["timeZone"].string { Text(zone) }
                        if case .object = preview["quota"] {
                            LabeledContent(L10n.string("ask.private.quota", locale: locale), value: "\(preview["quota"]["afterCount"].displayText) / \(preview["quota"]["limit"].displayText)")
                        }
                        ForEach(Array(preview["warnings"].array.enumerated()), id: \.offset) { _, warning in
                            if let warning = warning.string { Text(warning) }
                        }
                        if sourceAccessWarning { Text(L10n.string("ask.private.accessWarning", locale: locale)).foregroundStyle(Palette.failedForeground) }
                    }
                }
                if let result = proposal.result {
                    Section(L10n.string("ask.private.result", locale: locale)) {
                        Text(L10n.string(proposal.businessSucceeded ? "ask.private.businessCompleted" : "ask.private.status.\(proposal.status)", locale: locale))
                        if let id = result["channelId"].string { Text(id).font(typography.label(11)) }
                        if result["code"].string != nil { Text(L10n.string("ask.private.proposalInvalid", locale: locale)) }
                    }
                }
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    if !proposal.actionable(at: context.date) && proposal.status == "pending" {
                        Text(L10n.string("ask.private.status.expired", locale: locale))
                    }
                }
            }
        }
        .navigationTitle(L10n.string("ask.private.confirmations", locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let proposal {
                ToolbarItem(placement: .topBarTrailing) {
                    TimelineView(.periodic(from: .now, by: 15)) { context in
                        Menu {
                            Button(L10n.string("ask.private.approve", locale: locale)) { decision = "approve" }
                            Button(L10n.string("ask.private.reject", locale: locale), role: .destructive) { decision = "reject" }
                        } label: { Image(systemName: "ellipsis.circle") }
                        .accessibilityIdentifier("ask-proposal-menu")
                        .disabled(!store.canDecide(proposal, at: context.date) || store.decidingIDs.contains(proposal.id) || store.inaccessible)
                    }
                }
            }
        }
        .alert(L10n.string(decision == "approve" ? "ask.private.approveConfirm" : "ask.private.rejectConfirm", locale: locale), isPresented: Binding(
            get: { decision != nil }, set: { if !$0 { decision = nil } }
        ), presenting: decision) { capturedDecision in
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { decision = nil }
            Button(L10n.string(capturedDecision == "approve" ? "ask.private.approve" : "ask.private.reject", locale: locale)) {
                guard let proposal else { return }
                Task { await store.decide(proposal, decision: capturedDecision, sourceChannelID: brief.channelID) }
            }
        } message: { _ in
            if sourceAccessWarning { Text(L10n.string("ask.private.accessWarning", locale: locale)) }
        }
    }
    private func displayValue(_ value: AskValue) -> String {
        if let bool = value.bool { return L10n.string(bool ? "common.on" : "common.off", locale: locale) }
        if case .object(let dictionary) = value, dictionary.isEmpty { return L10n.string("schedule.notSet", locale: locale) }
        return value.displayText
    }
    private var publicFields: Set<String> {
        ["name", "prompt", "tone", "schedule", "collectorSkillIds", "enabled", "kind", "published", "deleted", "subscribed", "color"]
    }
}
