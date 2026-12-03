import Foundation

struct AskQuestionOption: Identifiable, Equatable {
    enum Role: Equatable { case primary, secondary, destructive }
    let id: String
    let label: String
    let role: Role
}

/// A future option question from the server. No production path constructs
/// one yet: the protocol is pending (see the backend todo file). Only the
/// DEBUG fixture and Previews use it.
struct AskChoicePrompt: Equatable, Identifiable {
    let id: String
    let executionId: String
    let title: String
    let body: String?
    let options: [AskQuestionOption]
    let allowsFreeText: Bool
    let expiresAt: Date?
}

/// View model for one question card. Today it carries approvals (real
/// AskProposal data); tomorrow it carries option questions / free text.
///
/// The mapping from AskProposal reproduces AskInlineProposal's decisions
/// exactly, including its status copy branches. No "can decide" condition
/// is relaxed: the store's canDecide is an input, never re-derived here.
/// The phase is computed at render time from a `now` the view supplies, so
/// expiry flips without rebuilding the timeline.
struct AskQuestionModel: Identifiable, Equatable {
    enum Source: Equatable {
        case approval(AskProposal)
        case choice(AskChoicePrompt)
    }
    enum Phase: Equatable {
        case pending
        case submitting
        case recorded
        case succeeded
        case failed
        case skipped
        case expired
        case invalidated
        case unsupported
    }

    let id: String
    let source: Source
    let title: String?
    let details: [String]
    let warnings: [AskApprovalWarning]
    let options: [AskQuestionOption]
    let allowsFreeText: Bool
    let expiresAt: Date?
    let losesAccess: Bool
    let targetName: String?
    let executionID: String
    /// Whether the decide buttons are enabled right now (store.canDecide).
    let canDecide: Bool
    /// Whether a decision for this card is currently being transmitted.
    let deciding: Bool
    let supportsApprovalV2: Bool
    let transientRunning: Bool

    static func make(
        proposal: AskProposal,
        supportsApprovalV2: Bool,
        canDecide: Bool,
        deciding: Bool,
        transientRunning: Bool,
        briefChannelID: String?,
        approveLabel: String,
        rejectLabel: String
    ) -> AskQuestionModel {
        let losesAccess = ["channel.unsubscribe", "channel.delete"].contains(proposal.operation)
            && proposal.payload["channelId"].string == briefChannelID
        let destructiveApprove = proposal.operation.hasSuffix(".delete")
            || proposal.operation.hasSuffix(".unsubscribe")
        return AskQuestionModel(
            id: proposal.id,
            source: .approval(proposal),
            title: proposal.summary,
            details: proposal.effects ?? [],
            warnings: proposal.warnings ?? [],
            options: [
                AskQuestionOption(id: "reject", label: rejectLabel, role: .secondary),
                AskQuestionOption(id: "approve", label: approveLabel, role: destructiveApprove ? .destructive : .primary),
            ],
            allowsFreeText: false,
            expiresAt: JSONDate.parse(proposal.expiresAt),
            losesAccess: losesAccess,
            targetName: proposal.target?.name,
            executionID: proposal.executionId,
            canDecide: canDecide,
            deciding: deciding,
            supportsApprovalV2: supportsApprovalV2,
            transientRunning: transientRunning
        )
    }

    func phase(at now: Date) -> Phase {
        guard case .approval(let proposal) = source else { return .pending }
        if transientRunning { return .recorded }
        if proposal.businessSucceeded { return .succeeded }
        if proposal.actionStatus == "failed" { return .failed }
        if proposal.status == "expired" { return .expired }
        if proposal.status == "invalidated" { return .invalidated }
        if proposal.actionStatus == "skipped" { return .skipped }
        if ["queued", "running"].contains(proposal.actionStatus ?? "") { return .recorded }
        if !supportsApprovalV2 || !proposal.isV2 { return .unsupported }
        if proposal.status == "pending" && proposal.actionable(at: now) {
            return deciding ? .submitting : .pending
        }
        if proposal.status == "pending" { return .expired }
        return .recorded
    }

    /// The status copy the card shows when it is not pending. Mirrors
    /// AskInlineProposal.statusKey branch for branch.
    func statusKey(at now: Date) -> String? {
        guard case .approval(let proposal) = source else { return nil }
        switch phase(at: now) {
        case .recorded:
            if transientRunning { return "ask.private.status.running" }
            if ["queued", "running"].contains(proposal.actionStatus ?? "") {
                return "ask.v2.decisionRecorded"
            }
            return "ask.private.status.\(proposal.status)"
        case .succeeded: return "ask.private.businessCompleted"
        case .failed: return "ask.private.status.failed"
        case .skipped: return "ask.v2.skipped"
        case .expired: return "ask.private.status.expired"
        case .invalidated: return "ask.private.status.invalidated"
        case .unsupported: return "ask.v2.unavailable"
        case .pending, .submitting: return nil
        }
    }
}

#if DEBUG
extension AskQuestionModel {
    /// Fixture for Previews and DEBUG-only question-card UI. Never used on the
    /// production path: the timeline builder only makes approval models.
    static func choiceFixture() -> AskQuestionModel {
        let prompt = AskChoicePrompt(
            id: "debug-choice-1",
            executionId: "debug-execution-1",
            title: "要把这个频道设为默认订阅吗？",
            body: "之后的新日报会优先用它。",
            options: [
                AskQuestionOption(id: "yes", label: "设为默认", role: .primary),
                AskQuestionOption(id: "no", label: "不用", role: .secondary),
            ],
            allowsFreeText: true,
            expiresAt: nil
        )
        return AskQuestionModel(
            id: prompt.id,
            source: .choice(prompt),
            title: prompt.title,
            details: prompt.body.map { [$0] } ?? [],
            warnings: [],
            options: prompt.options,
            allowsFreeText: true,
            expiresAt: nil,
            losesAccess: false,
            targetName: nil,
            executionID: prompt.executionId,
            canDecide: true,
            deciding: false,
            supportsApprovalV2: true,
            transientRunning: false
        )
    }
}
#endif
