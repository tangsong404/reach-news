import XCTest
@testable import ReachNews

final class ConnectorCredentialTests: XCTestCase {
    private func query(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    func testConnectorDirectoryDecodesPerUserStatusAndPaging() async throws {
        let body = try Fixture.string("connectors")
        let transport = StubTransport { request in
            XCTAssertEqual(request.httpMethod, "GET")
            XCTAssertEqual(request.url?.path, "/api/v1/connectors")
            XCTAssertEqual(self.query(request), ["limit": "100"])
            return (200, Data(body.utf8))
        }
        let client = TestClient.make(transport: transport)
        let connectors = try await client.connectors()
        XCTAssertEqual(connectors.count, 2)
        let x = try XCTUnwrap(connectors.first { $0.id == "skl_x_research" })
        XCTAssertFalse(x.connected)
        XCTAssertTrue(x.requiresConnection)
        XCTAssertEqual(x.keys.map(\.key), ["X_COOKIE"])
        XCTAssertFalse(x.keys[0].configured)
        let dev = try XCTUnwrap(connectors.first { $0.id == "skl_dev_news" })
        XCTAssertTrue(dev.connected)
        XCTAssertFalse(dev.requiresConnection)
        XCTAssertFalse(body.contains("\"value\""))
    }

    func testCredentialEndpointsUseExactPathsMethodsAndBody() async throws {
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? ""
            if path == "/api/v1/connectors/skl_x_research/credentials" && method == "GET" {
                return (200, Data(#"{"id":"skl_x_research","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}]}"#.utf8))
            }
            if path == "/api/v1/connectors/skl_x_research/credentials" && method == "POST" {
                let raw = try XCTUnwrap(request.httpBody)
                let object = try XCTUnwrap(JSONSerialization.jsonObject(with: raw) as? [String: Any])
                XCTAssertEqual(Set(object.keys), Set(["key", "value"]))
                XCTAssertEqual(object["key"] as? String, "X_COOKIE")
                XCTAssertEqual(object["value"] as? String, "auth_token=a; ct0=b c")
                return (200, Data(#"{"key":"X_COOKIE","configured":true}"#.utf8))
            }
            if path == "/api/v1/connectors/skl_x_research/credentials/X_COOKIE" && method == "DELETE" {
                XCTAssertNil(request.httpBody)
                return (200, Data(#"{"key":"X_COOKIE","configured":false,"changed":true}"#.utf8))
            }
            XCTFail("Unexpected request \(method) \(path)")
            return (500, Data())
        }
        let client = TestClient.make(transport: transport)
        let detail = try await client.connectorCredentials(id: "skl_x_research")
        XCTAssertEqual(detail.keys.first?.configured, false)
        let saved = try await client.updateConnectorCredential(id: "skl_x_research", key: "X_COOKIE", value: "auth_token=a; ct0=b c")
        XCTAssertEqual(saved.key, "X_COOKIE")
        XCTAssertTrue(saved.configured)
        let removed = try await client.deleteConnectorCredential(id: "skl_x_research", key: "X_COOKIE")
        XCTAssertFalse(removed.configured)
        XCTAssertTrue(removed.changed)
        XCTAssertEqual(transport.recorded.count, 3)
    }

    func testConnectorCredentialErrorCodesPreserveMessage() async throws {
        for (status, code) in [(400, "invalid_credential"), (400, "credential_not_permitted"),
                               (400, "invalid_credential_key"), (403, "skill_disabled"),
                               (403, "skill_deleted"), (403, "collector_role_required"),
                               (403, "shell_entrypoint_required"), (403, "collector_unavailable"),
                               (403, "skill_approval_required"), (403, "skill_not_found"),
                               (405, "method_not_allowed")] {
            let transport = StubTransport(
                json: "{\"error\":{\"code\":\"\(code)\",\"message\":\"服务端拒绝\"}}",
                status: status
            )
            let client = TestClient.make(transport: transport)
            do {
                _ = try await client.updateConnectorCredential(id: "skl_x", key: "X_COOKIE", value: "x")
                XCTFail("Expected error for \(code)")
            } catch let error as APIError {
                XCTAssertEqual(error.errorCode?.rawValue, code)
                XCTAssertEqual(error.detailText, "服务端拒绝")
                if code == "invalid_credential" {
                    XCTAssertEqual(error.errorCode, .invalidCredential)
                }
            }
        }
    }

    @MainActor
    func testStoreTracksConnectionStateAndIdentityReset() async throws {
        var configured = false
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            if path == "/api/v1/connectors" {
                let connected = configured
                return (200, Data("""
                {"items":[{"id":"skl_x","name":"x-research","kind":"skill","description":"","iconUrl":null,"version":"v1","keys":[{"key":"X_COOKIE","configured":\(connected ? "true" : "false")}],"connected":\(connected ? "true" : "false")}],"nextCursor":null}
                """.utf8))
            }
            if path == "/api/v1/connectors/skl_x/credentials" && request.httpMethod == "POST" {
                configured = true
                return (200, Data(#"{"key":"X_COOKIE","configured":true}"#.utf8))
            }
            if path == "/api/v1/connectors/skl_x/credentials/X_COOKIE" {
                configured = false
                return (200, Data(#"{"key":"X_COOKIE","configured":false,"changed":true}"#.utf8))
            }
            return (404, Data(#"{"error":{"code":"not_found","message":"missing"}}"#.utf8))
        }
        let store = ConnectorStore(client: TestClient.make(transport: transport))
        await store.load()
        XCTAssertEqual(store.unconfiguredConnectors(for: ["skl_x"]).count, 1)
        let saved = await store.saveCredential(connectorID: "skl_x", key: "X_COOKIE", value: "secret cookie")
        XCTAssertTrue(saved)
        XCTAssertEqual(store.connector(id: "skl_x")?.connected, true)
        XCTAssertTrue(store.unconfiguredConnectors(for: ["skl_x"]).isEmpty)
        let unbound = await store.unbindCredential(connectorID: "skl_x", key: "X_COOKIE")
        XCTAssertTrue(unbound)
        XCTAssertNotEqual(store.connector(id: "skl_x")?.connected, true)
        store.reset()
        XCTAssertTrue(store.connectors.isEmpty)
        XCTAssertNil(store.detail)
    }
}
