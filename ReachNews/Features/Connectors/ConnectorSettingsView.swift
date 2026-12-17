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
                                ConnectorDestinationView(connector: connector)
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

// MARK: - 连接器详情

/// 只有一个待填写键时直接展示凭据输入；需要逐键管理时进入详情。
struct ConnectorDestinationView: View {
    let connector: Connector
    var onClose: (() -> Void)? = nil

    var body: some View {
        if let key = connector.singleUnconfiguredKey {
            ConnectorCredentialEditorView(connectorID: connector.id, key: key)
        } else {
            ConnectorDetailView(connectorID: connector.id, connectorName: connector.name, onClose: onClose)
        }
    }
}

struct ConnectorDetailView: View {
    let connectorID: String
    let connectorName: String
    var onClose: (() -> Void)? = nil

    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @AppTypography private var typography
    @State private var editingKey: ConnectorKey?
    @State private var pendingUnbind: ConnectorKey?
    @State private var leftUnavailable = false

    var body: some View {
        let store = env.connectorStore
        let detail = store.detail?.id == connectorID ? store.detail : nil
        let entryBlocked = store.detailError?.blocksConnectorEntry == true
            || store.saveError?.blocksConnectorEntry == true
            || store.unbindError?.blocksConnectorEntry == true
        Group {
            if store.isLoadingDetail && detail == nil {
                LoadingLine(text: L10n.string("common.loading", locale: locale))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let detail {
                if let error = store.detailError ?? store.unbindError {
                    InlineNotice(text: error.detailText ?? L10n.string(error.messageKey, locale: locale), kind: .error)
                        .padding(.horizontal, Space.l)
                        .padding(.top, Space.s)
                }
                if detail.keys.isEmpty {
                    Text(L10n.string("connector.noKeys", locale: locale))
                        .font(typography.body(15))
                        .foregroundStyle(Palette.inkSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(detail.keys) { key in
                            keyRow(key, entryBlocked: entryBlocked)
                                .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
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
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.string("common.done", locale: locale)) { onClose() }
                }
            }
        }
        .task(id: connectorID) {
            store.clearSaveError()
            store.clearUnbindError()
            store.clearDetailError()
            await store.loadDetail(id: connectorID)
        }
        .onChange(of: store.detailError) { _, error in
            if let error, error.isConnectorUnavailable { leaveUnavailable() }
        }
        .refreshable { await store.loadDetail(id: connectorID) }
        .sheet(item: $editingKey) { key in
            NavigationStack {
                ConnectorCredentialEditorView(connectorID: connectorID, key: key)
            }
        }
        .alert(
            L10n.string("connector.disconnect.confirm.title", locale: locale),
            isPresented: Binding(get: { pendingUnbind != nil }, set: { if !$0 { pendingUnbind = nil } })
        ) {
            Button(L10n.string("connector.action.disconnect", locale: locale), role: .destructive) {
                guard let key = pendingUnbind else { return }
                pendingUnbind = nil
                Task { _ = await store.unbindCredential(connectorID: connectorID, key: key.key) }
            }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { pendingUnbind = nil }
        } message: {
            Text(L10n.string("connector.disconnect.confirm.message", locale: locale))
        }
        .accessibilityIdentifier("connector-detail-\(connectorID)")
    }

    private func leaveUnavailable() {
        guard !leftUnavailable else { return }
        leftUnavailable = true
        if let onClose { onClose() } else { dismiss() }
    }

    private func keyRow(_ key: ConnectorKey, entryBlocked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(key.displayName)
                    .font(typography.body(15))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Text(L10n.string(key.configured ? "connector.connected" : "connector.notConnected", locale: locale))
                    .font(typography.footnote)
                    .foregroundStyle(key.configured ? Palette.inkSecondary : Palette.failedForeground)
            }
            HStack(spacing: 12) {
                if key.configured {
                    Button(L10n.string("connector.action.update", locale: locale)) {
                        env.connectorStore.clearSaveError()
                        editingKey = key
                    }
                        .disabled(entryBlocked)
                        .accessibilityIdentifier("connector-key-update-\(key.key)")
                    Button(L10n.string("connector.action.disconnect", locale: locale), role: .destructive) {
                        env.connectorStore.clearUnbindError()
                        pendingUnbind = key
                    }
                        .disabled(entryBlocked)
                        .accessibilityIdentifier("connector-key-disconnect-\(key.key)")
                } else {
                    Button(L10n.string("connector.action.connect", locale: locale)) {
                        env.connectorStore.clearSaveError()
                        editingKey = key
                    }
                        .disabled(entryBlocked)
                        .accessibilityIdentifier("connector-key-connect-\(key.key)")
                }
            }
            .font(typography.body(13))
            .buttonStyle(.borderless)
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier("connector-key-\(key.key)")
    }
}

// MARK: - 凭据输入（只写）

struct ConnectorCredentialEditorView: View {
    let connectorID: String
    let key: ConnectorKey

    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography
    @State private var value = ""
    @State private var showsConnected = false
    @FocusState private var focused: Bool

    private var canSave: Bool {
        !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !env.connectorStore.isSaving
            && env.connectorStore.saveError?.blocksConnectorEntry != true
    }

    var body: some View {
        let store = env.connectorStore
        ScrollView {
            VStack(alignment: .leading, spacing: Space.s) {
                if let error = store.saveError {
                    InlineNotice(
                        text: error.detailText ?? L10n.string(error.messageKey, locale: locale),
                        kind: .error
                    )
                    .accessibilityIdentifier("connector-editor-error")
                }
                Text(key.displayName)
                    .font(typography.label(11))
                    .tracking(1)
                    .foregroundStyle(Palette.inkTertiary)
                FieldBox {
                    SecureField("", text: $value)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .textContentType(.oneTimeCode)
                        .focused($focused)
                        .accessibilityIdentifier("connector-credential-value")
                }
            }
            .padding(.horizontal, Space.l)
            .padding(.top, Space.l)
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .navigationTitle(L10n.string("connector.credential.title", locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(L10n.string("common.cancel", locale: locale)) { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    focused = false
                    Task {
                        if await store.saveCredential(connectorID: connectorID, key: key.key, value: value) {
                            value = ""
                            showsConnected = true
                        }
                    }
                } label: {
                    if store.isSaving { ProgressView().controlSize(.small) }
                    else { Text(L10n.string("common.save", locale: locale)) }
                }
                .disabled(!canSave)
                .accessibilityIdentifier("connector-credential-save")
            }
        }
        .alert(L10n.string("connector.connected", locale: locale), isPresented: $showsConnected) {
            Button(L10n.string("common.ok", locale: locale)) { dismiss() }
        }
        .onChange(of: store.saveError) { _, error in
            guard let error else { return }
            if error.isConnectorUnavailable || error.blocksConnectorEntry {
                dismiss()
            }
        }
        .accessibilityIdentifier("connector-credential-editor")
    }
}
