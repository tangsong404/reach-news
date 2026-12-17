import SwiftUI
import UIKit

/// Native context-menu actions for one real message; never a persistent row.
struct AskReplyActions: View {
    @Environment(\.appLocale) private var locale
    let messageID: String
    let text: String
    var onSelectText: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            HapticManager.shared.play(.success)
            UIAccessibility.post(notification: .announcement, argument: L10n.string("ask.action.copied", locale: locale))
        } label: {
            Label(L10n.string("ask.action.copy", locale: locale), systemImage: "doc.on.doc")
        }
        .accessibilityIdentifier("ask-action-copy-\(messageID)")
        ShareLink(item: text) {
            Label(L10n.string("ask.action.share", locale: locale), systemImage: "square.and.arrow.up")
        }
        .accessibilityIdentifier("ask-action-share-\(messageID)")
        if let onSelectText {
            Button(action: onSelectText) { Label(L10n.string("ask.action.selectText", locale: locale), systemImage: "text.cursor") }
                .accessibilityIdentifier("ask-action-select-\(messageID)")
        }
        if let onReply {
            Button(action: onReply) { Label(L10n.string("ask.action.reply", locale: locale), systemImage: "arrowshape.turn.up.left") }
                .accessibilityIdentifier("ask-action-reply-\(messageID)")
        }
    }
}
