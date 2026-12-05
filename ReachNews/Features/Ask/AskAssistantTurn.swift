import SwiftUI

/// Server message identities determine bubbles. Layout never changes their content.
struct AskAssistantDocument: View {
    @Environment(AppEnvironment.self) private var env
    let message: AskMessage
    var usesMessageIdentity = false
    var onSelectText: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil
    var onOpenURL: (URL) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach((usesMessageIdentity || message.segmentSeq != nil || message.isFinal != nil ? [message.text] : AskMessageBlocks.parts(message.text)), id: \.self) { part in
                    MarkdownBodyView(markdown: part, onOpenURL: onOpenURL, density: .chat)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Theme.surface(for: env.appearance.style, mode: env.appearance.mode))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Theme.cardStroke(for: env.appearance.style), lineWidth: 0.5)
                        )
                }
            }
            .contentShape(Rectangle())
            .contextMenu { AskReplyActions(messageID: message.id, text: message.text, onSelectText: onSelectText, onReply: onReply) }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("ask-assistant-\(message.id)")
            Spacer(minLength: 48)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
