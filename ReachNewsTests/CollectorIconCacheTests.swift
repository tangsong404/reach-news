import XCTest
@testable import ReachNews

final class CollectorIconCacheTests: XCTestCase {
    func testCacheUsesFullURLAndRevalidatesWithoutCredentials() async throws {
        let fetcher = IconResponses()
        let cache = CollectorIconCache(fetch: { request in try await fetcher.fetch(request) })
        let first = URL(string: "https://example.test/api/v1/collector-skills/a/icon.svg?v=1")!
        let second = URL(string: "https://example.test/api/v1/collector-skills/a/icon.svg?v=2")!
        let data = await cache.data(for: first)
        XCTAssertNotNil(data)
        let cached = await cache.cachedData(for: first)
        XCTAssertEqual(cached, data)
        let other = await cache.cachedData(for: second)
        XCTAssertNil(other)
        _ = await cache.data(for: first)
        let requests = await fetcher.requests
        XCTAssertEqual(requests.count, 2, "Cached content still revalidates; v is not immutable")
        XCTAssertTrue(requests.allSatisfy { $0.value(forHTTPHeaderField: "Authorization") == nil && $0.value(forHTTPHeaderField: "Cookie") == nil })
        XCTAssertTrue(requests.allSatisfy { $0.cachePolicy == .reloadRevalidatingCacheData })
    }

    func testHTTPFailureEvictsCachedImageButTransportFailureRetainsIt() async {
        let fetcher = IconResponses()
        let cache = CollectorIconCache(fetch: { request in try await fetcher.fetch(request) })
        let url = URL(string: "https://example.test/api/v1/collector-skills/a/icon.svg?v=1")!
        let original = await cache.data(for: url)
        await fetcher.setFailure(status: nil, offline: true)
        let offline = await cache.data(for: url)
        XCTAssertEqual(offline, original)
        await fetcher.setFailure(status: 404, offline: false)
        let missing = await cache.data(for: url)
        let cached = await cache.cachedData(for: url)
        XCTAssertNil(missing)
        XCTAssertNil(cached)
    }
}

private actor IconResponses {
    private(set) var requests: [URLRequest] = []
    private var status = 200
    private var offline = false
    func setFailure(status: Int?, offline: Bool) { self.status = status ?? 200; self.offline = offline }
    func fetch(_ request: URLRequest) async throws -> (Data, URLResponse) {
        requests.append(request)
        if offline { throw URLError(.notConnectedToInternet) }
        let data = Data("<svg xmlns='http://www.w3.org/2000/svg'><path d='M0 0 L10 10'/></svg>".utf8)
        return (data, HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                      headerFields: ["Content-Type": "image/svg+xml", "ETag": "test"])!)
    }
}
