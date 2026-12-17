import SwiftUI

/// Pure chrome shared by public assistant text and the transient typing status.
/// It owns neither message identity nor actions and never stretches its fill.
struct AskAssistantBubble<Content: View>: View {
    @Environment(AppEnvironment.self) private var env
    private let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        content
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
