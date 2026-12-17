import SwiftUI

// MARK: - 频道列表
//
// 顶部分类切换：我的频道 / 已订阅 / 发现。
// 可写性一律看 owner：订阅卡只读，「发现更多」只用「订阅」一个动作。
// enabled 行上直接切换、失败回滚；运行状态只轮询可见行。

private struct PendingChannelToggle {
    let channel: Channel
    let enabled: Bool
    let missing: [Connector]
}

struct ChannelListView: View {
    @AppTypography private var typography

    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @State private var category = ChannelCategory.mine
    @State private var path = NavigationPath()
    @State private var showsCreateSheet = false
    @State private var pendingUnsubscribe: Channel?
    @State private var pendingToggle: PendingChannelToggle?
    @State private var connectorTarget: Connector?

    /// 同一个 NavigationStack 里有两种目的地，用枚举区分，避免同类型 item 互相覆盖。
    enum Route: Hashable {
        case edit(Channel)
        case subscribed(Channel)
    }

    var body: some View {
        NavigationStack(path: $path) {
            content(env.channels)
            .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
            .navigationTitle("")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    MainPageHeading(title: L10n.string("tab.channels", locale: locale))
                        .accessibilityIdentifier("main-heading-channels")
                        .fixedSize(horizontal: true, vertical: false)
                }
                .sharedBackgroundVisibility(.hidden)
                ToolbarItem(placement: .topBarTrailing) {
                    if env.session.capabilities.channelLimit == nil ||
                        env.channels.myChannels.count < (env.session.capabilities.channelLimit ?? 0) {
                        Button {
                            showsCreateSheet = true
                        } label: {
                            Image(systemName: "plus")
                                .font(.system(size: 18, weight: .regular))
                                .foregroundStyle(Palette.ink)
                        }
                        .accessibilityLabel(Text(L10n.string("channel.create.accessibility", locale: locale)))
                        .accessibilityIdentifier("channel-create-button")
                    }
                }
            }
            // 必须挂在 NavigationStack 内部，否则点击无反应。
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .edit(let channel):
                    ChannelEditView(
                        channel: channel,
                        editor: env.makeChannelEditor(channel: channel),
                        onSaved: { updated in
                            env.channels.replace(updated)
                        }
                    )
                case .subscribed(let channel):
                    SubscribedChannelDetail(
                        channel: channel,
                        onUpdated: { updated in
                            // 详情页自己持有最新快照；这里只同步列表。
                            env.channels.replace(updated)
                        },
                        onForked: { created in
                            env.channels.replace(created)
                            // fork 会取消原订阅：原频道的日报同样立即不可见。
                            env.feed.forgetChannel(channel.id)
                            // 先退出只读页，再进入新频道的编辑页，避免两页叠在一起。
                            path = NavigationPath()
                            path.append(Route.edit(created))
                        },
                        onUnsubscribed: {
                            // 服务端立即对所有读取路径隐藏该频道，本地日报流同步清掉。
                            env.feed.forgetChannel(channel.id)
                            path = NavigationPath()
                        }
                    )
                }
            }
            .navigationDestination(isPresented: $showsCreateSheet) {
                ChannelCreateSheet(
                    store: env.channels,
                    isPresented: $showsCreateSheet,
                    onCreated: { channel in
                        env.channels.replace(channel)
                    }
                )
            }
        }
        .task {
            await env.channels.load()
            await env.connectorStore.load()
        }
        .onDisappear {
            env.channels.stopPolling()
        }
        .alert(L10n.string("subscribed.unsubscribe.confirm.title", locale: locale), isPresented: Binding(
            get: { pendingUnsubscribe != nil },
            set: { if !$0 { pendingUnsubscribe = nil } }
        )) {
            Button(L10n.string("subscribed.unsubscribe", locale: locale), role: .destructive) {
                if let channel = pendingUnsubscribe {
                    pendingUnsubscribe = nil
                    Task {
                        if await env.channels.unsubscribe(channel.id) {
                            env.channelColors.forget(channel.id)
                            env.feed.forgetChannel(channel.id)
                        }
                    }
                }
            }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { pendingUnsubscribe = nil }
        } message: {
            Text(L10n.string("subscribed.unsubscribe.confirm.message", locale: locale))
        }
        .alert(
            L10n.string("connector.unconfigured.title", locale: locale),
            isPresented: Binding(get: { pendingToggle != nil }, set: { if !$0 { pendingToggle = nil } })
        ) {
            Button(L10n.string("connector.action.goConnect", locale: locale)) {
                let pending = pendingToggle
                pendingToggle = nil
                connectorTarget = pending?.missing.first
            }
            Button(L10n.string("connector.action.continue", locale: locale)) {
                let pending = pendingToggle
                pendingToggle = nil
                guard let pending else { return }
                Task {
                    let changed = await env.channels.setEnabled(pending.enabled, for: pending.channel.id)
                    if !changed { await env.connectorStore.load() }
                }
            }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { pendingToggle = nil }
        } message: {
            let names = pendingToggle?.missing.map(\.name).joined(separator: "、") ?? ""
            Text(L10n.format("connector.unconfigured.message", locale: locale, names))
        }
        .sheet(item: $connectorTarget, onDismiss: { Task { await env.connectorStore.load() } }) { connector in
            NavigationStack {
                ConnectorDetailView(connectorID: connector.id, connectorName: connector.name, onClose: { connectorTarget = nil })
            }
        }
    }

    private func content(_ store: ChannelStore) -> some View {
        VStack(spacing: 12) {
            Picker(L10n.string("tab.channels", locale: locale), selection: $category) {
                ForEach(ChannelCategory.allCases) { option in
                    Text(L10n.string(option.labelKey, locale: locale))
                        .tag(option)
                        .accessibilityIdentifier("channels-category-\(option.rawValue)")
                }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("channels-category-picker")
            .padding(.horizontal, Space.xl)
            .padding(.top, Space.s)
            list(store)
        }
        .onChange(of: category) { _, value in
            // Disappearing rows remove themselves from the visible polling set.
            if value == .discover { Task { await store.loadDiscoverable() } }
        }
    }

    private func list(_ store: ChannelStore) -> some View {
        List {
            if category == .discover {
                discoverRows(store)
            } else if store.isLoading && channels(in: store).isEmpty {
                LoadingLine(text: L10n.string("common.loading", locale: locale))
                    .listRowBackground(Color.clear)
            } else if let error = store.error {
                InlineNotice(text: L10n.string(error.messageKey, locale: locale), detail: error.detailText, kind: .error)
                    .listRowBackground(Color.clear)
                Button(L10n.string("common.retry", locale: locale)) { Task { await store.load() } }
                    .listRowBackground(Color.clear)
                channelRows(store)
            } else if channels(in: store).isEmpty {
                Text(L10n.string("channel.category.empty", locale: locale))
                    .font(typography.body(15)).foregroundStyle(Palette.inkSecondary)
                    .listRowBackground(Color.clear)
            } else {
                channelRows(store)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .refreshable {
            if category == .discover { await store.loadDiscoverable() }
            else { await store.load() }
        }
        .accessibilityIdentifier("channel-list")
    }

    private func channels(in store: ChannelStore) -> [Channel] {
        store.mineChannels
    }

    @ViewBuilder
    private func channelRows(_ store: ChannelStore) -> some View {
        ForEach(channels(in: store)) { channel in
            Group {
                if channel.canEdit {
                    ChannelCard(
                        channel: channel, run: store.latestRun(for: channel.id),
                        isPending: store.pendingChannelIDs.contains(channel.id),
                        colorIndex: env.channelColors.displayIndex(for: channel),
                        surface: Theme.surface(for: env.appearance.style, mode: env.appearance.mode),
                        stroke: Theme.cardStroke(for: env.appearance.style),
                        onToggle: { enabled in
                            let missing = env.connectorStore.unconfiguredConnectors(for: channel.collectorSkillIDs)
                            if missing.isEmpty {
                                Task {
                                    let changed = await store.setEnabled(enabled, for: channel.id)
                                    if !changed { await env.connectorStore.load() }
                                }
                            } else {
                                pendingToggle = PendingChannelToggle(channel: channel, enabled: enabled, missing: missing)
                            }
                        },
                        onOpen: { path.append(Route.edit(channel)) }
                    )
                } else {
                    SubscribedChannelCard(
                        channel: channel, run: store.latestRun(for: channel.id),
                        colorIndex: env.channelColors.displayIndex(for: channel),
                        surface: Theme.surface(for: env.appearance.style, mode: env.appearance.mode),
                        stroke: Theme.cardStroke(for: env.appearance.style),
                        isPending: store.pendingChannelIDs.contains(channel.id),
                        onUnsubscribe: { pendingUnsubscribe = channel },
                        onOpen: { path.append(Route.subscribed(channel)) }
                    )
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 6, leading: Space.xl, bottom: 6, trailing: Space.xl))
            .onAppear { track(channel, store: store) }
            .onDisappear { untrack(channel, store: store) }
        }
    }

    @ViewBuilder
    private func discoverRows(_ store: ChannelStore) -> some View {
        if let error = store.discoverError {
            InlineNotice(text: L10n.string(error.messageKey, locale: locale), detail: error.detailText, kind: .error)
                .listRowBackground(Color.clear)
            Button(L10n.string("common.retry", locale: locale)) { Task { await store.loadDiscoverable() } }
                .accessibilityIdentifier("channel-discover-retry")
                .listRowBackground(Color.clear)
        }
        if store.isDiscovering && store.discoverableChannels.isEmpty {
            LoadingLine(text: L10n.string("common.loading", locale: locale))
                .listRowBackground(Color.clear)
        } else if store.discoverableChannels.isEmpty {
            Text(L10n.string("channel.discover.empty", locale: locale))
                .font(typography.body(15)).foregroundStyle(Palette.inkSecondary)
                .listRowBackground(Color.clear)
        } else {
            ForEach(store.discoverableChannels) { channel in
                DiscoverableChannelRow(
                    channel: channel,
                    colorIndex: ChannelTint.fallbackIndex(for: channel.id),
                    isPending: store.pendingChannelIDs.contains(channel.id),
                    surface: Theme.surface(for: env.appearance.style, mode: env.appearance.mode),
                    stroke: Theme.cardStroke(for: env.appearance.style),
                    onSubscribe: {
                        Task {
                            let index = ChannelTint.fallbackIndex(for: channel.id)
                            if let subscribed = await store.subscribe(channel.id, colorIndex: index) {
                                env.channelColors.setColorIndex(index, for: subscribed.id)
                            }
                        }
                    },
                    onOpen: { path.append(Route.subscribed(channel)) }
                )
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 6, leading: Space.xl, bottom: 6, trailing: Space.xl))
            }
        }
    }

    private func track(_ channel: Channel, store: ChannelStore) {
        store.updateVisibleChannels(store.visibleChannelIDs.union([channel.id]))
        store.startPolling()
    }

    private func untrack(_ channel: Channel, store: ChannelStore) {
        var visible = store.visibleChannelIDs
        visible.remove(channel.id)
        store.updateVisibleChannels(visible)
        if visible.isEmpty {
            store.stopPolling()
        }
    }
}

// MARK: - 我的频道卡

struct ChannelCard: View {
    let channel: Channel
    let run: Run?
    let isPending: Bool
    var colorIndex: Int?
    var surface: Color = Palette.surface
    var stroke: Color = Palette.line
    var onToggle: (Bool) -> Void
    var onOpen: () -> Void = {}

    var body: some View {
        MineChannelCard(channel: channel, run: run, colorIndex: colorIndex, surface: surface, stroke: stroke,
                        isPending: isPending, actionKey: channel.enabled ? "channel.action.disable" : "channel.action.enable",
                        onAction: { onToggle(!channel.enabled) }, onOpen: onOpen)
            .accessibilityIdentifier("channel-card-\(channel.id)")
    }
}

struct SubscribedChannelCard: View {
    let channel: Channel
    let run: Run?
    var colorIndex: Int?
    var surface: Color = Palette.surface
    var stroke: Color = Palette.line
    var isPending: Bool = false
    var onUnsubscribe: () -> Void = {}
    var onOpen: () -> Void = {}

    var body: some View {
        MineChannelCard(channel: channel, run: run, colorIndex: colorIndex, surface: surface, stroke: stroke,
                        isPending: isPending, actionKey: "subscribed.unsubscribe",
                        onAction: onUnsubscribe, onOpen: onOpen)
            .accessibilityIdentifier("subscribed-card-\(channel.id)")
    }
}

/// Navigation and footer actions are siblings, never nested Buttons in a List row.
private struct MineChannelCard: View {
    let channel: Channel
    let run: Run?
    var colorIndex: Int?
    let surface: Color
    let stroke: Color
    let isPending: Bool
    let actionKey: String
    let onAction: () -> Void
    let onOpen: () -> Void
    @Environment(\.appLocale) private var locale
    @Environment(AppEnvironment.self) private var env
    @AppTypography private var typography
    @State private var connectTarget: Connector?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 7) {
                    ChannelCardHeading(channel: channel, colorIndex: colorIndex)
                    if !channel.prompt.isEmpty {
                        Text(channel.prompt)
                            .font(typography.body(14)).foregroundStyle(Palette.inkSecondary)
                            .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("channel-open-\(channel.id)")
            HStack(spacing: 12) {
                ChannelCardMetadata(channel: channel, run: run, identifierPrefix: "channel")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onAction) {
                    Group {
                        if isPending { ProgressView().controlSize(.small) }
                        else { Text(L10n.string(actionKey, locale: locale)).font(typography.label(12)) }
                    }
                    .fixedSize(horizontal: true, vertical: true)
                    .foregroundStyle(Palette.canvas)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(env.appearance.accent))
                }
                .buttonStyle(.plain)
                .disabled(isPending)
                .accessibilityIdentifier(channel.canEdit ? "channel-toggle-\(channel.id)" : "channel-unsubscribe-\(channel.id)")
            }
            if channel.canEdit,
               let missing = env.connectorStore.unconfiguredConnectors(for: channel.collectorSkillIDs).first {
                InlineNotice(
                    text: L10n.string("connector.notConnected", locale: locale),
                    detail: missing.name,
                    kind: .warning
                )
                Button(L10n.string("connector.action.goConnect", locale: locale)) {
                    connectTarget = missing
                }
                .buttonStyle(.pressable)
                .font(typography.heading(12))
                .accessibilityIdentifier("channel-card-go-connect-\(channel.id)")
            }
            if let run, run.state == .failed,
               let reason = run.missedReason?.rawValue,
               !reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                InlineNotice(text: reason, kind: .error)
                    .accessibilityIdentifier("channel-run-failure-\(channel.id)")
                if channel.canEdit, ChannelConnectorFailureMatcher.isCredentialFailure(reason),
                   let target = ChannelConnectorFailureMatcher.connector(
                       for: reason,
                       channel: channel,
                       connectors: env.connectorStore.connectors
                   ) {
                    Button(L10n.string("connector.action.goConnect", locale: locale)) {
                        connectTarget = target
                    }
                    .buttonStyle(.pressable)
                    .font(typography.heading(12))
                    .accessibilityIdentifier("channel-run-go-connect-\(channel.id)")
                }
            }
        }
        .padding(.horizontal, 15).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: Radius.medium).fill(surface))
        .overlay { RoundedRectangle(cornerRadius: Radius.medium).strokeBorder(stroke, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .sheet(item: $connectTarget, onDismiss: { Task { await env.connectorStore.load() } }) { connector in
            NavigationStack {
                ConnectorDetailView(connectorID: connector.id, connectorName: connector.name, onClose: { connectTarget = nil })
            }
        }
    }
}

// MARK: - 运行失败到连接器的匹配

enum ChannelConnectorFailureMatcher {
    static func isCredentialFailure(_ reason: String) -> Bool {
        let normalized = reason.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return false }
        let markers = [
            "尚未连接",
            "凭据无法解密",
            "采集权限或版本已改变",
            "not connected",
            "credential cannot be decrypted",
            "failed to decrypt credential",
            "collection permission or version changed",
            "collector permission or version changed",
            "collector permission or version has changed"
        ]
        return markers.contains { normalized.contains($0) }
    }

    static func connector(for reason: String, channel: Channel, connectors: [Connector]) -> Connector? {
        let trimmed = reason.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var seen = Set<String>()
        let candidates = channel.collectorSkillIDs.compactMap { id -> Connector? in
            guard seen.insert(id).inserted else { return nil }
            return connectors.first { $0.id == id }
        }
        if let byName = candidates.first(where: { !$0.name.isEmpty && trimmed.localizedCaseInsensitiveContains($0.name) }) {
            return byName
        }
        if let byID = candidates.first(where: { !$0.id.isEmpty && trimmed.localizedCaseInsensitiveContains($0.id) }) {
            return byID
        }
        if let byKey = candidates.first(where: { connector in
            connector.keys.contains { key in !key.key.isEmpty && trimmed.localizedCaseInsensitiveContains(key.key) }
        }) {
            return byKey
        }
        return candidates.first
    }
}

// MARK: - 可订阅行

struct DiscoverableChannelRow: View {
    @AppTypography private var typography

    let channel: Channel
    var colorIndex: Int?
    let isPending: Bool
    var surface: Color = Palette.surface
    var stroke: Color = Palette.line
    var onSubscribe: () -> Void
    var onOpen: () -> Void = {}

    @Environment(\.appLocale) private var locale
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onOpen) {
                VStack(alignment: .leading, spacing: 7) {
                    ChannelCardHeading(channel: channel, colorIndex: colorIndex, showsColor: false)
                    if !channel.prompt.isEmpty {
                        Text(channel.prompt)
                            .font(typography.body(14))
                            .foregroundStyle(Palette.inkSecondary)
                            .lineLimit(2)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("discover-open-\(channel.id)")
            HStack(spacing: 12) {
                ChannelCardMetadata(channel: channel, run: nil, identifierPrefix: "discover")
                    .frame(maxWidth: .infinity, alignment: .leading)
                Button(action: onSubscribe) {
                    if isPending {
                        ProgressView().controlSize(.small)
                    } else {
                        Text(L10n.string("channel.subscribe.action", locale: locale))
                            .font(typography.label(12))
                            .fixedSize(horizontal: true, vertical: true)
                            .foregroundStyle(Palette.canvas)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Capsule().fill(env.appearance.accent))
                    }
                }
                .buttonStyle(.pressable)
                .disabled(isPending)
                .accessibilityIdentifier("channel-subscribe-\(channel.id)")
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(.horizontal, 15)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: Radius.medium).fill(surface))
        .overlay { RoundedRectangle(cornerRadius: Radius.medium).strokeBorder(stroke, lineWidth: 1) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("discover-row-\(channel.id)")
    }

}

/// Badges yield a second line before a long title is squeezed into a narrow column.
private struct ChannelCardHeading: View {
    let channel: Channel
    var colorIndex: Int?
    var showsColor = true
    @AppTypography private var typography

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if showsColor {
                ChannelDot(channelID: channel.id, diameter: 7, colorIndex: colorIndex)
                    .accessibilityIdentifier("channel-color-dot-\(channel.id)")
            }
            Text(channel.name)
                .font(typography.heading(16)).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
    private var badges: some View {
        HStack(spacing: 5) {
            if channel.isSubscription { ChannelBadge(textKey: "channel.kind.subscribed") }
            if channel.kind.isFollow { ChannelBadge(textKey: "channel.kind.follow") }
        }
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) {
                title.fixedSize(horizontal: true, vertical: false)
                badges
                Spacer(minLength: 0)
            }
            VStack(alignment: .leading, spacing: 5) {
                title
                if channel.isSubscription || channel.kind.isFollow { badges.padding(.leading, showsColor ? 15 : 0) }
            }
        }
    }
}

/// Source icons and schedule share the same row when space permits, stack only when needed.
private struct ChannelCardMetadata: View {
    let channel: Channel
    let run: Run?
    let identifierPrefix: String
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    private var icons: some View {
        ConnectorIconStack(items: channel.connectorDisplayItems)
            .accessibilityIdentifier("\(identifierPrefix)-connectors-\(channel.id)")
    }
    @ViewBuilder private var schedule: some View {
        if let text = ScheduleDisplay.summary(channel.schedule, locale: locale) {
            Text(text).font(typography.label(11))
                .foregroundStyle(Palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("\(identifierPrefix)-schedule-\(channel.id)")
        }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            if channel.canEdit && !channel.enabled {
                StatusChip(style: .neutral, text: L10n.string("channel.state.disabled", locale: locale))
            } else if let status = RunStatusChip.make(run: run, locale: locale) { status }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 7) { icons; schedule.fixedSize(horizontal: true, vertical: false) }
                VStack(alignment: .leading, spacing: 5) { icons; schedule }
            }
        }
    }
}

// MARK: - 小徽标

struct ChannelBadge: View {
    @AppTypography private var typography

    let textKey: String
    @Environment(\.appLocale) private var locale

    var body: some View {
        Text(L10n.string(textKey, locale: locale))
            .font(typography.condensed(9.5, weight: .semibold))
            .foregroundStyle(Palette.inkTertiary)
            .padding(.horizontal, 4)
            .padding(.vertical, 1.5)
            .overlay {
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Palette.lineStrong, lineWidth: 1)
            }
    }
}

// MARK: - 运行状态 chip
//
// 我的频道与订阅频道共用同一套三分法。

enum RunStatusChip {
    static func make(run: Run?, locale: Locale) -> StatusChip? {
        guard let run else { return nil }
        switch run.state {
        case .queued, .collecting, .writing:
            return StatusChip(style: .running, text: L10n.string("channel.state.running", locale: locale))
        case .missed:
            // No-news/no-material outcomes are internal run history, not reader-facing alerts.
            return nil
        case .failed:
            return StatusChip(style: .failed, text: L10n.string("channel.state.failed", locale: locale))
        case .published, .cancelled:
            return nil
        }
    }
}

// MARK: - 时间表描述

enum ScheduleDisplay {
    static func summary(_ schedule: Schedule, locale: Locale) -> String? {
        let active = schedule.activeWeekdays
        guard !active.isEmpty else { return nil }

        let times = schedule.allTimes
        let timeText = times.count == 1 ? times[0] : times.joined(separator: " / ")
        let allWeekdays = active.count == Schedule.weekdays.count

        if allWeekdays {
            return L10n.format("schedule.everyDay", locale: locale, timeText)
        }
        let names = active.map { $0.key.prefix(1).uppercased() + $0.key.dropFirst() }
        return "\(names.joined(separator: " ")) \(timeText)"
    }
}
