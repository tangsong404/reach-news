import PhotosUI
import SwiftUI
import UIKit

/// Uses the very same UISearchBar component as the brief detail question field.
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
    @Binding var quote: AskMessageQuote?
    var focusRequest: UUID? = nil

    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var attachmentErrorKey: String?
    @State private var contextChipRemoved = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if let quote {
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(quote.title).font(typography.label(12)).foregroundStyle(Palette.inkSecondary)
                        Text(quote.text).font(typography.body(13)).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    Button { self.quote = nil } label: { Image(systemName: "xmark").frame(width: 44, height: 44) }
                        .accessibilityLabel(L10n.string("ask.quote.remove", locale: locale))
                        .accessibilityIdentifier("ask-quote-remove")
                }
                .padding(.leading, 12)
                .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
                .padding(.horizontal, 16)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("ask-quote-preview")
            }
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
        HStack(spacing: 0) {
            if store.attachmentsEnabled { plusMenu }
            NativeSearchField(
                text: $store.draft,
                placeholder: L10n.string(placeholderKey, locale: locale),
                identifier: "ask-composer-field",
                sendsQuestion: true,
                focusRequest: focusRequest,
                onSubmit: sendQuestion
            )
        }
        .padding(.horizontal, Space.s)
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

    private func sendQuestion() {
        guard !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        HapticManager.shared.play(.light)
        let source = contextChipRemoved ? nil : sourceBriefID
        let reference = quote
        Task {
            await store.send(sourceBriefID: source, quoting: reference)
            if store.draft.isEmpty && quote?.id == reference?.id { quote = nil }
        }
    }
}
