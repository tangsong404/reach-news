import Foundation

/// Public display assets only. No session credentials, cookies or redirect following.
actor CollectorIconCache {
    static let shared = CollectorIconCache()
    typealias Fetch = (URLRequest) async throws -> (Data, URLResponse)

    private let session: URLSession
    private let httpCache: URLCache
    private let fetch: Fetch?
    private var images: [URL: Data] = [:]
    private var insertionOrder: [URL] = []
    private var inFlight: [URL: Task<Data?, Never>] = [:]
    private let maximumEntries = 128

    init(fetch: Fetch? = nil) {
        let cache = URLCache(memoryCapacity: 4 * 1_024 * 1_024,
                             diskCapacity: 16 * 1_024 * 1_024,
                             diskPath: fetch == nil ? "public-connector-icons" : nil)
        let configuration = URLSessionConfiguration.default
        configuration.urlCache = cache
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        configuration.requestCachePolicy = .reloadRevalidatingCacheData
        self.httpCache = cache
        self.session = URLSession(configuration: configuration, delegate: NoIconRedirects(), delegateQueue: nil)
        self.fetch = fetch
    }

    func cachedData(for url: URL) -> Data? {
        if let data = images[url] { return data }
        let request = URLRequest(url: url)
        if let cached = httpCache.cachedResponse(for: request),
           let response = cached.response as? HTTPURLResponse,
           response.statusCode == 200, response.mimeType == "image/svg+xml",
           CollectorIconValidation.isValidSVG(cached.data) {
            remember(cached.data, for: url)
            return cached.data
        }
        return nil
    }

    /// Even cached assets revalidate online; ?v is a cache key, not immutable history.
    func data(for url: URL) async -> Data? {
        if let task = inFlight[url] { return await task.value }
        let task = Task { await self.load(url) }
        inFlight[url] = task
        let result = await task.value
        inFlight[url] = nil
        return result
    }

    private func load(_ url: URL) async -> Data? {
        var request = URLRequest(url: url, cachePolicy: .reloadRevalidatingCacheData)
        request.timeoutInterval = 15
        let previous = cachedData(for: url)
        do {
            let (data, response): (Data, URLResponse)
            if let fetch {
                (data, response) = try await fetch(request)
            } else {
                (data, response) = try await session.data(for: request)
            }
            guard let http = response as? HTTPURLResponse,
                  http.statusCode == 200, response.mimeType == "image/svg+xml",
                  CollectorIconValidation.isValidSVG(data) else {
                images[url] = nil
                insertionOrder.removeAll { $0 == url }
                httpCache.removeCachedResponse(for: request)
                return nil
            }
            remember(data, for: url)
            return data
        } catch {
            // Temporary transport failures need not make an already verified icon flicker.
            return previous
        }
    }

    private func remember(_ data: Data, for url: URL) {
        images[url] = data
        insertionOrder.removeAll { $0 == url }
        insertionOrder.append(url)
        while insertionOrder.count > maximumEntries {
            let oldest = insertionOrder.removeFirst()
            images[oldest] = nil
        }
    }
}
