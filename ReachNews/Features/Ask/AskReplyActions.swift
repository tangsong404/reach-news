import SwiftUI

/// The actions under the last assistant message of a turn: copy the raw
/// Markdown, and share the text through the system sheet. No other actions —
/// the spec's 3–5s polling, regenerate and feedback are out of scope.
struct AskReplyActions: View {
    @Environment(\.appLocale) private var locale
    @AppTypography private var typography

    let messageID: String
    let text: String

    @State private var copied = false

    var body: some View {
        HStack(spacing: 0) {
            Button {
                copy()
            } label: {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 17))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.inkSecondary)
            .accessibilityLabel(L10n.string("ask.action.copy", locale: locale))
            .accessibilityIdentifier("ask-action-copy-\(messageID)")

            ShareLink(item: text) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 17))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Palette.inkSecondary)
            .accessibilityLabel(L10n.string("ask.action.share", locale: locale))
            .accessibilityIdentifier("ask-action-share-\(messageID)")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-reply-actions-\(messageID)")
    }

    private func copy() {
        UIPasteboard.general.string = text
        copied = true
        HapticManager.shared.play(.success)
        UIAccessibility.post(notification: .announcement, argument: L10n.string("ask.action.copied", locale: locale))
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            copied = false
        }
    }
}
