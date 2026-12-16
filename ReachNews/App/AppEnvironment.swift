import SwiftUI
import Observation

// MARK: - 依赖装配
//
// 全部依赖在此创建，视图通过 @Environment 取用；Preview 与 UI 测试注入替身。

@MainActor
@Observable
final class AppEnvironment {
    let session: SessionStore
    let feed: BriefFeedStore
    let channels: ChannelStore
    let connectorStore: ConnectorStore
    let saved: SavedStore
    let settings: SettingsStore
    let channelColors: ChannelColorStore
    let preferences: PreferencesStoring
    let profile: ProfileStore
    let appearance: AppearanceStore
    /// 收藏页自己的数据源：按 ID 拉取，不依赖首页列表。
    let savedFeed: SavedFeedStore

    @ObservationIgnored private let client: APIClient
    @ObservationIgnored private var askStores: [String: AskConversationStore] = [:]
    @ObservationIgnored private var askIdentity: String?
    @ObservationIgnored private var agentStore: AskAgentStore?

    init(
        client: APIClient,
        credentials: CredentialProviding,
        preferences: PreferencesStoring,
        savedStorage: SavedBriefsStoring,
        channelColorStorage: ChannelColorStoring
    ) {
        self.client = client
        self.preferences = preferences
        self.feed = BriefFeedStore(client: client, preferences: preferences)
        self.channels = ChannelStore(client: client)
        self.connectorStore = ConnectorStore(client: client)
        self.saved = SavedStore(storage: savedStorage)
        self.settings = SettingsStore(client: client)
        self.channelColors = ChannelColorStore(storage: channelColorStorage)
        self.session = SessionStore(
            credentials: credentials,
            preferences: preferences,
            makeClient: { url in client.withBaseURL(url) }
        )
        self.profile = ProfileStore(session: session, preferences: preferences)
        self.appearance = AppearanceStore(preferences: preferences)
        self.savedFeed = SavedFeedStore(client: client)
        self.connectorStore.onUnauthorized = { [weak self] in self?.session.handleUnauthorized() }
    }

    /// 正式运行时的装配。
    static func live() -> AppEnvironment {
        let preferences = UserDefaultsPreferences()
        let credentials = KeychainCredentials()
        let baseURL = BaseURLDefaults.parse(preferences.baseURLString) ?? BaseURLDefaults.url
        let client = APIClient(baseURL: baseURL, credentials: credentials)
        return AppEnvironment(
            client: client,
            credentials: credentials,
            preferences: preferences,
            savedStorage: UserDefaultsSavedBriefs(),
            channelColorStorage: UserDefaultsChannelColors()
        )
    }

    func makeConnectorLinksStore(brief: Brief) -> BriefConnectorLinksStore {
        BriefConnectorLinksStore(brief: brief, client: client)
    }

    func makeDetailStore(brief: Brief) -> BriefDetailStore {
        BriefDetailStore(brief: brief, client: client)
    }

    func validateAskIdentity() {
        let current = client.makePrivateAskClient().identity
        guard askIdentity != current else { return }
        connectorStore.reset()
        for store in askStores.values { store.validateIdentity(); store.suspendObservation() }
        askStores.removeAll()
        agentStore?.validateIdentity(); agentStore?.suspend(); agentStore = nil
        askIdentity = current
    }

    func makeAgentStore() -> AskAgentStore {
        validateAskIdentity()
        if let agentStore { return agentStore }
        let store = AskAgentStore(api: client.makeAgentAskClient(), legacy: client.makePrivateAskClient(),
                                  stream: client.usesLiveTransport ? AskURLSessionEventStream() : nil)
        agentStore = store
        return store
    }

    func makeAskStore(briefID: String) -> AskConversationStore {
        let api = client.makePrivateAskClient()
        if askIdentity != api.identity {
            for store in askStores.values { store.validateIdentity(); store.suspendObservation() }
            askStores.removeAll()
            askIdentity = api.identity
        }
        if let store = askStores[briefID] { return store }
        let eventStream: AskEventStreaming? = client.usesLiveTransport ? AskURLSessionEventStream() : nil
        let store = AskConversationStore(briefID: briefID, api: api, stream: eventStream,
                                         onUnauthorized: { [weak self] in self?.session.handleUnauthorized() })
        askStores[briefID] = store
        return store
    }

    func makeChannelEditor(channel: Channel) -> ChannelEditor {
        ChannelEditor(channel: channel, client: client)
    }
}

// MARK: - 环境注入

private struct AppEnvironmentKey: EnvironmentKey {
    static let defaultValue: AppEnvironment? = nil
}

extension EnvironmentValues {
    var appEnvironment: AppEnvironment? {
        get { self[AppEnvironmentKey.self] }
        set { self[AppEnvironmentKey.self] = newValue }
    }
}

// MARK: - 语言

private struct AppLocaleKey: EnvironmentKey {
    static let defaultValue: Locale = .autoupdatingCurrent
}

extension EnvironmentValues {
    var appLocale: Locale {
        get { self[AppLocaleKey.self] }
        set { self[AppLocaleKey.self] = newValue }
    }
}
