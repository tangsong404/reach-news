import PhotosUI
import SwiftUI
import UIKit

/// The composer: one capsule holding the text field and a send-only slot.
///
/// There is no stop affordance anywhere in the Ask UI (user decision,
/// round 2 — this reverses Q4's "stop + send both"). Leaving the page
/// still ends observation; `store.cancel` stays for the API, with no UI
/// call site. There is no microphone, and the plus button is not exposed
/// yet: it arrives with attachments in M8, inside this same capsule.
struct AskComposerBar: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @AppTypography private var typography

    @Bindable var store: AskConversationStore
    /// The brief reference carried in from the brief detail page. Phase 1
    /// is display-only; nil hides the chip.
    var contextRef: AskContextRef? = nil
    var onContextRemoved: () -> Void = {}
    var sourceBriefID: String? = nil

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var attachmentErrorKey: String?
    @State private var contextChipRemoved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let contextRef, !contextChipRemoved {
                AskContextChip(ref: contextRef) { contextChipRemoved = true; onContextRemoved() }
                    .padding(.horizontal, 16)
            }
            if let attachmentErrorKey {
                Text(L10n.string(attachmentErrorKey, locale: locale))
                    .font(typography.label(12))
                    .foregroundStyle(Palette.failedForeground)
                    .padding(.horizontal, 16)
            }
            if !store.draftAttachments.isEmpty {
                AskAttachmentStrip(attachments: store.draftAttachments) { attachment in
                    store.removeDraftAttachment(attachment)
                }
                .padding(.horizontal, 16)
            }
            capsule
        }
        .padding(.top, 6)
        .padding(.bottom, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-composer-region")
        .onChange(of: selectedItems) { _, items in
            guard !items.isEmpty else { return }
            selectedItems = []
            Task {
                for item in items {
                    if let data = try? await item.loadTransferable(type: Data.self) {
                        if let key = await store.addDraftAttachment(data: data) {
                            showAttachmentError(key)
                        } else {
                            attachmentErrorKey = nil
                        }
                    } else {
                        showAttachmentError("ask.attachment.decodeFailed")
                    }
                }
            }
        }
    }

    private func showAttachmentError(_ key: String) {
        attachmentErrorKey = key
        Task {
            try? await Task.sleep(for: .seconds(3))
            if attachmentErrorKey == key { attachmentErrorKey = nil }
        }
    }

    private var placeholderKey: String {
        if store.hasWork { return "ask.private.composerWorking" }
        return store.isAgentContext && (contextRef == nil || contextChipRemoved) ? "agent.composer" : "ask.private.composer"
    }

    private var capsule: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if store.attachmentsEnabled {
                plusMenu
            }
            ZStack(alignment: .topLeading) {
                if store.draft.isEmpty {
                    Text(L10n.string(placeholderKey, locale: locale))
                        .font(typography.body(16))
                        .foregroundStyle(Palette.inkTertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                AskComposerTextView(
                    text: $store.draft,
                    placeholder: L10n.string(placeholderKey, locale: locale),
                    fontSize: typography.scaledSize(16)
                )
                .accessibilityIdentifier("ask-composer-field")
            }

            slot
        }
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        // Native search-field chrome, like BriefDetailView's bottom input
        // (NativeSearchField): a system fill, no custom stroke, shadow or
        // glass. The send button keeps its accent circle.
        .background {
            Capsule()
                .fill(Color(uiColor: .systemFill))
        }
        .padding(.horizontal, 12)
    }

    /// The plus button: Photos only — no camera, no files (user decisions
    /// Q5/Q10). Hidden entirely until `capabilities.attachments` is true.
    private var plusMenu: some View {
        Menu {
            PhotosPicker(
                selection: $selectedItems,
                maxSelectionCount: max(1, store.remainingAttachmentSlots),
                matching: .images
            ) {
                Label(L10n.string("ask.attachment.photos", locale: locale), systemImage: "photo")
            }
            .disabled(store.remainingAttachmentSlots <= 0)
        } label: {
            // Plain glyph, no circle chrome: the native search field has
            // no button chrome around its icons.
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .foregroundStyle(Palette.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("ask.composer.add", locale: locale))
        .accessibilityIdentifier("ask-composer-add")
    }

    /// The slot is send-only: no stop button, no stop state. Disabled
    /// while the draft cannot be sent.
    private var slot: some View {
        Button {
            HapticManager.shared.play(.light)
            Task {
                if store.isAgentContext { await store.send(sourceBriefID: contextChipRemoved ? nil : sourceBriefID) }
                else { await store.send() }
            }
        } label: {
            Image(systemName: "arrow.up")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(
                    store.canSend ? env.appearance.accent : Theme.surface(for: env.appearance.style, mode: env.appearance.mode),
                    in: Circle()
                )
                .foregroundStyle(
                    store.canSend
                        ? env.appearance.onAccent(for: env.appearance.tint, scheme: colorScheme)
                        : Palette.inkTertiary
                )
        }
        .buttonStyle(.plain)
        .disabled(!store.canSend)
        .accessibilityLabel(L10n.string("ask.composer.send", locale: locale))
        .accessibilityIdentifier("ask-composer-send")
    }
}
