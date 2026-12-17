import SwiftUI

/// Server message identities determine bubbles. Layout never changes their content.
struct AskAssistantDocument: View {
    let message: AskMessage
    var usesMessageIdentity = false
    var onSelectText: (() -> Void)? = nil
    var onReply: (() -> Void)? = nil
    var onOpenURL: (URL) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                ForEach((usesMessageIdentity || message.segmentSeq != nil || message.isFinal != nil ? [message.text] : AskMessageBlocks.parts(message.text)), id: \.self) { part in
                    AskAssistantBubble {
                        MarkdownBodyView(markdown: part, onOpenURL: onOpenURL, density: .chat)
                    }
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
