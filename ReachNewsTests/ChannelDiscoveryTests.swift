import XCTest
@testable import ReachNews

@MainActor
final class ChannelDiscoveryTests: XCTestCase {
    func testRelationStateSurvivesRefreshAndLateOldDiscoveryResponse() async throws {
        let transport = DiscoveryRelationTransport()
        let client = APIClient(baseURL: BaseURLDefaults.url, transport: transport,
                               credentials: InMemoryCredentials(token: "test-token"))
        let store = ChannelStore(client: client)
        await store.load()
        XCTAssertEqual(store.discoverableChannels.count, 1)

        let started = expectation(description: "Old discovery snapshot is held")
        await transport.holdNextDiscovery { started.fulfill() }
        let refresh = Task { await store.loadDiscoverable() }
        await fulfillment(of: [started], timeout: 5)
        let subscribed = await store.subscribe("public", colorIndex: 0)
        XCTAssertNotNil(subscribed)
        await transport.releaseDiscovery()
        await refresh.value
        XCTAssertEqual(store.discoverableChannels.first?.subscribed, true)
        XCTAssertEqual(store.subscribedChannels.first?.id, "public")

        await store.loadDiscoverable()
        XCTAssertEqual(store.discoverableChannels.first?.subscribed, true)

        let cancelStarted = expectation(description: "Subscribed discovery snapshot is held")
        await transport.holdNextDiscovery { cancelStarted.fulfill() }
        let cancelRefresh = Task { await store.loadDiscoverable() }
        await fulfillment(of: [cancelStarted], timeout: 5)
        let removed = await store.unsubscribe("public")
        XCTAssertTrue(removed)
        await transport.releaseDiscovery()
        await cancelRefresh.value
        XCTAssertEqual(store.discoverableChannels.first?.subscribed, false)
        XCTAssertTrue(store.subscribedChannels.isEmpty)
        await store.loadDiscoverable()
        XCTAssertEqual(store.discoverableChannels.first?.subscribed, false)
    }
}

private actor DiscoveryRelationTransport: HTTPTransporting {
    private var subscribed = false
    private var onHold: (@Sendable () -> Void)?
    private var held: CheckedContinuation<(Data, HTTPURLResponse), Never>?
    private var snapshot: (Data, HTTPURLResponse)?

    func holdNextDiscovery(_ onHold: @escaping @Sendable () -> Void) { self.onHold = onHold }

    func releaseDiscovery() {
        guard let held, let snapshot else { return }
        self.held = nil
        self.snapshot = nil
        held.resume(returning: snapshot)
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let path = request.url!.path
        let json: String
        if path.hasSuffix("/subscribe") {
            subscribed = request.httpMethod == "POST"
            json = "{\"id\":\"subscription\",\"channelId\":\"public\",\"subscribed\":\(subscribed)}"
        } else if path == "/api/v1/channels/public" {
            json = channelJSON
        } else {
            let discover = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.contains { $0.name == "discover" && $0.value == "1" } ?? false
            json = "{\"items\":\(discover || subscribed ? "[\(channelJSON)]" : "[]"),\"nextCursor\":null}"
            if discover, let onHold {
                self.onHold = nil
                let response = makeResponse(request, json: json)
                return await withCheckedContinuation { continuation in
                    held = continuation
                    snapshot = response
                    onHold()
                }
            }
        }
        return makeResponse(request, json: json)
    }

    private var channelJSON: String {
        """
        {"id":"public","name":"Public","prompt":"p","tone":"","schedule":{},
         "enabled":true,"kind":"channel","published":true,"owner":"subscriber",
         "subscribed":\(subscribed),"createdAt":"2026-12-01T00:00:00Z","updatedAt":"2026-12-01T00:00:00Z"}
        """
    }

    private func makeResponse(_ request: URLRequest, json: String) -> (Data, HTTPURLResponse) {
        (Data(json.utf8), HTTPURLResponse(url: request.url!, statusCode: 200,
                                        httpVersion: "HTTP/1.1", headerFields: nil)!)
    }
}
