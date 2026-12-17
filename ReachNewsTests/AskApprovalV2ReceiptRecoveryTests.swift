import XCTest
@testable import ReachNews

@MainActor
final class AskApprovalV2ReceiptRecoveryTests: XCTestCase {
    private let item = AskPendingDecision(conversationId: "c", proposalId: "p", executionId: "e", decision: "approve", requestId: "fixed-key", expectedVersion: 1)

    func testReceiptLocatorSurvivesReconstructionAndOldOrFailedReadDoesNotDowngradeSuccess() async throws {
        let transport = SafeReceiptTransport()
        let api = AskAPIClient(baseURL: URL(string: "https://receipt.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("receipt-test-\(UUID().uuidString)"))
        try journal.save(AskPendingJournal.Entry(receiptHandles: [item]), identity: XCTUnwrap(api.identity), briefID: "b")
        let restored = AskConversationStore(briefID: "b", api: api, stream: nil, journal: journal)
        await restored.refreshSafeReceipts()
        XCTAssertEqual(restored.safeReceipts.first?.version, 3)
        XCTAssertEqual(restored.noticeKey, "ask.private.approvedAccessEnded")
        await transport.setMode("old")
        await restored.refreshSafeReceipts()
        XCTAssertEqual(restored.safeReceipts.first?.version, 3)
        XCTAssertEqual(restored.noticeKey, "ask.private.approvedAccessEnded")
        await transport.setMode("offline")
        await restored.refreshSafeReceipts()
        XCTAssertEqual(restored.noticeKey, "ask.private.approvedAccessEnded")
        XCTAssertTrue(restored.messages.isEmpty)
        XCTAssertNil(restored.conversation)
        let requests = await transport.paths
        XCTAssertTrue(requests.allSatisfy { $0 == "GET /api/v1/ask/conversations/c/proposals/p/receipt" })
    }

    func testSkippedAndFailedSafeResultsAreVisibleWithoutPrivateConversation() async throws {
        for mode in ["skipped", "failed"] {
            let transport = SafeReceiptTransport()
            await transport.setMode(mode)
            let api = AskAPIClient(baseURL: URL(string: "https://receipt.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
            let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("receipt-test-\(UUID().uuidString)"))
            try journal.save(AskPendingJournal.Entry(receiptHandles: [item]), identity: XCTUnwrap(api.identity), briefID: "b")
            let restored = AskConversationStore(briefID: "b", api: api, stream: nil, journal: journal)
            await restored.refreshSafeReceipts()
            XCTAssertEqual(restored.noticeKey, mode == "skipped" ? "ask.v2.skipped" : "ask.private.status.failed")
            XCTAssertTrue(restored.messages.isEmpty)
            XCTAssertTrue(restored.proposals.isEmpty)
        }
    }

    func testRevocationErasesInitialPrivateQuestionButRetainsOnlySafeDecisionLocator() async throws {
        let transport = SafeReceiptTransport()
        let api = AskAPIClient(baseURL: URL(string: "https://receipt.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("receipt-test-\(UUID().uuidString)"))
        let identity = try XCTUnwrap(api.identity)
        try journal.save(AskPendingJournal.Entry(initialText: "private original question", initialID: "question-key", receiptHandles: [item]), identity: identity, briefID: "b")
        let restored = AskConversationStore(briefID: "b", api: api, stream: nil, journal: journal)
        await restored.refresh() // Non-receipt reads are denied, revoking the private scope.
        await restored.refreshSafeReceipts()
        XCTAssertTrue(restored.inaccessible)
        let entry = journal.load(identity: identity, briefID: "b")
        XCTAssertNil(entry.initialText)
        XCTAssertNil(entry.initialID)
        XCTAssertTrue(entry.pending.isEmpty)
        XCTAssertEqual(entry.receiptHandles?.first?.requestId, "fixed-key")
    }
}

private actor SafeReceiptTransport: HTTPTransporting {
    private var mode = "success"
    private(set) var paths: [String] = []
    func setMode(_ value: String) { mode = value }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        paths.append("\(request.httpMethod ?? "GET") \(request.url!.path)")
        if mode == "offline" { throw URLError(.notConnectedToInternet) }
        if !request.url!.path.hasSuffix("/receipt") {
            return (Data("{\"error\":{\"code\":\"not_found\"}}".utf8), response(request, status: 404))
        }
        let action = mode == "old" ? "queued" : mode == "success" ? "succeeded" : mode
        let result: Any
        if mode == "old" { result = NSNull() }
        else {
            result = ["decision": "approve", "status": action, "reason": NSNull(), "result": mode == "success" ? ["channelId": "source", "subscribed": false] as Any : NSNull(), "accessLost": mode == "success"] as [String: Any]
        }
        let value: [String: Any] = ["id": "p", "conversationId": "c", "executionId": "e", "status": "approved", "decision": "approve", "actionStatus": action, "version": mode == "old" ? 2 : 3, "appliedAt": NSNull(), "result": result]
        return (try JSONSerialization.data(withJSONObject: value), response(request, status: 200))
    }
    private func response(_ request: URLRequest, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
    }
}
