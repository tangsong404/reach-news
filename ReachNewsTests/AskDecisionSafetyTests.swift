import XCTest
@testable import ReachNews

@MainActor
final class AskDecisionSafetyTests: XCTestCase {
    private func journal() -> AskPendingJournal {
        AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-decision-\(UUID().uuidString)"))
    }

    func testApprovedSourceUnsubscribeIsRecordedBeforeAccessDisappears() async throws {
        let fixture = AskUITestFixture(phase: "chat")
        let transport = SourceDecisionTransport(fixture: fixture)
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        store.draft = "Unsubscribe"
        await store.send()
        await store.refresh()
        let proposal = try XCTUnwrap(store.proposals.first)
        XCTAssertTrue(store.canDecide(proposal))
        await store.decide(proposal, decision: "approve", sourceChannelID: "source-channel")
        for item in store.decisionOutbox { await store.reconcileReceipt(item) }
        XCTAssertTrue(store.inaccessible)
        XCTAssertEqual(store.noticeKey, "ask.private.approvedAccessEnded")
        XCTAssertTrue(store.messages.isEmpty)
        XCTAssertTrue(store.proposals.isEmpty)
        let decisions = await transport.decisions
        XCTAssertEqual(decisions, 1)
        await store.decide(proposal, decision: "approve", sourceChannelID: "source-channel")
        let after = await transport.decisions
        XCTAssertEqual(after, 1, "Loss of source access must not replay an already committed decision")
    }

    func testQueueFullKeepsDraftAndStablePendingRequestWithoutAssistantEcho() async throws {
        let fixture = AskUITestFixture()
        let transport = StubTransport { request in
            if request.httpMethod == "POST" {
                return (429, Data("{\"error\":{\"code\":\"queue_full\",\"message\":\"full\"}}".utf8))
            }
            let (data, response) = try fixture.response(request)
            return (response.statusCode, data)
        }
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal())
        await store.refresh()
        store.draft = "Keep this question"
        await store.send()
        XCTAssertEqual(store.draft, "Keep this question")
        XCTAssertEqual(store.pending.count, 1)
        XCTAssertEqual(store.errorKey, "ask.private.queueFull")
        XCTAssertTrue(store.messages.isEmpty)
        let pending = try XCTUnwrap(store.pending.first)
        await store.retry(pending)
        let posts = transport.recorded.filter { $0.method == "POST" }
        XCTAssertEqual(posts.count, 2)
        let ids = try posts.map { post -> String? in
            let body = try JSONSerialization.jsonObject(with: XCTUnwrap(post.body)) as? [String: String]
            return body?["requestId"]
        }
        XCTAssertEqual(ids[0], ids[1])
    }

    func testUTF16LengthLimitMatchesBackendAndRejectsBeforeSending() async throws {
        let transport = StubTransport(json: "{}")
        let api = AskAPIClient(baseURL: BaseURLDefaults.url, credentials: InMemoryCredentials(token: "test"), transport: transport)
        do {
            _ = try await api.enqueue(briefID: "b", text: String(repeating: "😀", count: 10_001), requestID: "stable")
            XCTFail("UTF16 input exceeds server's character limit")
        } catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        XCTAssertTrue(transport.recorded.isEmpty)
    }
}

private actor SourceDecisionTransport: HTTPTransporting {
    let fixture: AskUITestFixture
    private(set) var decisions = 0
    private var revoked = false
    init(fixture: AskUITestFixture) { self.fixture = fixture }
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if request.url!.path.hasSuffix("/receipt") {
            let minimal: [String: Any] = ["id": "ui-proposal", "conversationId": "ui-ask-conversation", "executionId": "ui-execution-1",
                                          "status": "approved", "decision": "approve", "actionStatus": "succeeded", "version": 3,
                                          "appliedAt": "2026-12-03T00:00:03Z",
                                          "result": ["decision": "approve", "status": "succeeded", "reason": NSNull(), "result": ["channelId": "source-channel", "subscribed": false], "accessLost": true]]
            return (try JSONSerialization.data(withJSONObject: minimal), response(request, status: 200))
        }
        if request.url!.path.hasSuffix("/decision") {
            decisions += 1
            let data = try fixture.response(request).0
            var receipt = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            var proposal = receipt["proposal"] as! [String: Any]
            proposal["operation"] = "channel.unsubscribe"
            proposal["payload"] = ["channelId": "source-channel"]
            receipt["proposal"] = proposal
            revoked = true
            return (try JSONSerialization.data(withJSONObject: receipt), response(request, status: 202))
        }
        if revoked { return (Data("{\"error\":{\"code\":\"not_found\"}}".utf8), response(request, status: 404)) }
        let (data, http) = try fixture.response(request)
        if request.httpMethod == "GET" {
            var snapshot = try JSONSerialization.jsonObject(with: data) as! [String: Any]
            if var proposals = snapshot["proposals"] as? [[String: Any]], !proposals.isEmpty {
                proposals[0]["operation"] = "channel.unsubscribe"
                proposals[0]["payload"] = ["channelId": "source-channel"]
                snapshot["proposals"] = proposals
            }
            return (try JSONSerialization.data(withJSONObject: snapshot), http)
        }
        return (data, http)
    }
    private func response(_ request: URLRequest, status: Int) -> HTTPURLResponse {
        HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!
    }
}
