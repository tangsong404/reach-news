import SwiftUI
import UIKit

struct AskAgentManagementView: View {
    @Bindable var store: AskAgentStore
    var onReturnToChat: () -> Void
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @State private var ownerID = UUID()
    @State private var intent: Intent?
    @State private var name = ""
    @State private var loaded = false
    @State private var showingReadResult = false
    @State private var exporting = false
    @State private var exportTask: Task<Void, Never>?
    @State private var file: AskMarkdownFile?
    @State private var errorKey: String?
    @State private var unsupported = false

    private enum Intent: Identifiable {
        case save(String), clear(String), restore(AskContextArchiveMetadata, String)
        var id: String {
            switch self {
            case .save(let id): return "save:" + id
            case .clear(let id): return "clear:" + id
            case .restore(let item, let id): return "restore:" + item.id + id
            }
        }
        var titleKey: String {
            switch self { case .save: return "agent.save"; case .clear: return "agent.clear"; case .restore: return "agent.enterArchive" }
        }
    }
    var body: some View {
        List {
            Section {
                NavigationLink { AskPersonalPromptView(store: store) } label: {
                    Label(L10n.string("agent.editPrompt", locale: locale), systemImage: "text.alignleft")
                }.accessibilityIdentifier("agent-edit-prompt")
                Button {
                    guard let id = store.agent?.activeConversationId else { return }
                    name = ""; intent = .save(id)
                } label: { Label(L10n.string("agent.save", locale: locale), systemImage: "archivebox") }
                    .disabled(!store.canManage || store.restricted)
                    .accessibilityIdentifier("agent-save-context")
                Button(role: .destructive) {
                    guard let id = store.agent?.activeConversationId else { return }
                    intent = .clear(id)
                } label: { Label(L10n.string("agent.clear", locale: locale), systemImage: "bubble.left.and.bubble.right") }
                    .disabled(!store.canManage)
                    .accessibilityIdentifier("agent-clear-context")
            }
            .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
            if let key = errorKey ?? store.errorKey, key != "service.unsupported", showingReadResult, !store.loading {
                Text(L10n.string(key, locale: locale)).foregroundStyle(Palette.failedForeground)
                    .accessibilityIdentifier("agent-management-error")
                    .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
            }
            Section(L10n.string("agent.snapshots", locale: locale)) {
                if !loaded { ProgressView().accessibilityIdentifier("agent-archives-loading") }
                else if store.archives.isEmpty && errorKey == nil && store.errorKey == nil { Text(L10n.string("agent.noSnapshots", locale: locale)).foregroundStyle(Palette.inkSecondary) }
                ForEach(store.archives) { item in
                    HStack(spacing: 8) {
                        Button {
                            guard store.canManage, !store.restricted else { errorKey = store.restricted ? "agent.restricted" : "agent.contextBusy"; return }
                            guard item.available, let id = store.agent?.activeConversationId else { errorKey = "agent.restricted"; return }
                            intent = .restore(item, id)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(item.name.isEmpty ? item.createdAt : item.name).foregroundStyle(Palette.ink)
                                if !item.available { Text(L10n.string("agent.restricted", locale: locale)).font(.footnote).foregroundStyle(Palette.failedForeground) }
                            }.frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("agent-archive-\(item.id)")
                        Menu { archiveActions(item) } label: {
                            Image(systemName: "ellipsis").frame(width: 44, height: 44)
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel(L10n.string("agent.archiveActions", locale: locale))
                        .accessibilityIdentifier("agent-archive-menu-\(item.id)")
                    }
                    .contextMenu { archiveActions(item) }
                    .swipeActions(allowsFullSwipe: false) {
                        Button { unsupported = true } label: { Label(L10n.string("common.delete", locale: locale), systemImage: "trash") }
                            .tint(.red)
                    }
                }
                if store.hasMoreArchives {
                    Button(L10n.string("ask.loadEarlier", locale: locale)) { Task { await store.loadArchives(); if store.errorKey == "service.unsupported" { unsupported = true } } }
                }
            }
            .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .tint(env.appearance.accent)
        .navigationTitle(L10n.string("agent.manage", locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .onAppear { showingReadResult = false; errorKey = nil; store.setSceneActive(UIApplication.shared.applicationState == .active); store.setVisible(true, owner: ownerID) }
        .task {
            guard !Task.isCancelled else { return }
            store.setVisible(true, owner: ownerID)
            await reload()
        }
        .onChange(of: scenePhase) { _, phase in
            store.setSceneActive(phase == .active)
            if phase == .active { Task { await reload() } }
            else if file == nil { exportTask?.cancel() }
        }
        // A native share controller may cover this presenter. Its completion/
        // dismissal owns the finished file; only cancel unfinished reads here.
        .onDisappear { store.setVisible(false, owner: ownerID); exportTask?.cancel() }
        .onChange(of: store.agent?.id) { _, _ in exportTask?.cancel(); file?.remove(); file = nil }
        .onChange(of: store.agent?.activeConversationId) { _, _ in exportTask?.cancel(); file?.remove(); file = nil }
        .onChange(of: store.restricted) { _, restricted in if restricted { exportTask?.cancel(); file?.remove(); file = nil } }
        .sheet(item: $file, onDismiss: { file?.remove(); file = nil }) { item in
            AskMarkdownShareView(file: item) { item.remove(); if file?.id == item.id { file = nil } }
        }
        .alert(L10n.string(intent?.titleKey ?? "agent.manage", locale: locale), isPresented: Binding(get: { intent != nil }, set: { if !$0 { intent = nil } }), presenting: intent) { current in
            switch current {
            case .save(let id):
                TextField(L10n.string("agent.snapshotName", locale: locale), text: $name)
                Button(L10n.string("common.save", locale: locale)) { Task { await mutate("save", name: name, expected: id) } }
            case .clear(let id):
                Button(L10n.string("agent.archiveAndClear", locale: locale)) { Task { await mutate("archive", expected: id) } }.disabled(store.restricted)
                Button(L10n.string("agent.clearDirect", locale: locale), role: .destructive) { Task { await mutate("clear", expected: id) } }
            case .restore(let item, let id):
                Button(L10n.string("agent.enterArchive", locale: locale)) { Task { await mutate("restore", snapshotID: item.id, expected: id) } }
            }
            Button(L10n.string("common.cancel", locale: locale), role: .cancel) {}
        } message: { current in
            switch current {
            case .save: Text(L10n.string("agent.save.confirm", locale: locale))
            case .clear: Text(L10n.string("agent.clear.choiceWarning", locale: locale))
            case .restore: Text(L10n.string("agent.enterArchive.warning", locale: locale))
            }
        }
        .alert(L10n.string("service.unsupported", locale: locale), isPresented: $unsupported) { Button(L10n.string("common.done", locale: locale), role: .cancel) {} }
    }
    @ViewBuilder private func archiveActions(_ item: AskContextArchiveMetadata) -> some View {
        Button { exportTask?.cancel(); exportTask = Task { await export(item) } } label: {
            Label(L10n.string("ask.export.archive", locale: locale), systemImage: "square.and.arrow.up")
        }.disabled(exporting)
        Button(role: .destructive) { unsupported = true } label: {
            Label(L10n.string("common.delete", locale: locale), systemImage: "trash")
        }
    }
    private func reload() async {
        guard store.canObserve(owner: ownerID) else { return }
        showingReadResult = false; errorKey = nil
        await store.activate()
        guard !Task.isCancelled, store.canObserve(owner: ownerID) else { return }
        store.chat?.resumeReadOnlyObservation()
        await store.loadArchives(reset: true)
        if !Task.isCancelled, store.canObserve(owner: ownerID) { loaded = true; showingReadResult = true; if store.errorKey == "service.unsupported" { unsupported = true } }
    }
    private func mutate(_ action: String, name: String = "", snapshotID: String? = nil, expected: String) async {
        errorKey = nil
        let succeeded = await store.perform(action, name: name, snapshotID: snapshotID, expectedConversationID: expected)
        if store.errorKey == "service.unsupported" { unsupported = true }
        if succeeded {
            if action == "save" { await store.loadArchives(reset: true); if store.errorKey == "service.unsupported" { unsupported = true } }
            else { onReturnToChat() }
        }
    }
    private func export(_ item: AskContextArchiveMetadata) async {
        guard !exporting else { return }
        exporting = true; errorKey = nil
        let context = store.agent?.activeConversationId
        defer { exporting = false }
        do {
            let record = try await store.readArchiveRecord(item.id)
            try Task.checkCancellation()
            guard context == store.agent?.activeConversationId else { throw AskChatReadError.changed }
            let text = try record.markdown(title: item.name.isEmpty ? L10n.string("agent.snapshots", locale: locale) : item.name,
                                           userLabel: L10n.string("ask.quote.you", locale: locale), assistantLabel: L10n.string("ask.agent.name", locale: locale))
            try Task.checkCancellation()
            store.validateIdentity()
            guard store.canObserve(owner: ownerID), context == store.agent?.activeConversationId else { throw AskChatReadError.changed }
            file = try AskMarkdownFile(text: text)
        } catch {
            if !Task.isCancelled && !(error is CancellationError) {
                let key = askFeatureErrorKey(error)
                if key == "service.unsupported" { unsupported = true } else { errorKey = key }
            }
        }
    }
}
