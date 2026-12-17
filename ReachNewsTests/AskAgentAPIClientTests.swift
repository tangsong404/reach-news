import XCTest
@testable import ReachNews

/// All responses are fixed synthetic contract resources; never contacts a server or a model.
final class AskAgentAPIClientTests: XCTestCase {
    private typealias Object = [String: Any]
    private let baseURL = URL(string: "https://example.invalid/ignored/base?old=query#fragment")!
    private let conversationID = "aconv_demo_current"
    private let snapshotID = "asnap_00000000-0000-4000-8000-000000000001"

    private func fixtureSteps() throws -> [Object] {
        let bundle = Bundle(for: Self.self)
        for directory in ["AskAgentV3", "Fixtures/AskAgentV3", nil] as [String?] {
            if let url = bundle.url(forResource: "ask-agent-v3", withExtension: "json", subdirectory: directory) {
                let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? Object)
                let cases = try XCTUnwrap(object["cases"] as? [Object])
                return cases.flatMap { $0["steps"] as? [Object] ?? [] }
            }
        }
        throw NSError(domain: "AskAgentAPIClientTests", code: 1,
                      userInfo: [NSLocalizedDescriptionKey: "Missing bundled synthetic ask-agent-v3 fixture"])
    }
    private func response(_ type: String) throws -> Data {
        let step = try XCTUnwrap(fixtureSteps().first { $0["responseType"] as? String == type && ($0["status"] as? Int ?? 500) < 300 })
        return try JSONSerialization.data(withJSONObject: XCTUnwrap(step["response"]))
    }
    private func client(_ transport: HTTPTransporting, credentials: InMemoryCredentials = InMemoryCredentials(token: "synthetic-token")) -> AskAgentAPIClient {
        AskAgentAPIClient(baseURL: baseURL, credentials: credentials, transport: transport)
    }
    private func body(_ request: URLRequest) throws -> Object {
        try XCTUnwrap(JSONSerialization.jsonObject(with: XCTUnwrap(request.httpBody)) as? Object)
    }
    private func query(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }
    private func assertPrivateRequest(_ request: URLRequest, path: String, method: String = "GET") {
        XCTAssertEqual(request.url?.host, "example.invalid")
        XCTAssertEqual(request.url?.path, path)
        XCTAssertNil(request.url?.fragment)
        XCTAssertEqual(request.httpMethod, method)
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer synthetic-token")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Cache-Control"), "no-store")
        XCTAssertEqual(request.cachePolicy, .reloadIgnoringLocalCacheData)
        XCTAssertFalse(request.httpShouldHandleCookies)
    }

    func testBootstrapDoesNotUseBriefOrConversationCursors() async throws {
        let bytes = try response("AgentBootstrap")
        let api = client(StubTransport { request in
            self.assertPrivateRequest(request, path: "/api/v1/ask")
            XCTAssertEqual(self.query(request), ["limit": "100"])
            XCTAssertNil(request.httpBody)
            return (200, bytes)
        })
        let result = try await api.bootstrap()
        XCTAssertEqual(result.agent.id, "aagent_demo_owner")
        // Restricted bootstrap is valid: activeConversationId is not content read permission.
        XCTAssertNil(result.context)
    }

    func testContextTransmitsSixIndependentCursors() async throws {
        let bytes = try response("ContextSnapshot")
        let api = client(StubTransport { request in
            self.assertPrivateRequest(request, path: "/api/v1/ask/conversations/aconv_demo_current")
            XCTAssertEqual(self.query(request), ["after": "41", "messageAfter": "3", "executionAfter": "7",
                                                "activityAfter": "8", "proposalAfter": "9", "artifactAfter": "10", "limit": "100"])
            return (200, bytes)
        })
        _ = try await api.context(conversationID: conversationID,
                                  cursors: AskCursors(after: 41, messageAfter: 3, executionAfter: 7,
                                                      activityAfter: 8, proposalAfter: 9, artifactAfter: 10))
    }

    func testMessagesUseStableIdenticalHeaderBodyAndExplicitNullableSource() async throws {
        let bytes = try response("AgentMessageReceipt")
        let sources: [String?] = [nil, "brief_demo_source"]
        for source in sources {
            let api = client(StubTransport { request in
                self.assertPrivateRequest(request, path: "/api/v1/ask/messages", method: "POST")
                let value = try self.body(request)
                XCTAssertEqual(Set(value.keys), Set(["message", "requestId", "sourceBriefId"]))
                XCTAssertEqual(value["message"] as? String, "继续讨论")
                XCTAssertEqual(value["requestId"] as? String, "stable-message-001")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Idempotency-Key"), value["requestId"] as? String)
                if let source { XCTAssertEqual(value["sourceBriefId"] as? String, source) }
                else { XCTAssertTrue(value["sourceBriefId"] is NSNull) }
                return (202, bytes)
            })
            _ = try await api.enqueue(text: "继续讨论", requestID: "stable-message-001", sourceBriefID: source)
        }
    }

    func testContextOperationsHaveExactBodiesAndStatuses() async throws {
        for operation in ["save", "clear", "archive", "restore"] {
            let type = operation == "clear" ? "ClearReceipt" : operation == "restore" ? "RestoreReceipt" : "SaveReceipt"
            let status = ["save", "archive"].contains(operation) ? 201 : 200
            let path: String
            switch operation {
            case "save": path = "/api/v1/ask/snapshots"
            case "restore": path = "/api/v1/ask/snapshots/\(snapshotID)/restore"
            default: path = "/api/v1/ask/\(operation)"
            }
            let bytes = try response(type)
            let api = client(StubTransport { request in
                self.assertPrivateRequest(request, path: path, method: "POST")
                let value = try self.body(request)
                let named = ["save", "archive"].contains(operation)
                XCTAssertEqual(Set(value.keys), named ? Set(["requestId", "expectedConversationId", "name"]) : Set(["requestId", "expectedConversationId"]))
                XCTAssertEqual(value["requestId"] as? String, "stable-context-001")
                XCTAssertEqual(request.value(forHTTPHeaderField: "Idempotency-Key"), "stable-context-001")
                XCTAssertEqual(value["expectedConversationId"] as? String, self.conversationID)
                if named { XCTAssertEqual(value["name"] as? String, "资料讨论存档") }
                return (status, bytes)
            })
            switch operation {
            case "save": _ = try await api.save(name: "资料讨论存档", requestID: "stable-context-001", expectedConversationID: conversationID)
            case "clear": _ = try await api.clear(requestID: "stable-context-001", expectedConversationID: conversationID)
            case "archive": _ = try await api.archive(name: "资料讨论存档", requestID: "stable-context-001", expectedConversationID: conversationID)
            default: _ = try await api.restore(snapshotID: snapshotID, requestID: "stable-context-001", expectedConversationID: conversationID)
            }
        }
    }

    func testPersonalPromptReadAndPatchDoNotUseIdempotencyOrOwnerFields() async throws {
        let bytes = try response("Agent")
        let api = client(StubTransport { request in
            self.assertPrivateRequest(request, path: "/api/v1/ask/agent", method: request.httpBody == nil ? "GET" : "PATCH")
            XCTAssertNil(request.value(forHTTPHeaderField: "Idempotency-Key"))
            if request.httpBody != nil {
                let value = try self.body(request)
                XCTAssertEqual(Set(value.keys), Set(["prompt", "expectedVersion"]))
                XCTAssertEqual(value["prompt"] as? String, "")
                XCTAssertEqual(value["expectedVersion"] as? Int, 1)
            }
            return (200, bytes)
        })
        _ = try await api.agent()
        _ = try await api.updatePrompt(prompt: "", expectedVersion: 1)
    }

    func testAgentStatusJSONAndSSEUseOnlyAgentCursor() async throws {
        let page = try response("AgentEventPage")
        let state = try response("AgentState")
        let api = client(StubTransport { request in
            if request.url?.path == "/api/v1/ask/state" {
                self.assertPrivateRequest(request, path: "/api/v1/ask/state")
                XCTAssertTrue(self.query(request).isEmpty)
                return (200, state)
            }
            self.assertPrivateRequest(request, path: "/api/v1/ask/events")
            XCTAssertEqual(self.query(request), ["after": "305", "limit": "100"])
            XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "application/json")
            return (200, page)
        })
        _ = try await api.state()
        _ = try await api.statusEvents(after: 305)
        let request = try api.statusEventRequest(after: 305)
        assertPrivateRequest(request, path: "/api/v1/ask/events")
        XCTAssertEqual(query(request), ["after": "305"])
        XCTAssertEqual(request.value(forHTTPHeaderField: "Last-Event-ID"), "305")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Accept"), "text/event-stream")
    }

    func testArchiveCursorRemainsOpaqueAndDetailUsesSnapshotRoute() async throws {
        let list = try response("SnapshotList")
        let detail = try response("SnapshotDetail")
        let opaque = "asnap_0007+09/opaque?after=301&limit=1"
        let api = client(StubTransport { request in
            if request.url?.path == "/api/v1/ask/snapshots" {
                self.assertPrivateRequest(request, path: "/api/v1/ask/snapshots")
                XCTAssertEqual(self.query(request), ["limit": "50", "after": opaque])
                return (200, list)
            }
            self.assertPrivateRequest(request, path: "/api/v1/ask/snapshots/\(self.snapshotID)")
            XCTAssertTrue(self.query(request).isEmpty)
            return (200, detail)
        })
        _ = try await api.archives(after: opaque)
        _ = try await api.archiveDetail(id: snapshotID)
    }

    func testHTTPErrorCodesPreservedIncludingSourceRevocation() async throws {
        let cases: [(Int, String, AskClientError)] = [
            (401, "unauthorized", .unauthorized), (404, "not_found", .inaccessible),
            (403, "source_access_revoked", .server("source_access_revoked")),
            (409, "context_busy", .server("context_busy")), (409, "context_changed", .server("context_changed")),
            (409, "prompt_version_conflict", .server("prompt_version_conflict")),
            (409, "request_id_conflict", .server("request_id_conflict")), (429, "queue_full", .server("queue_full"))
        ]
        for (status, code, expected) in cases {
            let api = client(StubTransport(json: "{\"error\":{\"code\":\"\(code)\",\"message\":\"synthetic\"}}", status: status))
            do { _ = try await api.state(); XCTFail("Expected HTTP \(status)") }
            catch { XCTAssertEqual(error as? AskClientError, expected) }
        }
    }

    func testUnexpectedSuccessStatusesNeverCountAsAcceptance() async throws {
        for status in [200, 201, 204] {
            let api = client(StubTransport(json: "{}", status: status))
            do { _ = try await api.enqueue(text: "hello", requestID: "stable-001"); XCTFail("Expected exact 202") }
            catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch) }
        }
        let api = client(StubTransport(json: "{}", status: 200))
        do { _ = try await api.save(name: "", requestID: "save-001", expectedConversationID: conversationID); XCTFail("Expected exact 201") }
        catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch) }
    }

    func testWireValidatorRejectsLegacyAndMissingRequiredNullableFields() async throws {
        let valid = try response("AgentState")
        var value = try XCTUnwrap(JSONSerialization.jsonObject(with: valid) as? Object)
        value.removeValue(forKey: "runningActivity")
        let missing = try JSONSerialization.data(withJSONObject: value)
        for data in [Data("{}".utf8), missing, Data("{\"protocolVersion\":2,\"items\":[]}".utf8)] {
            let api = client(StubTransport { _ in (200, data) })
            do { _ = try await api.state(); XCTFail("Expected strict v3 wire rejection") }
            catch { XCTAssertEqual(error as? AskClientError, .protocolMismatch) }
        }
    }

    func testInvalidPublicInputsNeverReachTransport() async throws {
        let transport = StubTransport { _ in XCTFail("Invalid input sent to transport"); return (500, Data()) }
        let api = client(transport)
        for key in ["", " \n", "bad\r\nInjected: true", String(repeating: "x", count: 129)] {
            do { _ = try await api.enqueue(text: "hello", requestID: key); XCTFail("Invalid key accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        }
        for text in [" \n", String(repeating: "x", count: 20_001)] {
            do { _ = try await api.enqueue(text: text, requestID: "valid"); XCTFail("Invalid message accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        }
        for version in [0, -1, 9_007_199_254_740_992] {
            do { _ = try await api.updatePrompt(prompt: "", expectedVersion: version); XCTFail("Invalid version accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        }
        for name in ["bad\u{0}", "hidden\u{200B}", String(repeating: "n", count: 241)] {
            do { _ = try await api.save(name: name, requestID: "save", expectedConversationID: conversationID); XCTFail("Invalid name accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        }
        for cursor in [-1, 9_007_199_254_740_992] {
            XCTAssertThrowsError(try api.statusEventRequest(after: cursor))
            do { _ = try await api.statusEvents(after: cursor); XCTFail("Invalid cursor accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        }
        do { _ = try await api.clear(requestID: "clear", expectedConversationID: " \n"); XCTFail("Empty pointer accepted") }
        catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        do { _ = try await api.context(conversationID: "..", cursors: AskCursors()); XCTFail("Traversal accepted") }
        catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        do { _ = try await api.context(conversationID: conversationID, cursors: AskCursors(messageAfter: -1)); XCTFail("Negative context cursor accepted") }
        catch { XCTAssertEqual(error as? AskClientError, .invalidInput) }
        XCTAssertTrue(transport.recorded.isEmpty)
    }

    func testPathIDsCannotInjectQueryOrOwnerAndCursorIsNotNormalized() async throws {
        let bytes = try response("ContextSnapshot")
        let identifier = "conversation/segment?owner=someone#fragment"
        let api = client(StubTransport { request in
            let parts = try XCTUnwrap(URLComponents(url: request.url!, resolvingAgainstBaseURL: false))
            XCTAssertTrue(parts.percentEncodedPath.contains("%2F"))
            XCTAssertTrue(parts.percentEncodedPath.contains("%3F"))
            XCTAssertTrue(parts.percentEncodedPath.contains("%23"))
            XCTAssertNil(parts.fragment)
            XCTAssertNil(self.query(request)["owner"])
            XCTAssertEqual(self.query(request)["after"], "0")
            return (200, bytes)
        })
        _ = try await api.context(conversationID: identifier, cursors: AskCursors())
    }

    func testTransportFailureDoesNotRetryOrRekey() async throws {
        let transport = StubTransport { _ in throw URLError(.notConnectedToInternet) }
        let api = client(transport)
        do { _ = try await api.clear(requestID: "stable-clear", expectedConversationID: conversationID); XCTFail("Expected transport failure") }
        catch { XCTAssertEqual(error as? AskClientError, .transport) }
        XCTAssertEqual(transport.recorded.count, 1)
        let body = try XCTUnwrap(transport.recorded.first?.body)
        let value = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? Object)
        XCTAssertEqual(value["requestId"] as? String, "stable-clear")
    }

    func testMissingCredentialsAndInvalidBaseURLNeverReachTransport() async throws {
        let transport = StubTransport { _ in XCTFail("Invalid request reached transport"); return (500, Data()) }
        let unauthorized = client(transport, credentials: InMemoryCredentials())
        do { _ = try await unauthorized.bootstrap(); XCTFail("Missing credentials accepted") }
        catch { XCTAssertEqual(error as? AskClientError, .unauthorized) }
        for value in ["file:///api/v1/ask", "https://user:password@example.invalid"] {
            let api = AskAgentAPIClient(baseURL: URL(string: value)!, credentials: InMemoryCredentials(token: "synthetic-token"), transport: transport)
            do { _ = try await api.bootstrap(); XCTFail("Invalid Base URL accepted") }
            catch { XCTAssertEqual(error as? AskClientError, .unavailable) }
        }
        XCTAssertTrue(transport.recorded.isEmpty)
    }

    func testIdentityMatchesExistingAPIAndChangesWithCredentials() throws {
        let credentials = InMemoryCredentials(token: "synthetic-token")
        let transport = StubTransport(json: "{}")
        let api = client(transport, credentials: credentials)
        let old = AskAPIClient(baseURL: baseURL, credentials: credentials, transport: transport)
        let original = api.identity
        XCTAssertEqual(original, old.identity)
        XCTAssertNotNil(original)
        XCTAssertFalse(original?.contains("synthetic-token") ?? true)
        try credentials.store(token: "second-synthetic-token")
        XCTAssertNotEqual(original, api.identity)
        credentials.clearToken()
        XCTAssertNil(api.identity)
        XCTAssertThrowsError(try api.statusEventRequest(after: 0))
    }
}
