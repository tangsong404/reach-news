import SwiftUI
import Lottie

/// User-supplied artwork, not a synthesized replacement or model-work indicator.
struct AskAgentAvatar: View {
    @Environment(AppEnvironment.self) private var env
    @Environment(\.appLocale) private var locale
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @State private var visible = false

    /// Display size. The header uses 44; the empty state uses 80.
    var size: CGFloat = 44
    /// Accessibility identifier. The empty state passes its own id so the two
    /// octopus images never share one.
    var identifier: String = "ask-agent-avatar"

    var body: some View {
        AskOctopusAnimation(
            accent: UIColor(env.appearance.accent),
            colorScheme: colorScheme,
            active: visible && scenePhase == .active,
            reduceMotion: reduceMotion
        )
        .frame(width: size, height: size)
        .onAppear { visible = true }
        .onDisappear { visible = false }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L10n.string("ask.agent.avatar", locale: locale))
        .accessibilityIdentifier(identifier)
    }
}

private struct AskOctopusAnimation: UIViewRepresentable {
    let accent: UIColor
    let colorScheme: ColorScheme
    let active: Bool
    let reduceMotion: Bool

    func makeUIView(context: Context) -> AskOctopusAnimationContainer {
        AskOctopusAnimationContainer()
    }
    func updateUIView(_ view: AskOctopusAnimationContainer, context: Context) {
        view.configure(accent: accent, colorScheme: colorScheme, active: active, reduceMotion: reduceMotion)
    }
    static func dismantleUIView(_ view: AskOctopusAnimationContainer, coordinator: ()) {
        view.suspend()
    }
}

/// UIKit window lifecycle is an additional safeguard when navigation detaches the
/// toolbar before SwiftUI's onDisappear is delivered.
private final class AskOctopusAnimationContainer: UIView {
    private let animationView: LottieAnimationView
    private var accent: UIColor = .label
    private var explicitStyle: UIUserInterfaceStyle = .light
    private var requestedActive = false
    private var reduceMotion = true
    private var appliedPalette: AskOctopusTheme.Palette?

    override init(frame: CGRect) {
        // Folder resource preserves the explicit Animations path in the app bundle.
        let animation = LottieAnimation.named("reach-octopus", bundle: .main, subdirectory: "Animations")
        animationView = LottieAnimationView(
            animation: animation,
            configuration: LottieConfiguration(renderingEngine: .mainThread)
        )
        super.init(frame: frame)
        backgroundColor = .clear
        isAccessibilityElement = false
        isUserInteractionEnabled = false
        animationView.isAccessibilityElement = false
        animationView.isUserInteractionEnabled = false
        animationView.backgroundColor = .clear
        animationView.contentMode = .scaleAspectFit
        animationView.clipsToBounds = false
        animationView.loopMode = .loop
        animationView.animationSpeed = 1
        animationView.backgroundBehavior = .pause
        animationView.windowBackgroundBehavior = .pause
        animationView.currentFrame = 0
        addSubview(animationView)
        animationView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            animationView.leadingAnchor.constraint(equalTo: leadingAnchor),
            animationView.trailingAnchor.constraint(equalTo: trailingAnchor),
            animationView.topAnchor.constraint(equalTo: topAnchor),
            animationView.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }
    required init?(coder: NSCoder) { nil }

    func configure(accent: UIColor, colorScheme: ColorScheme, active: Bool, reduceMotion: Bool) {
        self.accent = accent
        explicitStyle = colorScheme == .dark ? .dark : .light
        requestedActive = active
        self.reduceMotion = reduceMotion
        applyTheme()
        updatePlayback()
    }
    override func didMoveToWindow() {
        super.didMoveToWindow()
        updatePlayback()
    }
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        applyTheme()
    }
    func suspend() {
        requestedActive = false
        animationView.pause()
    }

    private func applyTheme() {
        let traits = UITraitCollection(traitsFrom: [traitCollection, UITraitCollection(userInterfaceStyle: explicitStyle)])
        let palette = AskOctopusTheme.palette(accent: accent, traits: traits)
        guard palette != appliedPalette else { return }
        appliedPalette = palette
        func provider(_ color: AskOctopusTheme.RGBA) -> ColorValueProvider {
            ColorValueProvider(LottieColor(r: color.red, g: color.green, b: color.blue, a: color.alpha))
        }
        for keypath in AskOctopusTheme.bodyKeypaths {
            animationView.setValueProvider(provider(palette.body), keypath: AnimationKeypath(keypath: keypath))
        }
        for keypath in AskOctopusTheme.faceKeypaths {
            animationView.setValueProvider(provider(palette.face), keypath: AnimationKeypath(keypath: keypath))
        }
        // Refresh color providers even when Reduce Motion holds frame zero.
        animationView.forceDisplayUpdate()
    }
    private func updatePlayback() {
        if reduceMotion {
            animationView.pause()
            animationView.currentFrame = 0
        } else if requestedActive && window != nil {
            if !animationView.isAnimationPlaying { animationView.play() }
        } else {
            animationView.pause()
        }
    }
}
