import XCTest
@testable import ReachNews

@MainActor
final class AskReconnectTests: XCTestCase {
    func testNormalSSEEndReconnectsFromAppliedEventWithoutSendingOrCancelling() async throws {
        let reconnected = expectation(description: "Normal EOF reconnects")
        let state = ReconnectState(signal: { reconnected.fulfill() })
        let transport = ReconnectSnapshotTransport()
        let api = AskAPIClient(baseURL: URL(string: "https://reconnect.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-reconnect-\(UUID().uuidString)"))
        let store = AskConversationStore(briefID: "b", api: api, stream: ReconnectStream(state: state), journal: journal)
        await store.activate()
        await fulfillment(of: [reconnected], timeout: 8)
        store.suspendObservation()
        let requests = state.recorded
        XCTAssertGreaterThanOrEqual(requests.count, 2)
        let first = URLComponents(url: requests[0].url!, resolvingAgainstBaseURL: false)!.queryItems!
        let second = URLComponents(url: requests[1].url!, resolvingAgainstBaseURL: false)!.queryItems!
        XCTAssertEqual(first.first { $0.name == "after" }?.value, "10")
        XCTAssertEqual(second.first { $0.name == "after" }?.value, "90")
        XCTAssertEqual(requests[1].value(forHTTPHeaderField: "Last-Event-ID"), "90")
        XCTAssertFalse(store.inaccessible)
        let methods = await transport.methods
        XCTAssertTrue(methods.allSatisfy { $0 == "GET" }, "Reconnect must never POST a message or cancel")
    }
}

private final class ReconnectState: @unchecked Sendable {
    private let lock = NSLock()
    private var requests: [URLRequest] = []
    let signal: @Sendable () -> Void
    init(signal: @escaping @Sendable () -> Void) { self.signal = signal }
    var recorded: [URLRequest] { lock.lock(); defer { lock.unlock() }; return requests }
    func append(_ request: URLRequest) -> Int {
        lock.lock(); defer { lock.unlock() }; requests.append(request); return requests.count
    }
}
private struct ReconnectStream: AskEventStreaming {
    let state: ReconnectState
    func frames(for request: URLRequest) -> AsyncThrowingStream<AskStreamFrame, Error> {
        let count = state.append(request)
        return AsyncThrowingStream { continuation in
            if count == 1 {
                let event = """
                {"id":90,"conversationId":"c","executionId":"e","type":"execution.running", "payload":{"executionId":"e","status":"running"},"createdAt":"2026-12-03T00:00:01Z"}
                """
                continuation.yield(AskStreamFrame(id: "90", event: "execution.running", data: Data(event.utf8)))
                continuation.finish() // A normal backend EOF, not a stop or failure.
            } else {
                state.signal()
                // Held open until the observer explicitly cancels at the end of the test.
            }
        }
    }
}
private actor ReconnectSnapshotTransport: HTTPTransporting {
    private(set) var methods: [String] = []
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        methods.append(request.httpMethod ?? "GET")
        let snapshot = """
        {"conversation":{"id":"c","userId":"u","briefId":"b"},"messages":[],
         "executions":[{"id":"e","conversationId":"c","messageId":"m","requestId":"r","status":"running","createdAt":"2026-12-03T00:00:00Z","updatedAt":"2026-12-03T00:00:01Z"}],
         "activities":[],"proposals":[],"artifacts":[],
         "events":[{"id":10,"conversationId":"c","executionId":"e","type":"execution.queued","payload":{},"createdAt":"2026-12-03T00:00:00Z"}],
         "nextEventId":10,"nextMessageSeq":0,"nextExecutionCursor":1,"nextActivityCursor":0,"nextProposalCursor":0,"nextArtifactCursor":0,
         "hasMore":{"messages":false,"events":false,"executions":false,"activities":false,"proposals":false,"artifacts":false}}
        """
        return (Data(snapshot.utf8), HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: ["Content-Type": "application/json"])!)
    }
}
