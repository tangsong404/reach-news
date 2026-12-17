import SwiftUI

struct AskConversationSearchView: View {
    @Bindable var store: AskAgentStore
    var onSelect: (String, String) -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var record: AskPublicChatRecord?
    @State private var conversationID: String?
    @State private var loading = false
    @State private var errorKey: String?

    private var results: [AskExportMessage] {
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !term.isEmpty else { return [] }
        return (record?.messages ?? []).filter {
            $0.text.range(of: term, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
        }
    }
    var body: some View {
        NavigationStack {
            List {
                Group {
                if loading { ProgressView() }
                if let errorKey {
                    Text(L10n.string(errorKey, locale: locale)).foregroundStyle(Palette.failedForeground)
                    Button(L10n.string("common.retry", locale: locale)) { Task { await load() } }
                }
                ForEach(results) { message in
                    Button {
                        guard let conversationID, conversationID == store.agent?.activeConversationId else { errorKey = "agent.contextChanged"; return }
                        onSelect(message.id, conversationID)
                        dismiss()
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(L10n.string(message.role == "user" ? "ask.quote.you" : "ask.agent.name", locale: locale))
                                .font(.caption).foregroundStyle(Palette.inkSecondary)
                            Text(message.text).lineLimit(3).foregroundStyle(Palette.ink)
                        }
                    }
                    .accessibilityIdentifier("ask-search-hit-\(message.id)")
                }
                }
                .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
            }
            .scrollContentBackground(.hidden)
            .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
            .tint(env.appearance.accent)
            .searchable(text: $query, prompt: L10n.string("ask.search.placeholder", locale: locale))
            .navigationTitle(L10n.string("ask.search.title", locale: locale))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L10n.string("common.done", locale: locale)) { dismiss() } } }
            .overlay {
                if !loading && errorKey == nil && results.isEmpty {
                    Text(L10n.string(query.isEmpty ? "ask.search.start" : "ask.search.empty", locale: locale)).foregroundStyle(Palette.inkSecondary).allowsHitTesting(false)
                }
            }
        }
        .task { await load() }
        .onChange(of: store.agent?.activeConversationId) { _, id in
            if let conversationID, conversationID != id { record = nil; errorKey = "agent.contextChanged" }
        }
    }
    private func load() async {
        guard !loading else { return }
        loading = true; errorKey = nil; record = nil
        let current = store.agent?.activeConversationId
        defer { loading = false }
        do {
            let loaded = try await store.readCurrentRecord(stable: false)
            try Task.checkCancellation()
            guard current == store.agent?.activeConversationId else { throw AskChatReadError.changed }
            conversationID = current; record = loaded
        } catch {
            if !Task.isCancelled && !(error is CancellationError) { errorKey = askFeatureErrorKey(error) }
        }
    }
}

func askFeatureErrorKey(_ error: Error) -> String {
    if let error = error as? AskChatReadError { return error.key }
    switch error as? AskClientError {
    case .server("method_not_allowed"), .server("not_implemented"), .unavailable: return "service.unsupported"
    case .server("source_access_revoked"), .inaccessible: return "agent.restricted"
    case .server("context_busy"): return "agent.contextBusy"
    case .server("context_changed"): return "agent.contextChanged"
    case .protocolMismatch: return "ask.export.incomplete"
    default: return (error as? AskClientError)?.messageKey ?? "ask.private.requestFailed"
    }
}
