import XCTest
@testable import ReachNews

final class AskLiveStatusTests: XCTestCase {

    private func execution(id: String = "e1", status: String, cancelRequestedAt: String? = nil, error: String? = nil) -> AskExecution {
        AskExecution(id: id, conversationId: "c1", messageId: "u1", requestId: "r1",
                     status: status, cancelRequestedAt: cancelRequestedAt, error: error,
                     createdAt: "2026-12-03T00:00:00Z", updatedAt: "2026-12-03T00:00:00Z")
    }

    private func activity(id: String = "a1", tool: String, status: String) -> AskActivity {
        AskActivity(id: id, conversationId: "c1", executionId: "e1", toolName: tool, title: tool,
                    status: status, createdAt: "2026-12-03T00:00:00Z", finishedAt: nil, result: nil)
    }

    func testStoppingWinsOverRunningActivity() {
        let status = AskLiveStatus.resolve(
            execution: execution(status: "running", cancelRequestedAt: "2026-12-03T00:00:01Z"),
            activities: [activity(tool: "get_brief", status: "running")])
        XCTAssertEqual(status?.key, "ask.private.stopping")
        XCTAssertFalse(status?.showsStop ?? true)
    }

    func testQueuedShowsStop() {
        let status = AskLiveStatus.resolve(execution: execution(status: "queued"), activities: [])
        XCTAssertEqual(status?.key, "ask.private.queued")
        XCTAssertEqual(status?.symbol, "clock")
        XCTAssertTrue(status?.showsStop ?? false)
    }

    func testRunningWithToolMapsToKnownCopy() {
        let status = AskLiveStatus.resolve(
            execution: execution(status: "running"),
            activities: [activity(tool: "get_brief", status: "running")])
        XCTAssertEqual(status?.key, "ask.chat.readingBrief")
        XCTAssertEqual(status?.symbol, "doc.text.magnifyingglass")
        XCTAssertTrue(status?.showsStop ?? false)
    }

    func testRunningWithUnknownToolFallsBackToWorking() {
        let status = AskLiveStatus.resolve(
            execution: execution(status: "running"),
            activities: [activity(tool: "secret_tool", status: "running")])
        XCTAssertEqual(status?.key, "ask.chat.working")
        XCTAssertEqual(status?.symbol, "sparkles")
    }

    func testRunningWithoutActivityUsesWorkingCopy() {
        let status = AskLiveStatus.resolve(execution: execution(status: "running"), activities: [])
        XCTAssertEqual(status?.key, "ask.chat.working")
    }

    func testLatestRunningActivityWins() {
        let status = AskLiveStatus.resolve(
            execution: execution(status: "running"),
            activities: [
                activity(id: "a1", tool: "get_brief", status: "running"),
                activity(id: "a2", tool: "web_search", status: "running"),
            ])
        XCTAssertEqual(status?.key, "ask.private.searchUnavailable")
    }

    func testWaitingApprovalShowsNoStatusLine() {
        XCTAssertNil(AskLiveStatus.resolve(execution: execution(status: "waiting_approval"), activities: []))
    }

    func testCompletedShowsNoStatusLine() {
        XCTAssertNil(AskLiveStatus.resolve(execution: execution(status: "completed"), activities: []))
    }

    func testFailedShowsTerminalStatus() {
        let status = AskLiveStatus.resolve(execution: execution(status: "failed"), activities: [])
        XCTAssertEqual(status?.key, "ask.private.status.failed")
        XCTAssertTrue(status?.isTerminal ?? false)
        XCTAssertFalse(status?.showsStop ?? true)
    }

    func testInterruptedUsesItsOwnCopy() {
        let status = AskLiveStatus.resolve(execution: execution(status: "failed", error: "interrupted"), activities: [])
        XCTAssertEqual(status?.key, "ask.private.interrupted")
    }

    func testDwellHoldsFastChangesFor700ms() {
        var dwell = AskStatusDwell()
        let start = Date()
        XCTAssertEqual(dwell.display(for: "ask.chat.working", now: start), "ask.chat.working")
        XCTAssertEqual(dwell.display(for: "ask.chat.readingBrief", now: start.addingTimeInterval(0.3)), "ask.chat.working")
        XCTAssertEqual(dwell.display(for: "ask.chat.readingBrief", now: start.addingTimeInterval(0.8)), "ask.chat.readingBrief")
    }

    func testDwellDoesNotResetOnRepeatedKey() {
        var dwell = AskStatusDwell()
        let start = Date()
        XCTAssertEqual(dwell.display(for: "ask.chat.working", now: start), "ask.chat.working")
        XCTAssertEqual(dwell.display(for: "ask.chat.working", now: start.addingTimeInterval(0.6)), "ask.chat.working")
        XCTAssertEqual(dwell.display(for: "ask.chat.readingBrief", now: start.addingTimeInterval(0.65)), "ask.chat.working")
        XCTAssertEqual(dwell.display(for: "ask.chat.readingBrief", now: start.addingTimeInterval(0.75)), "ask.chat.readingBrief")
    }

    func testRemainingDelayCountsDownFromLastChange() {
        var dwell = AskStatusDwell()
        let start = Date()
        XCTAssertEqual(dwell.display(for: "ask.chat.working", now: start), "ask.chat.working")
        XCTAssertEqual(dwell.remainingDelay(at: start.addingTimeInterval(0.3)), 0.4, accuracy: 0.001)
        XCTAssertEqual(dwell.remainingDelay(at: start.addingTimeInterval(0.8)), 0)
    }
}
