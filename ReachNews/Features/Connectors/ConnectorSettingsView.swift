import SwiftUI

// MARK: - 连接器列表（设置 → 连接器）
//
// 状态属于当前登录用户。凭据值不在此层、缓存或日志中出现。

struct ConnectorListView: View {
    var onClose: (() -> Void)? = nil
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    var body: some View {
        let store = env.connectorStore
        Group {
            if store.isLoading && store.connectors.isEmpty {
                LoadingLine(text: L10n.string("common.loading", locale: locale))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.connectors.isEmpty, let error = store.error {
                MessageStateView(
                    title: L10n.string(error.messageKey, locale: locale),
                    message: error.detailText ?? (error.isOffline ? L10n.string("error.offline.detail", locale: locale) : nil),
                    kind: .error(error),
                    actionTitle: L10n.string("common.retry", locale: locale),
                    action: { Task { await store.load() } }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.connectors.isEmpty {
                MessageStateView(
                    title: L10n.string("connector.empty", locale: locale),
                    kind: .empty
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    if let error = store.error {
                        InlineNotice(text: L10n.string(error.messageKey, locale: locale), detail: error.detailText, kind: .error)
                            .listRowBackground(Color.clear)
                    }
                    ForEach(store.connectors) { connector in
                        if connector.hasKeys {
                            NavigationLink {
                                ConnectorDetailView(connectorID: connector.id, connectorName: connector.name)
                            } label: {
                                connectorRow(connector)
                            }
                            .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                            .accessibilityIdentifier("connector-row-\(connector.id)")
                        } else {
                            connectorRow(connector)
                                .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                                .accessibilityIdentifier("connector-row-\(connector.id)")
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .navigationTitle(L10n.string("connector.title", locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.string("common.done", locale: locale)) { onClose() }
                }
            }
        }
        .task { await store.load() }
        .refreshable { await store.load() }
        .accessibilityIdentifier("connector-list")
    }

    private func connectorRow(_ connector: Connector) -> some View {
        HStack(spacing: 12) {
            CollectorIconView(iconURLPath: connector.iconURLPath, origin: env.session.resolvedBaseURL)
            VStack(alignment: .leading, spacing: 3) {
                Text(connector.name)
                    .font(typography.body(15))
                    .foregroundStyle(Palette.ink)
                Text(L10n.string(connector.connected ? "connector.connected" : "connector.notConnected", locale: locale))
                    .font(typography.footnote)
                    .foregroundStyle(connector.connected ? Palette.inkSecondary : Palette.failedForeground)
            }
            Spacer(minLength: 8)
        }
        .frame(minHeight: 44)
    }
}

// MARK: - 连接器详情与凭据输入

struct ConnectorDetailView: View {
    let connectorID: String
    let connectorName: String
    var onClose: (() -> Void)? = nil

    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @AppTypography private var typography
    @State private var inputs: [String: String] = [:]
    @State private var pendingUnbind: ConnectorKey?
    @State private var leftUnavailable = false
    @State private var showsConnected = false

    var body: some View {
        let store = env.connectorStore
        let detail = store.detail?.id == connectorID ? store.detail : nil
        let entryBlocked = store.detailError?.blocksConnectorEntry == true
            || store.saveError?.blocksConnectorEntry == true
            || store.unbindError?.blocksConnectorEntry == true
        let entries = saveEntries(for: detail)
        let canSave = !entries.isEmpty && !store.isSaving && !entryBlocked

        Group {
            if store.isLoadingDetail && detail == nil {
                LoadingLine(text: L10n.string("common.loading", locale: locale))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let detail {
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if let error = store.saveError ?? store.detailError ?? store.unbindError {
                            InlineNotice(
                                text: error.detailText ?? L10n.string(error.messageKey, locale: locale),
                                kind: .error
                            )
                        }
                        if detail.keys.isEmpty {
                            Text(L10n.string("connector.noKeys", locale: locale))
                                .font(typography.body(15))
                                .foregroundStyle(Palette.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        } else {
                            ForEach(detail.keys) { key in
                                keyField(key, entryBlocked: entryBlocked, saving: store.isSaving || store.isUnbinding)
                            }
                        }
                    }
                    .padding(.horizontal, Space.l)
                    .padding(.top, Space.l)
                    .padding(.bottom, Space.xxl)
                }
                .scrollDismissesKeyboard(.interactively)
            } else if let error = store.detailError {
                MessageStateView(
                    title: L10n.string(error.messageKey, locale: locale),
                    message: error.detailText,
                    kind: .error(error),
                    actionTitle: L10n.string("common.retry", locale: locale),
                    action: { Task { await store.loadDetail(id: connectorID) } }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LoadingLine(text: L10n.string("common.loading", locale: locale))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .navigationTitle(connectorName.isEmpty ? L10n.string("connector.title", locale: locale) : connectorName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let onClose {
                ToolbarItem(placement: .topBarLeading) {
                    Button(L10n.string("common.cancel", locale: locale)) { onClose() }
                        .font(typography.body(15))
                        .foregroundStyle(Palette.inkSecondary)
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await save(entries) }
                } label: {
                    if store.isSaving { ProgressView().controlSize(.small) }
                    else {
                        Text(L10n.string("common.save", locale: locale))
                            .font(typography.heading(15))
                            .foregroundStyle(canSave ? Palette.ink : Palette.inkTertiary)
                    }
                }
                .disabled(!canSave)
                .accessibilityIdentifier("connector-credential-save")
            }
        }
        .task(id: connectorID) {
            inputs = [:]
            store.clearSaveError()
            store.clearUnbindError()
            store.clearDetailError()
            await store.loadDetail(id: connectorID)
        }
        .onChange(of: store.detailError) { _, error in
            if let error, error.isConnectorUnavailable { leaveUnavailable() }
        }
        .refreshable { await store.loadDetail(id: connectorID) }
        .alert(
            L10n.string("connector.disconnect.confirm.title", locale: locale),
            isPresented: Binding(get: { pendingUnbind != nil }, set: { if !$0 { pendingUnbind = nil } })
        ) {
            Button(L10n.string("connector.action.disconnect", locale: locale), role: .destructive) {
                guard let key = pendingUnbind else { return }
                pendingUnbind = nil
                Task {
                    if await store.unbindCredential(connectorID: connectorID, key: key.key) {
                        inputs[key.key] = ""
                    }
                }
            }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { pendingUnbind = nil }
        } message: {
            Text(L10n.string("connector.disconnect.confirm.message", locale: locale))
        }
        .alert(L10n.string("connector.connected", locale: locale), isPresented: $showsConnected) {
            Button(L10n.string("common.ok", locale: locale)) { close() }
        }
        .accessibilityIdentifier("connector-detail-\(connectorID)")
    }

    private func saveEntries(for detail: ConnectorCredentials?) -> [(ConnectorKey, String)] {
        guard let detail else { return [] }
        return detail.keys.compactMap { key in
            let value = inputs[key.key] ?? ""
            guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
            return (key, value)
        }
    }

    private func keyField(_ key: ConnectorKey, entryBlocked: Bool, saving: Bool) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            HStack(spacing: 8) {
                Text(key.displayName)
                    .font(typography.label(11))
                    .tracking(1)
                    .foregroundStyle(Palette.inkTertiary)
                Spacer(minLength: 8)
                Text(L10n.string(key.configured ? "connector.connected" : "connector.notConnected", locale: locale))
                    .font(typography.footnote)
                    .foregroundStyle(key.configured ? Palette.inkSecondary : Palette.failedForeground)
            }
            FieldBox {
                SecureField("", text: Binding(
                    get: { inputs[key.key] ?? "" },
                    set: { inputs[key.key] = $0 }
                ))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.oneTimeCode)
                .disabled(entryBlocked || saving)
                .accessibilityIdentifier("connector-credential-value-\(key.key)")
            }
            if key.configured {
                Button(L10n.string("connector.action.disconnect", locale: locale), role: .destructive) {
                    env.connectorStore.clearUnbindError()
                    pendingUnbind = key
                }
                .font(typography.body(13))
                .buttonStyle(.borderless)
                .disabled(entryBlocked || saving)
                .accessibilityIdentifier("connector-key-disconnect-\(key.key)")
            }
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("connector-key-\(key.key)")
    }

    private func save(_ entries: [(ConnectorKey, String)]) async {
        guard !entries.isEmpty else { return }
        let store = env.connectorStore
        var allSaved = true
        for (key, value) in entries {
            let ok = await store.saveCredential(connectorID: connectorID, key: key.key, value: value)
            if !ok {
                allSaved = false
                break
            }
            inputs[key.key] = ""
        }
        if allSaved { showsConnected = true }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    private func leaveUnavailable() {
        guard !leftUnavailable else { return }
        leftUnavailable = true
        close()
    }
}
