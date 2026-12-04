import SwiftUI

struct AskAgentHomeView: View {
    @State var agentStore: AskAgentStore
    var sourceBrief: Brief? = nil
    var initialQuestion: String? = nil
    var initialRequestID: String? = nil
    var isRoot = false
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    private enum Destination: String, Identifiable, Hashable {
        case prompt, snapshots
        var id: String { rawValue }
    }
    @State private var managementDestination: Destination?
    @State private var confirmAction: String?
    @State private var archiveName = ""
    @State private var initialHandled = false

    var body: some View {
        Group {
            if let chat = agentStore.chat, chat.conversation != nil, agentStore.available && !agentStore.restricted {
                AskView(brief: sourceBrief, store: chat, initialQuestion: initialHandled ? nil : initialQuestion, initialRequestID: initialRequestID,
                        agentState: agentStore.state, isRootAgent: isRoot, onInitialQuestionHandled: { initialHandled = true })
                    .id(chat.conversation?.id ?? agentStore.agent?.activeConversationId)
            } else {
                VStack(spacing: 16) {
                    AskAgentAvatar(size: 64)
                    if agentStore.loading { ProgressView() }
                    else {
                        Text(L10n.string(agentStore.restricted ? "agent.restricted" : agentStore.errorKey ?? "agent.unavailable", locale: locale))
                            .multilineTextAlignment(.center)
                        Button(L10n.string("common.retry", locale: locale)) { Task { await agentStore.activate() } }
                        if agentStore.restricted {
                            Button(L10n.string("agent.clear", locale: locale)) { confirmAction = "clear" }
                                .disabled(!agentStore.canManage)
                        }
                    }
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button(L10n.string("agent.personalPrompt", locale: locale)) { managementDestination = .prompt }
                    Button(L10n.string("agent.snapshots", locale: locale)) { managementDestination = .snapshots }
                    Divider()
                    Button(L10n.string("agent.save", locale: locale)) { confirmAction = "save" }
                        .disabled(!agentStore.canManage || agentStore.restricted)
                    Button(L10n.string("agent.archive", locale: locale)) { confirmAction = "archive" }
                        .disabled(!agentStore.canManage || agentStore.restricted)
                    Button(L10n.string("agent.clear", locale: locale), role: .destructive) { confirmAction = "clear" }
                        .disabled(!agentStore.canManage)
                } label: { Image(systemName: "ellipsis.circle") }
                .disabled(!agentStore.available)
                .accessibilityLabel(L10n.string("agent.manage", locale: locale))
                .accessibilityIdentifier("agent-manage")
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if let key = agentStore.errorKey, agentStore.available {
                Text(L10n.string(key, locale: locale)).font(.footnote).foregroundStyle(Palette.failedForeground).padding(8)
            }
        }
        .task { await agentStore.activate() }
        .onDisappear { agentStore.suspend() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await agentStore.activate() } } else { agentStore.suspend() }
        }
        .navigationDestination(item: $managementDestination) { destination in
            switch destination {
            case .prompt: AskPersonalPromptView(store: agentStore)
            case .snapshots: AskArchiveListView(store: agentStore)
            }
        }
        .alert(L10n.string(confirmAction.map { "agent." + $0 } ?? "agent.manage", locale: locale),
               isPresented: Binding(get: { confirmAction != nil }, set: { if !$0 { confirmAction = nil } }), presenting: confirmAction) { action in
            if action != "clear" { TextField(L10n.string("agent.snapshotName", locale: locale), text: $archiveName) }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) { confirmAction = nil }
            Button(L10n.string("agent.confirm", locale: locale), role: action == "clear" ? .destructive : nil) {
                let name = archiveName; archiveName = ""
                Task { await agentStore.perform(action, name: action == "clear" ? "" : name) }
            }
        } message: { action in
            Text(L10n.string("agent." + action + ".confirm", locale: locale))
        }

    }
}

private struct AskPersonalPromptView: View {
    @Bindable var store: AskAgentStore
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var prompt = ""
    @State private var version = 0
    @State private var saving = false
    @State private var errorKey: String?
    var body: some View {
        Form {
            TextEditor(text: $prompt).frame(minHeight: 200).accessibilityIdentifier("agent-personal-prompt")
            if let errorKey {
                Text(L10n.string(errorKey, locale: locale)).foregroundStyle(Palette.failedForeground)
                if errorKey == "agent.promptConflict" {
                    Button(L10n.string("agent.useCurrent", locale: locale)) {
                        prompt = store.agent?.userPrompt ?? ""; version = store.agent?.promptVersion ?? 0; self.errorKey = nil
                    }
                }
            }
        }
        .navigationTitle(L10n.string("agent.personalPrompt", locale: locale))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { Button(L10n.string("common.cancel", locale: locale)) { dismiss() } }
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.string("common.save", locale: locale)) {
                    saving = true
                    Task {
                        do { try await store.updatePrompt(prompt, expectedVersion: version); dismiss() }
                        catch { errorKey = error as? AskClientError == .server("prompt_version_conflict") ? "agent.promptConflict" : "ask.private.requestFailed" }
                        saving = false
                    }
                }.disabled(saving || version == 0 || prompt.utf16.count > 20_000)
            }
        }
        .onAppear { prompt = store.agent?.userPrompt ?? ""; version = store.agent?.promptVersion ?? 0 }
    }
}

private struct AskArchiveListView: View {
    @Bindable var store: AskAgentStore
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        List {
            ForEach(store.archives) { archive in
                NavigationLink {
                    AskArchiveDetailView(store: store, metadata: archive)
                } label: {
                    VStack(alignment: .leading) {
                        Text(archive.name.isEmpty ? archive.createdAt : archive.name)
                        if !archive.available { Text(L10n.string("agent.restricted", locale: locale)).font(.footnote) }
                    }
                }.disabled(!archive.available)
            }
            if store.hasMoreArchives { Button(L10n.string("ask.loadEarlier", locale: locale)) { Task { await store.loadArchives() } } }
        }
        .overlay { if store.archives.isEmpty { Text(L10n.string("agent.noSnapshots", locale: locale)).foregroundStyle(Palette.inkSecondary) } }
        .navigationTitle(L10n.string("agent.snapshots", locale: locale))
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(L10n.string("common.done", locale: locale)) { dismiss() } } }
        .task { await store.loadArchives(reset: true) }
    }
}

private struct AskArchiveDetailView: View {
    @Bindable var store: AskAgentStore
    let metadata: AskContextArchiveMetadata
    @Environment(\.appLocale) private var locale
    @State private var detail: AskContextArchiveDetail?
    @State private var errorKey: String?
    @State private var confirm = false
    var body: some View {
        List {
            if let detail {
                ForEach(detail.messages) { message in
                    Text(message.text).textSelection(.enabled)
                }
                ForEach(detail.artifacts) { file in Label(file.name, systemImage: "doc.text") }
            }
            if let errorKey { Text(L10n.string(errorKey, locale: locale)).foregroundStyle(Palette.failedForeground) }
        }
        .navigationTitle(metadata.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.string("agent.restore", locale: locale)) { confirm = true }
                    .disabled(detail == nil || !store.canManage || store.restricted)
            }
        }
        .task {
            do { detail = try await store.archiveDetail(metadata.id) }
            catch { errorKey = "agent.restricted" }
        }
        .alert(L10n.string("agent.restore", locale: locale), isPresented: $confirm) {
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) {}
            Button(L10n.string("agent.confirm", locale: locale)) { Task { await store.perform("restore", snapshotID: metadata.id) } }
        } message: { Text(L10n.string("agent.restore.confirm", locale: locale)) }
    }
}
