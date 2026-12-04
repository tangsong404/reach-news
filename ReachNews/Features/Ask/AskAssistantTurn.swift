import SwiftUI

/// One assistant message, rendered as one bubble per thought.
/// (User decision Q1: bubble boundaries come from the server structure —
/// AskMessageBlocks splits only on the separator marker, never by paragraph.)
///
/// Each bubble is a theme surface card with a stroke, separated by a visible
/// gap. The whole document keeps one identifier per message so tests and
/// VoiceOver treat the message as a single unit.
struct AskAssistantDocument: View {
    @Environment(AppEnvironment.self) private var env

    let message: AskMessage
    var usesMessageIdentity = false
    var onOpenURL: (URL) -> Void

    var body: some View {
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
        .textSelection(.enabled)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("ask-assistant-\(message.id)")
    }
}
