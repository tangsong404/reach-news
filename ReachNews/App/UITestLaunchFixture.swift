#if DEBUG
import Foundation

/// Explicit, debug-only launch fixture. Uses the production stores and navigation,
/// but replaces all persistence and HTTP transport; never reads Keychain or sends a request.
@MainActor
enum UITestLaunchFixture {
    static var isEnabled: Bool { ProcessInfo.processInfo.arguments.contains("-ui-testing") }

    static func makeEnvironment() -> AppEnvironment {
        let credentials = UITestCredentials()
        let preferences = UITestPreferences()
        let client = APIClient(
            baseURL: URL(string: "https://ui-fixture.invalid")!,
            transport: UITestTransport(),
            credentials: credentials
        )
        return AppEnvironment(
            client: client,
            credentials: credentials,
            preferences: preferences,
            savedStorage: UITestSavedBriefs(),
            channelColorStorage: UITestChannelColors()
        )
    }
}

private final class UITestCredentials: CredentialProviding {
    private var value: String? = ProcessInfo.processInfo.arguments.contains("-ui-login") ? nil : "non-secret-ui-fixture-token"
    private var expiry = Date.distantFuture
    func token() -> String? { value }
    func store(token: String) throws { value = token }
    func clearToken() { value = nil }
    func expiresAt() -> Date? { expiry }
    func store(expiresAt: Date) { expiry = expiresAt }
}

private final class UITestPreferences: PreferencesStoring {
    var baseURLString = "https://ui-fixture.invalid"
    var languagePreference = "zh-Hans"
    var lastSeenAt: Date?
    var lastUserName = "UI Fixture"
    var readerStyle = ProcessInfo.processInfo.environment["UI_TEST_STYLE"] ?? "editorial"
    var themeTint = "azure"
    var appearanceMode = ProcessInfo.processInfo.environment["UI_TEST_APPEARANCE"] ?? "light"
    var readingTextScale: Double?
    var readingTextSize = ProcessInfo.processInfo.environment["UI_TEST_TEXT_SIZE"] ?? "standard"
}

private final class UITestSavedBriefs: SavedBriefsStoring {
    private(set) var savedBriefIDs: Set<String> = ["ui-fixture-brief"]
    func toggle(_ briefID: String) -> Set<String> {
        if !savedBriefIDs.insert(briefID).inserted { savedBriefIDs.remove(briefID) }
        return savedBriefIDs
    }
}

private final class UITestChannelColors: ChannelColorStoring {
    private var values: [String: Int] = [:]
    var assignments: [String: Int] { values }
    func setColorIndex(_ index: Int, for channelID: String) { values[channelID] = index }
    func colorIndex(for channelID: String) -> Int? { values[channelID] }
    func remove(_ channelID: String) { values.removeValue(forKey: channelID) }
}

/// Fail closed for an unhandled endpoint: this class has no network fallback.
private final class UITestTransport: HTTPTransporting, @unchecked Sendable {
    private let lock = NSLock()
    private let ask = AskAgentUITestFixture(phase: ProcessInfo.processInfo.environment["UI_TEST_ASK_PHASE"])
    private var isPublicSubscribed = false
    private var ownEnabled = true
    private var ownChannel: [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        var channel = Self.channel
        channel["enabled"] = ownEnabled
        return channel
    }
    private func updateOwnEnabled(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        ownEnabled = value
    }
    private var publicSubscribed: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isPublicSubscribed
    }
    private func setPublicSubscribed(_ value: Bool) {
        lock.lock()
        defer { lock.unlock() }
        isPublicSubscribed = value
    }

    private static func publicChannel(subscribed: Bool) -> [String: Any] {
        var channel = Self.channel
        channel["id"] = "ui-discover-channel"
        channel["name"] = "发现测试频道"
        channel["prompt"] = "这是公开频道的方向摘要，用于检查完整卡片和留白。"
        channel["owner"] = "subscriber"
        channel["published"] = true
        channel["subscribed"] = subscribed
        channel["creator"] = ["id": "ui-public-creator", "name": "林川", "avatarUrl": NSNull()]
        if ProcessInfo.processInfo.environment["UI_TEST_LAYOUT_STRESS"] == "1" {
            channel["name"] = "很长的频道名称：全球技术与市场动态持续跟踪观察"
            channel["prompt"] = "较长的频道方向描述用于检查不同长度的内容如何自然换行，不把文字和操作按钮挤在一起，也不留下过大的空白区域。"
            channel["collectorSkillIds"] = (1...5).map { "stress-source-\($0)" }
            channel["collectorSkills"] = (1...5).map { ["id": "stress-source-\($0)", "name": "连接器\($0)", "available": true, "iconUrl": NSNull()] as [String: Any] }
            channel["schedule"] = ["mon": ["08:00", "18:00"], "wed": ["08:00", "18:00"], "fri": ["08:00", "18:00"]]
        }
        return channel
    }

    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let path = request.url?.path ?? ""
        if path == "/api/v1/briefs/ui-fixture-brief/ask" || path == "/api/v1/ask" || path.hasPrefix("/api/v1/ask/") {
            if path == "/api/v1/ask", request.httpMethod == "GET",
               ProcessInfo.processInfo.environment["UI_TEST_AGENT_REFRESH_MODE"] != nil {
                try await Task.sleep(for: .seconds(2))
            }
            if path == "/api/v1/ask/snapshots", request.httpMethod == "GET",
               let mode = ProcessInfo.processInfo.environment["UI_TEST_AGENT_ARCHIVES"] {
                try await Task.sleep(for: .seconds(2))
                if mode == "error" {
                    return (Data("{\"error\":{\"code\":\"temporarily_unavailable\",\"message\":\"Offline fixture error\"}}".utf8),
                            HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: nil)!)
                }
            }
            return try ask.response(request)
        }
        let payload: [String: Any]
        switch path {
        case "/health":
            payload = ["ok": true]
        case "/api/v1/me":
            payload = [
                "id": "ui-fixture-user", "name": "UI Fixture", "tier": "pro",
                "email": "fixture@example.invalid", "channelCount": 1,
                "capabilities": ["tier": "admin", "ask": true, "briefImages": false]
            ]
        case "/api/v1/settings":
            payload = ["timeZone": "Asia/Shanghai"]
        case "/api/v1/channels":
            let discover = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?
                .queryItems?.contains { $0.name == "discover" && $0.value == "1" } ?? false
            var subscribed = Self.channel
            subscribed["id"] = "ui-subscribed-channel"
            subscribed["name"] = "已订阅测试频道"
            subscribed["owner"] = "subscriber"
            subscribed["subscribed"] = true
            subscribed["published"] = true
            let publicChannel = Self.publicChannel(subscribed: publicSubscribed)
            var ownPublic = ownChannel
            ownPublic["published"] = true
            let mine = publicSubscribed ? [ownChannel, subscribed, publicChannel] : [ownChannel, subscribed]
            payload = ["items": discover ? [publicChannel, subscribed, ownPublic] : mine, "nextCursor": NSNull()]
        case "/api/v1/channels/ui-discover-channel/subscribe":
            guard request.httpMethod == "POST" || request.httpMethod == "DELETE" else { throw URLError(.unsupportedURL) }
            setPublicSubscribed(request.httpMethod == "POST")
            payload = ["id": "ui-subscription", "channelId": "ui-discover-channel", "subscribed": publicSubscribed]
        case "/api/v1/channels/ui-discover-channel":
            payload = Self.publicChannel(subscribed: publicSubscribed)
        case "/api/v1/briefs":
            payload = ["items": [Self.brief], "nextCursor": NSNull()]
        case "/api/v1/briefs/ui-fixture-brief/items/ui-source-1":
            payload = ["id": "ui-source-1", "title": "本期来源文章", "url": "https://example.invalid/source-one", "metadata": [:]]
        case "/api/v1/briefs/ui-fixture-brief":
            var saved = Self.brief
            saved.removeValue(forKey: "channelName")
            payload = saved
        case "/api/v1/channels/ui-fixture-channel":
            if request.httpMethod == "PATCH", let body = request.httpBody,
               let fields = try JSONSerialization.jsonObject(with: body) as? [String: Any],
               let enabled = fields["enabled"] as? Bool {
                updateOwnEnabled(enabled)
            }
            payload = ownChannel
        case "/api/v1/cursor":
            payload = ["briefs": [], "channels": []]
        case "/api/v1/collector-skills":
            payload = ["items": [["id": "ui-fixture-skill", "name": "离线采集方法", "description": "固定来源", "available": true, "version": "test-v1", "iconUrl": NSNull()]], "nextCursor": NSNull()]
        case "/api/v1/connectors", "/api/v1/channels/ui-fixture-channel/runs":
            payload = ["items": [], "nextCursor": NSNull()]
        default:
            throw URLError(.unsupportedURL)
        }
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.sortedKeys])
        let response = HTTPURLResponse(
            url: request.url!, statusCode: 200, httpVersion: "HTTP/1.1",
            headerFields: ["Content-Type": "application/json"]
        )!
        return (data, response)
    }

    private static let channel: [String: Any] = [
        "id": "ui-fixture-channel", "name": "离线测试频道", "prompt": "固定测试数据",
        "enabled": true, "owner": "creator", "kind": "channel", "schedule": ["mon": ["08:00"]],
        "collectorSkillIds": ["ui-fixture-skill"],
        "collectorSkills": [["id": "ui-fixture-skill", "name": "离线采集方法", "available": true, "version": "test-v1", "iconUrl": NSNull()]],
        "collectionStatus": ["available": true, "pausedReason": NSNull()],
        "createdAt": "2026-11-20T00:00:00.000Z"
    ]

    private static let brief: [String: Any] = [
        "id": "ui-fixture-brief", "channelId": "ui-fixture-channel",
        "channelName": "离线测试频道", "title": "离线测试日报：市场与技术动态",
        "summary": "固定测试数据，用于验证文章点击、布局与直接提问。",
        "createdAt": "2026-11-20T00:00:00.000Z",
        "sections": [["title": "历史连接器1", "connectorId": "ui-historical-1", "items": [["title": "本期来源文章", "itemIds": ["ui-source-1"]]]]],
        "connectors": (1...5).map { index -> [String: Any] in
            ["id": "ui-historical-\(index)", "name": "历史连接器\(index)", "iconUrl": NSNull(), "deleted": index == 5]
        },
        "body": ["paragraphs": [["segments": [["type": "text", "text": """
        ## 央行下调存款准备金率与市场影响

        这是完全离线的测试正文。它通过真实页面呈现，验证正文排版、小标题铃铛与底部提问框。

        更多信息见 [来源](https://example.invalid/article)。

        ## 技术进展与后续观察

        继续阅读本期内容，然后通过底部输入框发起提问。界面测试不会连接真实服务器。
        """]]]]]
    ]
}
#endif
