import Foundation

/// The live status of one execution turn, resolved from store state.
/// Pure: no SwiftUI, no clock beyond the dates passed in.
struct AskLiveStatus: Equatable, Identifiable {
    let executionID: String
    let key: String
    let symbol: String
    let isTerminal: Bool
    let showsStop: Bool

    var id: String { executionID }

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
                                 symbol: "stop.circle", isTerminal: false, showsStop: false)
        }
        switch execution.status {
        case "queued":
            return AskLiveStatus(executionID: execution.id, key: "ask.private.queued",
                                 symbol: "clock", isTerminal: false, showsStop: true)
        case "running":
            if let activity = runningActivity {
                return AskLiveStatus(executionID: execution.id,
                                     key: AskActivityPresentation.key(for: activity.toolName),
                                     symbol: symbol(for: activity.toolName),
                                     isTerminal: false, showsStop: true)
            }
            return AskLiveStatus(executionID: execution.id, key: "ask.chat.working",
                                 symbol: "sparkles", isTerminal: false, showsStop: true)
        case "waiting_approval":
            return nil
        case "failed", "cancelled":
            let key = execution.error == "interrupted"
                ? "ask.private.interrupted"
                : "ask.private.status.\(execution.status)"
            return AskLiveStatus(executionID: execution.id, key: key,
                                 symbol: "exclamationmark.circle", isTerminal: true, showsStop: false)
        default:
            return nil
        }
    }

    static func symbol(for toolName: String?) -> String {
        switch toolName {
        case "get_brief", "read_item", "read_file", "list_files":
            return "doc.text.magnifyingglass"
        case "web_search":
            return "magnifyingglass"
        default:
            return "sparkles"
        }
    }
}

/// Minimum dwell for status text: a new key is shown only after the previous
/// key has been visible for at least 700ms, so fast tool switches do not
/// flicker. Pure and clock-injectable for tests; the view re-checks after the
/// remaining dwell when a key is held back.
struct AskStatusDwell {
    static let minimumInterval: TimeInterval = 0.7

    private(set) var displayedKey: String?
    private(set) var lastChangeAt: Date?

    mutating func display(for key: String, now: Date) -> String {
        if displayedKey == nil {
            displayedKey = key
            lastChangeAt = now
            return key
        }
        if displayedKey == key { return key }
        if let lastChangeAt, now.timeIntervalSince(lastChangeAt) < Self.minimumInterval {
            return displayedKey!
        }
        displayedKey = key
        lastChangeAt = now
        return key
    }

    /// Seconds until a new key may be shown (0 once the dwell has expired).
    func remainingDelay(at now: Date) -> TimeInterval {
        guard let lastChangeAt else { return 0 }
        return max(0, Self.minimumInterval - now.timeIntervalSince(lastChangeAt))
    }
}
