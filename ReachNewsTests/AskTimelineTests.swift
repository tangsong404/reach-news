import XCTest
@testable import ReachNews

/// The timeline builder only reorders and groups store state. Each case
/// asserts the emitted item id sequence, so an anchor or ordering regression
/// shows up here before it reaches the UI.
final class AskTimelineTests: XCTestCase {

    private func message(id: String, execution: String?, seq: Int, role: String, text: String, kind: String? = nil) -> AskMessage {
        AskMessage(id: id, conversationId: "c1", executionId: execution, seq: seq, role: role,
                   text: text, status: "completed", createdAt: "2026-12-03T00:00:0\(seq)Z", kind: kind)
    }

    private func execution(id: String, messageID: String, status: String, cancelRequestedAt: String? = nil, error: String? = nil) -> AskExecution {
        AskExecution(id: id, conversationId: "c1", messageId: messageID, requestId: "r-\(id)",
                     status: status, cancelRequestedAt: cancelRequestedAt, error: error,
                     createdAt: "2026-12-03T00:00:00Z", updatedAt: "2026-12-03T00:00:00Z")
    }

    private func proposal(id: String, execution: String, status: String = "pending", actionStatus: String? = "not_started") -> AskProposal {
        AskProposal(id: id, conversationId: "c1", executionId: execution, operation: "channel.create",
                    payload: .object(["name": .string("测试频道")]), status: status, result: nil, preview: nil,
                    expiresAt: "2099-01-01T00:00:00Z", createdAt: "2026-12-03T00:00:00Z", decidedAt: nil,
                    toolCallId: "call-1", summary: "创建一个测试频道，可以吗？", effects: ["仅自己可见"],
                    version: 1, actionStatus: actionStatus)
    }

    private func artifact(id: String, execution: String) -> AskArtifact {
        AskArtifact(id: id, conversationId: "c1", executionId: execution, name: "分析.txt",
                    mime: "text/plain", bytes: 60, createdAt: "2026-12-03T00:00:02Z")
    }

    private func activity(id: String, execution: String, tool: String, status: String) -> AskActivity {
        AskActivity(id: id, conversationId: "c1", executionId: execution, toolName: tool, title: tool,
                    status: status, createdAt: "2026-12-03T00:00:01Z", finishedAt: nil, result: nil)
    }

    private func build(_ input: AskTimelineInput) -> [String] {
        AskTimelineBuilder.build(input, canDecide: { _, _ in true }).map(\.id)
    }

    func testEmptyTimelineHasNoItems() {
        XCTAssertEqual(build(AskTimelineInput()), [])
    }

    func testUserMessageAloneFormsOneTurn() {
        let input = AskTimelineInput(
            messages: [message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题")],
            executions: [execution(id: "e1", messageID: "u1", status: "running")])
        XCTAssertEqual(build(input), ["message-u1", "status-e1"])
    }

    func testAssistantMessagesFollowTheUserMessageWithReplyActions() {
        let input = AskTimelineInput(
            messages: [
                message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题"),
                message(id: "a1", execution: "e1", seq: 2, role: "assistant", text: "第一点。<message_break/>第二点。"),
            ],
            executions: [execution(id: "e1", messageID: "u1", status: "completed")])
        XCTAssertEqual(build(input), ["message-u1", "message-a1", "reply-actions-e1"])
    }

    func testRunningTurnEndsWithStatusAfterAssistantMessages() {
        let input = AskTimelineInput(
            messages: [
                message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题"),
                message(id: "a1", execution: "e1", seq: 2, role: "assistant", text: "部分回复"),
            ],
            executions: [execution(id: "e1", messageID: "u1", status: "running")],
            activities: [activity(id: "act1", execution: "e1", tool: "get_brief", status: "running")])
        XCTAssertEqual(build(input), ["message-u1", "message-a1", "status-e1"])
    }

    func testWaitingApprovalTurnShowsQuestionCardWithoutStatusLine() {
        let input = AskTimelineInput(
            messages: [message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题")],
            executions: [execution(id: "e1", messageID: "u1", status: "waiting_approval")],
            proposals: [proposal(id: "p1", execution: "e1")],
            artifacts: [artifact(id: "f1", execution: "e1")])
        XCTAssertEqual(build(input), ["message-u1", "question-p1", "artifact-f1"])
    }

    func testApprovalDecisionMessageIsAPlainBubbleNotATurnHead() {
        let input = AskTimelineInput(
            messages: [
                message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题"),
                message(id: "d1", execution: "e1", seq: 2, role: "user", text: "同意", kind: "approval_decision"),
                message(id: "a1", execution: "e1", seq: 3, role: "assistant", text: "已创建。"),
            ],
            executions: [execution(id: "e1", messageID: "u1", status: "completed")],
            proposals: [proposal(id: "p1", execution: "e1", status: "approved", actionStatus: "succeeded")])
        XCTAssertEqual(build(input), ["message-u1", "question-p1", "message-d1", "message-a1", "reply-actions-e1"])
    }

    func testFailedActivityBecomesANote() {
        let input = AskTimelineInput(
            messages: [message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题")],
            executions: [execution(id: "e1", messageID: "u1", status: "failed", error: "interrupted")],
            activities: [activity(id: "act1", execution: "e1", tool: "web_search", status: "failed")])
        XCTAssertEqual(build(input), ["message-u1", "note-act1", "status-e1"])
    }

    func testBlankAssistantMessageRendersNothing() {
        let input = AskTimelineInput(
            messages: [
                message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题"),
                message(id: "a1", execution: "e1", seq: 2, role: "assistant", text: "   \n "),
            ],
            executions: [execution(id: "e1", messageID: "u1", status: "completed")])
        XCTAssertEqual(build(input), ["message-u1"])
    }

    func testWindowBeyondEightyShowsLoadEarlierFirst() {
        var messages: [AskMessage] = []
        for seq in 1...85 {
            messages.append(message(id: "m\(seq)", execution: nil, seq: seq, role: seq.isMultiple(of: 2) ? "assistant" : "user", text: "第 \(seq) 条"))
        }
        let items = build(AskTimelineInput(messages: messages))
        XCTAssertEqual(items.first, "load-earlier")
        XCTAssertEqual(items.count, 81)
    }

    func testPendingItemsGoLast() {
        let input = AskTimelineInput(
            messages: [message(id: "u1", execution: "e1", seq: 1, role: "user", text: "问题")],
            executions: [execution(id: "e1", messageID: "u1", status: "completed")],
            pending: [AskPendingMessage(id: "pend-1", text: "刚发的")])
        XCTAssertEqual(build(input), ["message-u1", "pending-pend-1"])
    }

    func testTwoTurnsStaySeparate() {
        let input = AskTimelineInput(
            messages: [
                message(id: "u1", execution: "e1", seq: 1, role: "user", text: "第一个问题"),
                message(id: "a1", execution: "e1", seq: 2, role: "assistant", text: "第一个回答"),
                message(id: "u2", execution: "e2", seq: 3, role: "user", text: "第二个问题"),
            ],
            executions: [
                execution(id: "e1", messageID: "u1", status: "completed"),
                execution(id: "e2", messageID: "u2", status: "running"),
            ])
        XCTAssertEqual(build(input), ["message-u1", "message-a1", "reply-actions-e1", "message-u2", "status-e2"])
    }
}
