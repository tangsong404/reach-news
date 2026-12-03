import SwiftUI

/// Replace this rendering component when the user supplies the final animation.
/// Decorative identity only: its animation never asserts that a model is executing.
struct AskAgentAvatar: View {
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var visible = false

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24,
                                paused: !visible || reduceMotion || scenePhase != .active)) { context in
            let animated = visible && !reduceMotion && scenePhase == .active
            let wave = animated ? sin(context.date.timeIntervalSinceReferenceDate * 1.6) : 0
            ZStack {
                Circle()
                    .fill(LinearGradient(colors: [.cyan.opacity(0.65), .indigo.opacity(0.8)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))
                    .scaleEffect(0.94 + wave * 0.025)
                HStack(spacing: 6) {
                    Capsule().frame(width: 3, height: 6)
                    Capsule().frame(width: 3, height: 6)
                }
                .foregroundStyle(colorScheme == .dark ? Color.white : Color.white.opacity(0.95))
                .offset(y: CGFloat(wave * 0.7))
            }
            .frame(width: 32, height: 32)
        }
        .frame(width: 32, height: 32)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("ask.agent.avatar", locale: locale))
        .accessibilityIdentifier("ask-agent-avatar")
    }
}
