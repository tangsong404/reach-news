import Foundation

/// The live status of one execution turn, resolved from store state.
/// Pure: no SwiftUI, no clock beyond the dates passed in.
///
/// The status is shown as animated three dots while the execution is
/// active (queued/running) — no text, no stop affordance. Only a terminal
/// failed/cancelled execution shows a short error line. The `key` survives
/// as the dots' VoiceOver label, so what the agent is doing is still
/// announced without displaying status text.
struct AskLiveStatus: Equatable, Identifiable {
    let executionID: String
    let key: String
    let isTerminal: Bool

    var id: String { executionID }

    /// Approval waiting is busy but is represented only by its question card.
    static func active(agentState: AskAgentState) -> AskLiveStatus? {
        guard ["queued", "running", "tool_running", "cancelling"].contains(agentState.phase) else { return nil }
        return AskLiveStatus(executionID: agentState.activeExecutionId ?? "agent-status",
                             key: agentState.phase == "queued" ? "ask.private.queued" : "ask.chat.working",
                             isTerminal: false)
    }

    /// Priority order follows the spec table: stopping, queued, running (with a
    /// running activity, else the generic working copy), waiting_approval (the
    /// question card itself is the status, so no line), failed/cancelled,
    /// completed (nothing to show).
    static func resolve(
        execution: AskExecution,
        activities: [AskActivity],
        transientRunningProposals: Set<String> = []
    ) -> AskLiveStatus? {
        let runningActivity = activities.last { $0.executionId == execution.id && $0.status == "running" }
        if execution.cancelRequestedAt != nil && execution.active {
            return AskLiveStatus(executionID: execution.id, key: "ask.private.stopping",
                                 isTerminal: false)
        }
        switch execution.status {
        case "queued":
            return AskLiveStatus(executionID: execution.id, key: "ask.private.queued",
                                 isTerminal: false)
        case "running":
            if let activity = runningActivity {
                return AskLiveStatus(executionID: execution.id,
                                     key: AskActivityPresentation.key(for: activity.toolName),
                                     isTerminal: false)
            }
            return AskLiveStatus(executionID: execution.id, key: "ask.chat.working",
                                 isTerminal: false)
        case "waiting_approval":
            return nil
        case "failed", "cancelled":
            let key = execution.error == "interrupted"
                ? "ask.private.interrupted"
                : "ask.private.status.\(execution.status)"
            return AskLiveStatus(executionID: execution.id, key: key,
                                 isTerminal: true)
        default:
            return nil
        }
    }
}
