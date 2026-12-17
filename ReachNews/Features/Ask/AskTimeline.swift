import Foundation

/// Pure timeline model for the Ask page. The builder only reorders and groups
/// store state; it never changes what the store holds.
///
/// Anchoring follows the existing executionContent rules: a turn's attached
/// content (questions, artifacts, failed-activity notes) belongs to the turn
/// whose head is the last non-decision user message of that execution.
/// Approval-decision messages are plain user bubbles, never turn heads.
/// Within a turn the order is the spec's fallback (head, attached content,
/// assistant messages, status, reply actions): it is deterministic, while
/// createdAt ordering proved fragile against coarse fixture timestamps.
enum AskTimelineItem: Identifiable, Equatable {
    case user(AskMessage)
    case assistant(AskMessage)
    /// The copy/share row under the last assistant message of a turn.
    /// `messageID` is that last assistant message, so the action identifiers
    /// match the spec's `ask-action-copy-<messageId>` pattern; `text` is the
    /// turn's whole reply, so copy takes everything the user read.
    case replyActions(turnID: String, messageID: String, text: String)
    case question(AskQuestionModel)
    case artifact(AskArtifact)
    case note(id: String, key: String)
    case status(AskLiveStatus)
    case pending(AskPendingMessage)
    case loadEarlier

    var id: String {
        switch self {
        case .user(let message), .assistant(let message): return "message-\(message.id)"
        case .replyActions(let turnID, _, _): return "reply-actions-\(turnID)"
        case .question(let model): return "question-\(model.id)"
        case .artifact(let artifact): return "artifact-\(artifact.id)"
        case .note(let id, _): return "note-\(id)"
        case .status(let status): return "status-\(status.executionID)"
        case .pending(let item): return "pending-\(item.id)"
        case .loadEarlier: return "load-earlier"
        }
    }
}

struct AskTimelineInput {
    var messages: [AskMessage] = []
    var executions: [AskExecution] = []
    var activities: [AskActivity] = []
    var proposals: [AskProposal] = []
    var artifacts: [AskArtifact] = []
    var pending: [AskPendingMessage] = []
    var transientRunningProposals: Set<String> = []
    var decidingIDs: Set<String> = []
    var supportsApprovalV2 = false
    var briefChannelID: String? = nil
    var visibleMessageCount = 80
    var approveLabel = ""
    var rejectLabel = ""
}

enum AskTimelineBuilder {
    static func build(_ input: AskTimelineInput, canDecide: (AskProposal, Date) -> Bool) -> [AskTimelineItem] {
        var items: [AskTimelineItem] = []
        let window = Array(input.messages.sorted { $0.seq < $1.seq }.suffix(input.visibleMessageCount))
        if input.messages.count > input.visibleMessageCount {
            items.append(.loadEarlier)
        }
        for message in window {
            if message.role == "assistant" {
                if message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { continue }
                items.append(.assistant(message))
                if let executionID = message.executionId,
                   let execution = input.executions.first(where: { $0.id == executionID }),
                   window.last(where: { $0.role == "assistant" && $0.executionId == executionID })?.id == message.id {
                    appendTurnTail(for: execution, input: input, into: &items, window: window)
                }
                continue
            }
            items.append(.user(message))
            guard message.kind != "approval_decision",
                  let execution = input.executions.first(where: {
                      $0.messageId == message.id || $0.id == message.executionId
                  }) else { continue }
            let head = window.last {
                $0.role == "user" && $0.kind != "approval_decision" && $0.executionId == execution.id
            }
            guard head?.id == message.id else { continue }
            appendTurnAttachments(for: execution, input: input, canDecide: canDecide, into: &items)
            if !window.contains(where: { $0.role == "assistant" && $0.executionId == execution.id }) {
                appendTurnTail(for: execution, input: input, into: &items, window: window)
            }
        }
        for item in input.pending { items.append(.pending(item)) }
        return items
    }

    /// Questions, artifacts and failed-activity notes, right after the turn head.
    private static func appendTurnAttachments(
        for execution: AskExecution,
        input: AskTimelineInput,
        canDecide: (AskProposal, Date) -> Bool,
        into items: inout [AskTimelineItem]
    ) {
        struct Attached {
            let createdAt: Date
            let rank: Int
            let item: AskTimelineItem
        }
        var attached: [Attached] = []
        for proposal in input.proposals where proposal.executionId == execution.id {
            let model = AskQuestionModel.make(
                proposal: proposal,
                supportsApprovalV2: input.supportsApprovalV2,
                canDecide: canDecide(proposal, Date()),
                deciding: input.decidingIDs.contains(proposal.id),
                transientRunning: input.transientRunningProposals.contains(proposal.id),
                briefChannelID: input.briefChannelID,
                approveLabel: input.approveLabel,
                rejectLabel: input.rejectLabel)
            attached.append(Attached(
                createdAt: JSONDate.parse(proposal.createdAt) ?? .distantPast,
                rank: 0, item: .question(model)))
        }
        for artifact in input.artifacts where artifact.executionId == execution.id {
            attached.append(Attached(
                createdAt: JSONDate.parse(artifact.createdAt) ?? .distantPast,
                rank: 1, item: .artifact(artifact)))
        }
        for activity in input.activities where activity.executionId == execution.id && activity.status == "failed" {
            let key = activity.toolName == "web_search"
                ? "ask.private.searchUnavailable" : "ask.private.activityFailed"
            attached.append(Attached(
                createdAt: JSONDate.parse(activity.createdAt) ?? .distantPast,
                rank: 2, item: .note(id: activity.id, key: key)))
        }
        attached.sort {
            if $0.createdAt != $1.createdAt { return $0.createdAt < $1.createdAt }
            return $0.rank < $1.rank
        }
        items.append(contentsOf: attached.map(\.item))
    }

    /// Status line and reply actions, after the turn's last assistant message
    /// (or right after the attachments when the turn has no assistant message yet).
    private static func appendTurnTail(
        for execution: AskExecution,
        input: AskTimelineInput,
        into items: inout [AskTimelineItem],
        window: [AskMessage]
    ) {
        if let status = AskLiveStatus.resolve(execution: execution, activities: input.activities) {
            items.append(.status(status))
        }
        let assistantMessages = window
            .filter { $0.role == "assistant" && $0.executionId == execution.id }
            .filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        if let last = assistantMessages.last, !execution.working {
            let text = assistantMessages.map(\.text).joined(separator: "\n\n")
            items.append(.replyActions(turnID: execution.id, messageID: last.id, text: text))
        }
    }
}
