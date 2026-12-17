import XCTest
@testable import ReachNews

final class ConnectorFlowTests: XCTestCase {
    func testConnectorDTOAlwaysUsesKeysForConnected() throws {
        let payload = #"{"id":"x","name":"x-research","connected":true,"keys":[{"key":"K","configured":false}]}"#
        let dto = try JSONDecoder().decode(ConnectorDTO.self, from: Data(payload.utf8))
        XCTAssertFalse(dto.toDomain().connected)

        let emptyPayload = #"{"id":"n","name":"no-keys","connected":false,"keys":[]}"#
        let emptyDTO = try JSONDecoder().decode(ConnectorDTO.self, from: Data(emptyPayload.utf8))
        XCTAssertTrue(emptyDTO.toDomain().connected)
    }

    func testCredentialBodyDescriptionRedactsValue() {
        let body = ConnectorCredentialBody(key: "X_COOKIE", value: "secret-value")
        XCTAssertFalse(body.description.contains("secret-value"))
        XCTAssertFalse(body.debugDescription.contains("secret-value"))
    }

    func testCredentialUpdateRejectsHTTPBaseURL() async {
        let transport = StubTransport(json: #"{"key":"X_COOKIE","configured":true}"#)
        let client = TestClient.make(transport: transport, baseURL: URL(string: "http://example.com")!)
        var caught: APIError?
        do {
            _ = try await client.updateConnectorCredential(id: "skl_x", key: "X_COOKIE", value: "secret")
        } catch let error as APIError {
            caught = error
        } catch {}
        XCTAssertEqual(caught, .invalidConfiguration)
        XCTAssertTrue(transport.recorded.isEmpty)
    }

    func testDirectoryPaginationAndRepeatedCursorGuard() async throws {
        let transport = StubTransport { request in
            let cursor = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "cursor" })?.value
            if cursor == nil {
                let body = #"{"items":[{"id":"a","name":"A","keys":[{"key":"K","configured":false}]}],"nextCursor":"1"}"#
                return (200, Data(body.utf8))
            }
            let body = #"{"items":[{"id":"b","name":"B","keys":[]}],"nextCursor":"1"}"#
            return (200, Data(body.utf8))
        }
        let client = TestClient.make(transport: transport)
        let connectors = try await client.connectors()
        XCTAssertEqual(connectors.map { $0.id }, ["a", "b"])
        XCTAssertEqual(transport.recorded.count, 2)
        XCTAssertTrue(transport.recorded.allSatisfy { $0.url.query?.contains("limit=100") == true })
    }

    @MainActor
    func testStoreUnauthorizedResetsStateAndCallsHandler() async {
        let transport = StubTransport(
            json: #"{"error":{"code":"unauthorized","message":"expired"}}"#,
            status: 401
        )
        let store = ConnectorStore(client: TestClient.make(transport: transport))
        var handlerCalls = 0
        store.onUnauthorized = { handlerCalls += 1 }
        await store.load()
        XCTAssertEqual(handlerCalls, 1)
        XCTAssertTrue(store.connectors.isEmpty)
        XCTAssertFalse(store.isLoading)
    }

    @MainActor
    func testForbiddenSaveKeepsDetailAndRefreshesDirectory() async {
        var directoryCalls = 0
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET" && path == "/api/v1/connectors" {
                directoryCalls += 1
                let body = #"{"items":[{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}],"connected":false}],"nextCursor":null}"#
                return (200, Data(body.utf8))
            }
            if request.httpMethod == "GET" && path == "/api/v1/connectors/skl_x/credentials" {
                let body = #"{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}]}"#
                return (200, Data(body.utf8))
            }
            if request.httpMethod == "POST" && path == "/api/v1/connectors/skl_x/credentials" {
                let body = #"{"error":{"code":"skill_approval_required","message":"not approved"}}"#
                return (403, Data(body.utf8))
            }
            return (404, Data(#"{"error":{"code":"not_found","message":"missing"}}"#.utf8))
        }
        let store = ConnectorStore(client: TestClient.make(transport: transport))
        await store.load()
        await store.loadDetail(id: "skl_x")
        let saved = await store.saveCredential(connectorID: "skl_x", key: "X_COOKIE", value: "secret")
        XCTAssertFalse(saved)
        XCTAssertEqual(store.detailError?.errorCode, .skillApprovalRequired)
        XCTAssertEqual(store.detail?.id, "skl_x")
        XCTAssertEqual(directoryCalls, 2)
        XCTAssertTrue(store.detailError?.blocksConnectorEntry == true)
    }

    @MainActor
    func testDetailNotFoundRemovesConnector() async {
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET" && path == "/api/v1/connectors" {
                let body = #"{"items":[{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}],"connected":false}],"nextCursor":null}"#
                return (200, Data(body.utf8))
            }
            if request.httpMethod == "GET" && path == "/api/v1/connectors/skl_x/credentials" {
                let body = #"{"error":{"code":"skill_not_found","message":"missing"}}"#
                return (404, Data(body.utf8))
            }
            return (500, Data())
        }
        let store = ConnectorStore(client: TestClient.make(transport: transport))
        await store.load()
        await store.loadDetail(id: "skl_x")
        XCTAssertEqual(store.detailError?.errorCode, .skillNotFound)
        XCTAssertTrue(store.connectors.isEmpty)
        XCTAssertNil(store.detail)
    }

    @MainActor
    func testInvalidCredentialKeepsStateWithoutDirectoryRefresh() async {
        var directoryCalls = 0
        let secret = "top-secret-value"
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET" && path == "/api/v1/connectors" {
                directoryCalls += 1
                let body = #"{"items":[{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}],"connected":false}],"nextCursor":null}"#
                return (200, Data(body.utf8))
            }
            if request.httpMethod == "GET" && path == "/api/v1/connectors/skl_x/credentials" {
                let body = #"{"id":"skl_x","name":"x-research","keys":[{"key":"X_COOKIE","configured":false}]}"#
                return (200, Data(body.utf8))
            }
            if request.httpMethod == "POST" && path == "/api/v1/connectors/skl_x/credentials" {
                let body = #"{"error":{"code":"invalid_credential","message":"值不合法"}}"#
                return (400, Data(body.utf8))
            }
            return (500, Data())
        }
        let store = ConnectorStore(client: TestClient.make(transport: transport))
        await store.load()
        await store.loadDetail(id: "skl_x")

        let saved = await store.saveCredential(connectorID: "skl_x", key: "X_COOKIE", value: secret)
        XCTAssertFalse(saved)
        XCTAssertEqual(store.saveError?.errorCode, .invalidCredential)
        XCTAssertEqual(store.saveError?.detailText, "值不合法")
        XCTAssertFalse(store.isSaving)
        XCTAssertNil(store.detailError)
        XCTAssertEqual(directoryCalls, 1)
        XCTAssertEqual(store.connector(id: "skl_x")?.connected, false)
        XCTAssertEqual(store.detail?.keys.first?.configured, false)
        XCTAssertFalse(String(describing: store.saveError).contains(secret))
        XCTAssertFalse(String(describing: store.connectors).contains(secret))
        XCTAssertFalse(String(describing: store.detail).contains(secret))
    }

    func testRequiresConnectionOnlyWhenKeysAreIncomplete() throws {
        let noKeys = Connector(id: "dev", name: "dev-news", keys: [])
        XCTAssertTrue(noKeys.connected)
        XCTAssertFalse(noKeys.requiresConnection)

        let partialPayload = #"{"id":"p","name":"p","keys":[{"key":"A","configured":true},{"key":"B","configured":false}]}"#
        let partialDTO = try JSONDecoder().decode(ConnectorDTO.self, from: Data(partialPayload.utf8))
        let partial = partialDTO.toDomain()
        XCTAssertFalse(partial.connected)
        XCTAssertTrue(partial.requiresConnection)

        let configuredPayload = #"{"id":"c","name":"c","keys":[{"key":"A","configured":true}]}"#
        let configuredDTO = try JSONDecoder().decode(ConnectorDTO.self, from: Data(configuredPayload.utf8))
        let configured = configuredDTO.toDomain()
        XCTAssertTrue(configured.connected)
        XCTAssertFalse(configured.requiresConnection)
    }

    func testSingleUnconfiguredKeyOnlyWhenExactlyOneMissing() {
        let oneMissing = Connector(
            id: "x",
            name: "x-research",
            keys: [ConnectorKey(key: "A", configured: false), ConnectorKey(key: "B", configured: true)]
        )
        XCTAssertEqual(oneMissing.singleUnconfiguredKey?.key, "A")

        let twoMissing = Connector(
            id: "x",
            name: "x-research",
            keys: [ConnectorKey(key: "A", configured: false), ConnectorKey(key: "B", configured: false)]
        )
        XCTAssertNil(twoMissing.singleUnconfiguredKey)

        let noneMissing = Connector(
            id: "x",
            name: "x-research",
            keys: [ConnectorKey(key: "A", configured: true)]
        )
        XCTAssertNil(noneMissing.singleUnconfiguredKey)
    }

    func testChannelFailureMatcherIdentifiesCredentialFailuresAndTargets() {
        let date = Date(timeIntervalSince1970: 0)
        let channel = Channel(
            id: "chn_x",
            name: "X",
            prompt: "",
            tone: "",
            schedule: Schedule(),
            enabled: true,
            connectorIDs: [],
            connectors: [],
            lastBriefAt: nil,
            kind: .channel,
            createdAt: date,
            updatedAt: date,
            collectorSkillIDs: ["skl_x", "skl_other"]
        )
        let connectors = [
            Connector(id: "skl_x", name: "x-research", keys: [ConnectorKey(key: "X_COOKIE", configured: false)]),
            Connector(id: "skl_other", name: "other", keys: [])
        ]

        XCTAssertTrue(ChannelConnectorFailureMatcher.isCredentialFailure(
            "尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试"
        ))
        XCTAssertTrue(ChannelConnectorFailureMatcher.isCredentialFailure(
            "Credential cannot be decrypted"
        ))
        XCTAssertTrue(ChannelConnectorFailureMatcher.isCredentialFailure(
            "采集权限或版本已改变，请重新运行"
        ))
        XCTAssertFalse(ChannelConnectorFailureMatcher.isCredentialFailure(""))
        XCTAssertFalse(ChannelConnectorFailureMatcher.isCredentialFailure("no material"))

        XCTAssertEqual(
            ChannelConnectorFailureMatcher.connector(
                for: "尚未连接「x-research」：请在客户端填写 X_COOKIE 后重试",
                channel: channel,
                connectors: connectors
            )?.id,
            "skl_x"
        )
        XCTAssertEqual(
            ChannelConnectorFailureMatcher.connector(
                for: "凭据无法解密：X_COOKIE，请在客户端重新填写",
                channel: channel,
                connectors: connectors
            )?.id,
            "skl_x"
        )
        XCTAssertEqual(
            ChannelConnectorFailureMatcher.connector(
                for: "采集权限或版本已改变，请重新运行",
                channel: channel,
                connectors: connectors
            )?.id,
            "skl_x"
        )
        XCTAssertNil(
            ChannelConnectorFailureMatcher.connector(
                for: "  ",
                channel: channel,
                connectors: connectors
            )
        )
    }

    @MainActor
    func testChannelStoreSetEnabledReturnsResultAndRollsBack() async {
        let channelJSON = """
        {"items":[{"id":"chn_x","name":"X","prompt":"p","tone":"","schedule":{},"enabled":true,
         "connectorIds":[],"collectorSkillIds":["skl_x"],"lastBriefAt":null,"kind":"channel",
         "createdAt":"2026-11-20T02:01:50.774Z","updatedAt":"2026-11-20T02:01:50.774Z"}],
         "nextCursor":null}
        """
        let updatedJSON = """
        {"id":"chn_x","name":"X","prompt":"p","tone":"","schedule":{},"enabled":false,
         "connectorIds":[],"collectorSkillIds":["skl_x"],"lastBriefAt":null,"kind":"channel",
         "createdAt":"2026-11-20T02:01:50.774Z","updatedAt":"2026-11-20T02:01:50.774Z"}
        """
        var failPatch = true
        let transport = StubTransport { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET" && path == "/api/v1/channels" {
                if request.url?.query?.contains("discover=1") == true {
                    return (200, Data(#"{"items":[],"nextCursor":null}"#.utf8))
                }
                return (200, Data(channelJSON.utf8))
            }
            if request.httpMethod == "PATCH" && path == "/api/v1/channels/chn_x" {
                if failPatch {
                    let body = #"{"error":{"code":"skill_approval_required","message":"connect first"}}"#
                    return (403, Data(body.utf8))
                }
                return (200, Data(updatedJSON.utf8))
            }
            return (404, Data(#"{"error":{"code":"not_found","message":"missing"}}"#.utf8))
        }
        let store = ChannelStore(client: TestClient.make(transport: transport))
        await store.load()
        XCTAssertEqual(store.channel(id: "chn_x")?.enabled, true)

        let failed = await store.setEnabled(false, for: "chn_x")
        XCTAssertFalse(failed)
        XCTAssertEqual(store.channel(id: "chn_x")?.enabled, true)
        XCTAssertEqual(store.error?.errorCode, .skillApprovalRequired)

        failPatch = false
        let succeeded = await store.setEnabled(false, for: "chn_x")
        XCTAssertTrue(succeeded)
        XCTAssertEqual(store.channel(id: "chn_x")?.enabled, false)
    }
}
