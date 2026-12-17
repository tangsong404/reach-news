import XCTest
@testable import ReachNews

@MainActor
final class BriefConnectorLinksTests: XCTestCase {
    private func brief() throws -> Brief {
        let json = """
        {"id":"b","channelId":"c","title":"t","createdAt":"2026-12-02T00:00:00Z",
         "sections":[
           {"title":"same-name","connectorId":"one","items":[{"title":"a","itemIds":["a","a","bad"]}]},
           {"title":"same-name","connectorId":"two","items":[{"title":"other","itemIds":["other"]}]},
           {"title":"one","items":[{"title":"unknown","itemIds":["unknown"]}]}]}
        """
        return try JSONDecoder().decode(BriefDTO.self, from: Data(json.utf8)).toDomain()
    }

    func testStableConnectorIDMappingDeduplicatesWithoutNameGuessing() throws {
        let b = try brief()
        XCTAssertEqual(b.materialIDs(connectorID: "one"), ["a", "bad"])
        XCTAssertEqual(b.materialIDs(connectorID: "two"), ["other"])
        XCTAssertTrue(b.materialIDs(connectorID: "same-name").isEmpty)
        XCTAssertTrue(b.materialIDs(connectorID: "missing").isEmpty)
    }

    func testFetchesOnlyThisBriefsAttributedIDsAndRetainsPerItemFailure() async throws {
        let transport = StubTransport { request in
            XCTAssertTrue(request.url!.path.hasPrefix("/api/v1/briefs/b/items/"))
            if request.url!.path.hasSuffix("/bad") {
                return (500, Data("{\"error\":{\"code\":\"internal_error\",\"message\":\"failed\"}}".utf8))
            }
            return (200, Data("{\"id\":\"a\",\"title\":\"Article\",\"url\":\"https://example.test/a\"}".utf8))
        }
        let store = BriefConnectorLinksStore(brief: try brief(), client: TestClient.make(transport: transport))
        await store.load(connectorID: "one")
        XCTAssertEqual(store.materials["a"]?.title, "Article")
        XCTAssertTrue(store.failedIDs.contains("bad"))
        XCTAssertEqual(transport.recorded.map { $0.url.lastPathComponent }, ["a", "bad"])
        await store.load(connectorID: "one")
        XCTAssertEqual(transport.recorded.count, 2, "Reopening reuses success and offers explicit failed-item retry")
        await store.retry(id: "other", connectorID: "one")
        XCTAssertEqual(transport.recorded.count, 2, "Must not fetch another connector's item")
        await store.retry(id: "bad", connectorID: "one")
        XCTAssertEqual(transport.recorded.count, 3)
    }

    func testUnsafeURLCannotBecomeAnInAppBrowserDestination() async throws {
        let transport = StubTransport(json: "{\"id\":\"a\",\"title\":\"Bad\",\"url\":\"javascript:alert(1)\"}")
        let store = BriefConnectorLinksStore(brief: try brief(), client: TestClient.make(transport: transport))
        await store.load(connectorID: "one")
        XCTAssertNil(store.materials["a"])
        XCTAssertTrue(store.failedIDs.contains("a"))
    }

    func testNativeBrowserAllowsOnlySafeWebDestinations() {
        XCTAssertNotNil(InAppBrowserDestination(validating: URL(string: "https://example.test/article")!))
        XCTAssertNotNil(InAppBrowserDestination(validating: URL(string: "http://example.test/article")!))
        XCTAssertNil(InAppBrowserDestination(validating: URL(string: "javascript:alert(1)")!))
        XCTAssertNil(InAppBrowserDestination(validating: URL(string: "file:///tmp/document")!))
        XCTAssertNil(InAppBrowserDestination(validating: URL(string: "https://user:secret@example.test/a")!))
    }

    func testChannelWeekdaysAreShortAndNeverHavePeriods() {
        let schedule = Schedule(timesByWeekday: ["mon": ["08:00"], "sat": ["08:00"]])
        for locale in [Locale(identifier: "en"), Locale(identifier: "zh-Hans")] {
            XCTAssertEqual(ScheduleDisplay.summary(schedule, locale: locale), "Mon Sat 08:00")
        }
    }
}
