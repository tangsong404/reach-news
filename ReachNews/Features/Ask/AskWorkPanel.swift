import SwiftUI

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
