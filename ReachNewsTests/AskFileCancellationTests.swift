import XCTest
@testable import ReachNews

@MainActor
final class AskFileCancellationTests: XCTestCase {
    func testClosingPreviewCancelsDownloadAndDoesNotRestorePrivateText() async throws {
        let started = expectation(description: "Download started")
        let cancelled = expectation(description: "Download task cancelled")
        let fixture = AskUITestFixture()
        let transport = CancellableFileTransport(fixture: fixture, started: { started.fulfill() }, cancelled: { cancelled.fulfill() })
        let api = AskAPIClient(baseURL: URL(string: "https://ui-fixture.invalid")!, credentials: InMemoryCredentials(token: "test"), transport: transport)
        _ = try await api.enqueue(briefID: "ui-fixture-brief", text: "Make a file", requestID: "file-test")
        let journal = AskPendingJournal(directory: FileManager.default.temporaryDirectory.appendingPathComponent("ask-file-test-\(UUID().uuidString)"))
        let store = AskConversationStore(briefID: "ui-fixture-brief", api: api, stream: nil, journal: journal)
        await store.refresh()
        let artifact = try XCTUnwrap(store.artifacts.first)
        let preview = Task { await store.preview(artifact) }
        await fulfillment(of: [started], timeout: 5)
        XCTAssertTrue(store.isDownloading)
        store.closeFile()
        await fulfillment(of: [cancelled], timeout: 5)
        await preview.value
        XCTAssertNil(store.fileText)
        XCTAssertNil(store.fileArtifact)
        XCTAssertFalse(store.isDownloading)
        XCTAssertNil(store.errorKey, "A deliberately closed preview is not a network error")
    }
}

private struct CancellableFileTransport: HTTPTransporting {
    let fixture: AskUITestFixture
    let started: @Sendable () -> Void
    let cancelled: @Sendable () -> Void
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        if request.url!.path.contains("/files/") {
            started()
            do { try await Task.sleep(nanoseconds: 60_000_000_000) }
            catch { cancelled(); throw error }
        }
        return try fixture.response(request)
    }
}
