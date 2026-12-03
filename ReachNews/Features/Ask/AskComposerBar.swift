import PhotosUI
import SwiftUI

/// The composer: one capsule holding the text field and a single slot that
/// is either send or stop.
///
/// Slot table (user decision Q4): when the execution is running and the
/// user starts typing, the slot becomes send — and stop stays available on
/// the status line. When running with an empty draft, the slot itself is
/// stop. Otherwise the slot is send (disabled while the draft cannot be
/// sent). There is no microphone, and the plus button is not exposed yet:
/// it arrives with attachments in M8, inside this same capsule.
struct AskComposerBar: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.colorScheme) private var colorScheme
    @AppTypography private var typography

    @Bindable var store: AskConversationStore
    /// The brief reference carried in from the brief detail page. Phase 1
    /// is display-only; nil hides the chip.
    var contextRef: AskContextRef? = nil

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var attachmentErrorKey: String?
    @State private var contextChipRemoved = false

    private var draftIsEmpty: Bool {
        store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let contextRef, !contextChipRemoved {
                AskContextChip(ref: contextRef) { contextChipRemoved = true }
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
        .padding(.bottom, 8)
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

    private var capsule: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if store.attachmentsEnabled {
                plusMenu
            }
            ZStack(alignment: .topLeading) {
                if store.draft.isEmpty {
                    Text(L10n.string(store.hasWork ? "ask.private.composerWorking" : "ask.private.composer", locale: locale))
                        .font(typography.body(16))
                        .foregroundStyle(Palette.inkTertiary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 10)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                AskComposerTextView(
                    text: $store.draft,
                    placeholder: L10n.string(store.hasWork ? "ask.private.composerWorking" : "ask.private.composer", locale: locale),
                    fontSize: typography.scaledSize(16)
                )
                .accessibilityIdentifier("ask-composer-field")
            }

            slot
        }
        .padding(.leading, 6)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background {
            Capsule()
                .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                .overlay(
                    Capsule()
                        .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.08), radius: 12, y: 4)
        }
        .glassEffect(.regular, in: Capsule())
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
            Image(systemName: "plus")
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 36, height: 36)
                .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: Circle())
                .overlay(Circle().stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5))
                .foregroundStyle(Palette.ink)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(L10n.string("ask.composer.add", locale: locale))
        .accessibilityIdentifier("ask-composer-add")
    }

    @ViewBuilder
    private var slot: some View {
        if let running = store.running, draftIsEmpty {
            Button {
                HapticManager.shared.play(.light)
                Task { await store.cancel(running) }
            } label: {
                Image(systemName: "stop.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 36, height: 36)
                    .background(Theme.surface(for: env.appearance.style, mode: env.appearance.mode), in: Circle())
                    .overlay(Circle().stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5))
                    .foregroundStyle(Palette.ink)
            }
            .buttonStyle(.plain)
            .disabled(store.cancellingIDs.contains(running.id) || running.cancelRequestedAt != nil)
            .accessibilityLabel(L10n.string("ask.private.stop", locale: locale))
            .accessibilityIdentifier("ask-stop")
        } else {
            Button {
                HapticManager.shared.play(.light)
                Task { await store.send() }
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(width: 36, height: 36)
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
}
