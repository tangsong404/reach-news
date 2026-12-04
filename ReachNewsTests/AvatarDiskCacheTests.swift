import XCTest
import UIKit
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
    func testUploadStoresDiskAndDeletionPurgesAccountEntry() async {
        let root = temporaryRoot()
        let cache = AvatarDiskCache(root: root)
        let origin = URL(string: "https://example.test")!
        let credentials = InMemoryCredentials(token: "avatar-test", expiresAt: Date.distantFuture)
        let preferences = InMemoryPreferences()
        preferences.baseURLString = origin.absoluteString
        var deleted = false
        let transport = StubTransport { request in
            if request.httpMethod == "POST" { return (200, Data("{\"avatarUrl\":\"/api/v1/users/u/avatar\"}".utf8)) }
            if request.httpMethod == "DELETE" {
                deleted = true
                return (200, Data("{\"avatarUrl\":null}".utf8))
            }
            let avatar = deleted ? "null" : "\"/api/v1/users/u/avatar\""
            return (200, Data("{\"id\":\"u\",\"name\":\"User\",\"tier\":\"free\",\"avatarUrl\":\(avatar)}".utf8))
        }
        let client = APIClient(baseURL: origin, transport: transport, credentials: credentials)
        let session = SessionStore(credentials: credentials, preferences: preferences, makeClient: { _ in client }, avatarCache: cache)
        session.applyProfileForTesting(UserProfile(id: "u", name: "User", email: nil, tier: "free", avatarURLPath: nil, channelCount: 0))
        let data = UIGraphicsImageRenderer(size: CGSize(width: 64, height: 64)).image { context in
            UIColor.blue.setFill(); context.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
        }.pngData()!
        let uploaded = await session.uploadAvatar(imageData: data)
        XCTAssertTrue(uploaded)
        let reloaded = AvatarDiskCache(root: root)
        XCTAssertNotNil(reloaded.restore(token: "avatar-test", origin: origin))
        let removed = await session.deleteAvatar()
        XCTAssertTrue(removed)
        XCTAssertNil(reloaded.load(userID: "u", origin: origin))
        XCTAssertNil(reloaded.restore(token: "avatar-test", origin: origin))
        XCTAssertNil(session.avatarPreviewData)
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
