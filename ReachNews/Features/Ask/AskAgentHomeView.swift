import SwiftUI
import UIKit

struct AskAgentHomeView: View {
    @State var agentStore: AskAgentStore
    var sourceBrief: Brief? = nil
    var initialQuestion: String? = nil
    var initialRequestID: String? = nil
    var isRoot = false
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dismiss) private var dismiss
    private enum Destination: String, Identifiable, Hashable {
        case management
        var id: String { rawValue }
    }
    @State private var managementDestination: Destination?
    @State private var confirmAction: String?
    @State private var archiveName = ""
    @State private var initialHandled = false
    @State private var showingActivationResult = false
    @State private var ownerID = UUID()
    @State private var visible = false
    @State private var floatingHeaderHeight: CGFloat = 60
    @State private var identityFrame: CGRect = .zero
    @State private var leadingControlsFrame: CGRect = .zero
    @State private var showsConnectorSettings = false

    var body: some View {
        ZStack {
            if let chat = agentStore.chat, chat.conversation != nil, agentStore.available && !agentStore.restricted {
                AskView(brief: sourceBrief, store: chat, initialQuestion: initialHandled ? nil : initialQuestion, initialRequestID: initialRequestID,
                        agentState: agentStore.state, isRootAgent: isRoot, onInitialQuestionHandled: { initialHandled = true },
                        agentStore: agentStore, floatingHeaderHeight: floatingHeaderHeight)
                    .id(chat.conversation?.id ?? agentStore.agent?.activeConversationId)
            } else {
                VStack(spacing: 16) {
                    AskAgentAvatar(size: 64)
                    if agentStore.loading || !showingActivationResult { ProgressView() }
                    else {
                        Text(L10n.string(agentStore.restricted ? "agent.restricted" : agentStore.errorKey ?? "agent.unavailable", locale: locale))
                            .multilineTextAlignment(.center)
                        Button(L10n.string("common.retry", locale: locale)) { Task { await activateAgent() } }
                        if agentStore.restricted {
                            Button(L10n.string("agent.clear", locale: locale)) { confirmAction = "clear" }
                                .disabled(!agentStore.canManage)
                        }
                    }
                }
                .padding(24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        // The identity is an owner-level control, not part of a context's .id.
        // A legitimate refresh can retire old chat content while a tap is down.
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                if agentStore.available && !agentStore.restricted {
                    AskIdentityButton {
                        guard agentStore.available, !agentStore.restricted else { return }
                        managementDestination = .management
                    }
                    .background(KeyboardDismissExclusionFrame(frame: $identityFrame))
                    .padding(.horizontal, 12).padding(.vertical, 4)
                    .fixedSize(horizontal: true, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { floatingHeaderHeight = $0 }
                }
                HStack(spacing: 8) {
                    HStack(spacing: 8) {
                        if !isRoot {
                            Button {
                                dismiss()
                            } label: {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Palette.ink)
                                    .frame(width: 44, height: 44)
                                    .glassEffect(.regular, in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(Text(L10n.string("ask.nav.back", locale: locale)))
                            .accessibilityIdentifier("agent-back")
                        }
                        Button {
                            showsConnectorSettings = true
                        } label: {
                            Image(systemName: "link")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Palette.ink)
                                .frame(width: 44, height: 44)
                                .glassEffect(.regular, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(Text(L10n.string("me.connectors", locale: locale)))
                        .accessibilityIdentifier("agent-open-settings")
                    }
                    .background(KeyboardDismissExclusionFrame(frame: $leadingControlsFrame))
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
            }
        }
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .dismissKeyboardOnBackgroundTap(excluding: [identityFrame, leadingControlsFrame])
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .navigationBar)
        .safeAreaInset(edge: .top, spacing: 0) {
            if let key = agentStore.errorKey, agentStore.available, showingActivationResult, !agentStore.loading {
                Text(L10n.string(key, locale: locale)).font(.footnote).foregroundStyle(Palette.failedForeground).padding(8)
            }
        }
        .task {
            guard !Task.isCancelled else { return }
            visible = true
            agentStore.setVisible(true, owner: ownerID)
            await activateAgent()
        }
        .onAppear { visible = true; agentStore.setSceneActive(UIApplication.shared.applicationState == .active); agentStore.setVisible(true, owner: ownerID) }
        .onDisappear { visible = false; showingActivationResult = false; agentStore.setVisible(false, owner: ownerID) }
        .onChange(of: scenePhase) { _, phase in
            agentStore.setSceneActive(phase == .active)
            if phase == .active && visible { Task { await activateAgent() } }
            else if phase != .active { agentStore.suspend() }
        }
        .sheet(isPresented: $showsConnectorSettings) {
            NavigationStack {
                ConnectorListView(onClose: { showsConnectorSettings = false })
            }
        }
        .navigationDestination(item: $managementDestination) { destination in
            switch destination {
            case .management: AskAgentManagementView(store: agentStore) { managementDestination = nil }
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

    private func activateAgent() async {
        guard visible, !Task.isCancelled else { return }
        showingActivationResult = false
        await agentStore.activate()
        if !Task.isCancelled {
            // A cancellation has no result to present, including no guessed
            // version/connection error when the first context is still unknown.
            showingActivationResult = agentStore.available || agentStore.errorKey != nil
        }
    }
}

struct AskPersonalPromptView: View {
    @Bindable var store: AskAgentStore
    @Environment(AppEnvironment.self) private var env
    @AppTypography private var typography
    @Environment(\.appLocale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var prompt = ""
    @State private var version = 0
    @State private var saving = false
    @State private var errorKey: String?
    var body: some View {
        Form {
            Group {
            TextEditor(text: $prompt)
                .font(typography.body(16))
                .foregroundStyle(Palette.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 200)
                .accessibilityIdentifier("agent-personal-prompt")
            if let errorKey, errorKey != "service.unsupported" {
                Text(L10n.string(errorKey, locale: locale)).foregroundStyle(Palette.failedForeground)
                if errorKey == "agent.promptConflict" {
                    Button(L10n.string("agent.useCurrent", locale: locale)) {
                        prompt = store.agent?.userPrompt ?? ""; version = store.agent?.promptVersion ?? 0; self.errorKey = nil
                    }
                }
            }
            }
            .listRowBackground(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
        }
        .scrollContentBackground(.hidden)
        .background(Theme.canvas(for: env.appearance.style, mode: env.appearance.mode))
        .tint(env.appearance.accent)
        .navigationTitle(L10n.string("agent.editPrompt", locale: locale))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .alert(L10n.string("service.unsupported", locale: locale), isPresented: Binding(get: { errorKey == "service.unsupported" }, set: { if !$0 { errorKey = nil } })) {
            Button(L10n.string("common.done", locale: locale), role: .cancel) {}
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L10n.string("common.save", locale: locale)) {
                    saving = true
                    Task {
                        do { try await store.updatePrompt(prompt, expectedVersion: version); dismiss() }
                        catch {
                            if !Task.isCancelled && !(error is CancellationError) {
                                errorKey = error as? AskClientError == .server("prompt_version_conflict") ? "agent.promptConflict" : askFeatureErrorKey(error)
                            }
                        }
                        saving = false
                    }
                }.disabled(saving || version == 0 || prompt.utf16.count > 20_000)
            }
        }
        .onAppear { prompt = store.agent?.userPrompt ?? ""; version = store.agent?.promptVersion ?? 0 }
    }
}
