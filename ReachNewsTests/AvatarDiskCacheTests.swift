import XCTest
@testable import ReachNews

final class AvatarDiskCacheTests: XCTestCase {
    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("avatar-tests-" + UUID().uuidString)
    }

    func testDiskReloadAndAccountTokenOriginIsolation() {
        let root = temporaryRoot()
        let first = AvatarDiskCache(root: root)
        let origin = URL(string: "https://example.test")!
        first.store(data: Data([1,2,3]), userID: "account-a", resource: "/a", token: "token-a", origin: origin)
        let reloaded = AvatarDiskCache(root: root)
        XCTAssertEqual(reloaded.restore(token: "token-a", origin: origin)?.data, Data([1,2,3]))
        XCTAssertNil(reloaded.restore(token: "token-b", origin: origin))
        XCTAssertNil(reloaded.load(userID: "account-b", origin: origin))
        XCTAssertNil(reloaded.restore(token: "token-a", origin: URL(string: "https://other.test")!))
        reloaded.purge(userID: "account-a", token: "token-a", origin: origin)
        XCTAssertNil(first.restore(token: "token-a", origin: origin))
        XCTAssertNil(first.load(userID: "account-a", origin: origin))
    }

    @MainActor
    func testSessionRestoresCacheBeforeProfileNetworkAndPurgesOnLogout() {
        let origin = URL(string: "https://example.test")!
        let cache = AvatarDiskCache(root: temporaryRoot())
        cache.store(data: Data([4,5,6]), userID: "account-a", resource: "/avatar", token: "fixture", origin: origin)
        let preferences = InMemoryPreferences()
        preferences.baseURLString = origin.absoluteString
        let credentials = InMemoryCredentials(token: "fixture", expiresAt: Date.distantFuture)
        let session = SessionStore(credentials: credentials, preferences: preferences,
            makeClient: { url in APIClient(baseURL: url, transport: StubTransport(json: "{}"), credentials: credentials) },
            avatarCache: cache)
        XCTAssertNil(session.profile)
        XCTAssertEqual(session.avatarPreviewData, Data([4,5,6]), "Cached image must be available before /me finishes")
        session.handleUnauthorized()
        XCTAssertNil(session.avatarPreviewData)
        XCTAssertNil(cache.restore(token: "fixture", origin: origin))
        XCTAssertNil(cache.load(userID: "account-a", origin: origin))
    }
}
