import XCTest
@testable import ReachNews

final class BriefConnectorTests: XCTestCase {
    private func payload(_ field: String) -> Data {
        Data("""
        {"id":"brief","channelId":"channel","title":"t","createdAt":"2026-12-01T00:00:00Z"\(field)}
        """.utf8)
    }

    func testMissingNullAndEmptyConnectorsNeverInferCurrentChannel() throws {
        for field in ["", ",\"connectors\":null", ",\"connectors\":[]"] {
            let brief = try JSONDecoder().decode(BriefDTO.self, from: payload(field)).toDomain()
            XCTAssertTrue(brief.connectors.isEmpty)
            XCTAssertTrue(brief.connectorDisplayItems.isEmpty)
        }
    }

    func testHistoricalDeletedSourcesSurviveAndDeduplicateByStableID() throws {
        let field = """
        ,"connectors":[
          {"id":"old","name":"历史来源","iconUrl":"/api/v1/collector-skills/old/icon.svg?v=1","deleted":true},
          {"id":"old","name":"duplicate","iconUrl":null,"deleted":false},
          {"id":"lost-id","name":"lost-id","iconUrl":null,"deleted":true}]
        """
        let brief = try JSONDecoder().decode(BriefDTO.self, from: payload(field)).toDomain()
        XCTAssertEqual(brief.connectors.map(\.id), ["old", "lost-id"])
        XCTAssertTrue(brief.connectors.allSatisfy(\.deleted))
        XCTAssertEqual(brief.connectorDisplayItems.map(\.name), ["历史来源", "lost-id"])
        XCTAssertNotNil(brief.connectorDisplayItems.first?.iconURLPath)
        XCTAssertNil(brief.connectorDisplayItems.last?.iconURLPath)
    }

    func testCursorCarriesTheSameHistoricalConnectorSnapshot() throws {
        let field = ",\"connectors\":[{\"id\":\"old\",\"name\":\"历史\",\"iconUrl\":null,\"deleted\":true}]"
        let cursor = try JSONDecoder().decode(CursorBriefDTO.self, from: payload(field)).toDomain()
        XCTAssertEqual(cursor.connectors.map(\.id), ["old"])
        XCTAssertEqual(cursor.connectors.first?.deleted, true)
    }

    func testLegacyCursorWithMissingNullAndEmptySourcesRemainsCompatible() throws {
        for field in ["", ",\"connectors\":null", ",\"connectors\":[]"] {
            let data = payload(field)
            let legacy = String(decoding: data, as: UTF8.self)
                .replacingOccurrences(of: "channelId", with: "channel_id")
                .replacingOccurrences(of: "createdAt", with: "created_at")
            let cursor = try JSONDecoder().decode(CursorBriefDTO.self, from: Data(legacy.utf8)).toDomain()
            XCTAssertEqual(cursor.channelID, "channel")
            XCTAssertTrue(cursor.connectors.isEmpty)
        }
    }

    @MainActor
    func testAllBriefReadEndpointsAndCursorPreserveHistoricalSources() async throws {
        let body = payload(",\"connectors\":[{\"id\":\"old\",\"name\":\"历史\",\"iconUrl\":null,\"deleted\":true}]")
        let transport = StubTransport { request in
            switch request.url?.path {
            case "/api/v1/briefs/brief":
                return (200, body)
            case "/api/v1/cursor":
                return (200, Data("{\"briefs\":[\(String(decoding: body, as: UTF8.self))],\"channels\":[]}".utf8))
            default:
                return (200, Data("{\"items\":[\(String(decoding: body, as: UTF8.self))],\"nextCursor\":null}".utf8))
            }
        }
        let client = TestClient.make(transport: transport)
        let global = try await client.allBriefs()
        let channel = try await client.briefs(channelID: "channel")
        let detail = try await client.brief(id: "brief")
        let cursor = try await client.cursor(since: nil)
        XCTAssertEqual(global.items.first?.connectors, detail.connectors)
        XCTAssertEqual(channel.items.first?.connectors, detail.connectors)
        XCTAssertEqual(cursor.briefs.first?.connectors, detail.connectors)
        XCTAssertEqual(detail.connectors.first?.deleted, true)
    }

    func testChannelSummaryShowsNamesThenCountAndEmptyState() {
        let items = (1...3).map { ConnectorDisplayItem(id: "id\($0)", name: "来源\($0)", iconURLPath: nil) }
        let locale = Locale(identifier: "zh-Hans")
        XCTAssertEqual(ConnectorDisplayItem.summary(Array(items.prefix(1)), locale: locale), "来源1")
        XCTAssertEqual(ConnectorDisplayItem.summary(Array(items.prefix(2)), locale: locale), "来源1、来源2")
        XCTAssertEqual(ConnectorDisplayItem.summary(items, locale: locale),
                       L10n.format("channelEdit.connectors.someSelected", locale: locale, 3))
        XCTAssertEqual(ConnectorDisplayItem.summary([], locale: locale),
                       L10n.string("channel.connectors.empty", locale: locale))
    }

    func testChannelDraftPreviewRetainsMissingIDsWithoutPromotingHistoricalSources() {
        let skills = [CollectorSkill(id: "active", name: "当前来源", available: true)]
        let items = ConnectorDisplayItem.selected(ids: ["missing", "active", "active"], skills: skills)
        XCTAssertEqual(items.map(\.id), ["missing", "active"])
        XCTAssertEqual(items.map(\.name), ["missing", "当前来源"])
        XCTAssertNil(items.first?.iconURLPath)
    }
}
