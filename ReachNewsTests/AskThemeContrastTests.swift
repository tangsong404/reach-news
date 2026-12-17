import SwiftUI
import XCTest
@testable import ReachNews

/// The user bubble sits on the theme accent. Its text must stay readable in
/// every tint x light/dark x style combination (6 x 2 x 2 = 24).
final class AskThemeContrastTests: XCTestCase {

    private func luminance(_ hex: UInt32) -> Double {
        func channel(_ value: UInt32) -> Double {
            let v = Double(value & 0xFF) / 255
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        let r = channel(hex >> 16)
        let g = channel(hex >> 8)
        let b = channel(hex)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }

    private func contrast(_ a: UInt32, _ b: UInt32) -> Double {
        let la = luminance(a)
        let lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    func testUserBubbleTextMeetsContrastInAll24Combinations() {
        for tint in ThemeTint.allCases {
            for scheme in [ColorScheme.light, ColorScheme.dark] {
                for style in ReaderStyle.allCases {
                    let accentHex = scheme == .dark ? tint.hex.dark : tint.hex.light
                    let canvasHex = scheme == .dark ? NeutralTokens.canvas.dark : NeutralTokens.canvas.light
                    let textHex = AppearanceStore.onAccentHex(accentHex: accentHex, canvasHex: canvasHex)
                    let ratio = contrast(textHex, accentHex)
                    XCTAssertGreaterThanOrEqual(
                        ratio, 4.5,
                        "\(tint.rawValue) \(scheme == .dark ? "dark" : "light") \(style.rawValue): 用户气泡文字对比度 \(String(format: "%.2f", ratio)) 低于 4.5"
                    )
                }
            }
        }
    }

    func testDefaultInkTintKeepsCanvasTextLikeToday() {
        XCTAssertEqual(
            AppearanceStore.onAccentHex(accentHex: ThemeTint.ink.hex.light, canvasHex: NeutralTokens.canvas.light),
            NeutralTokens.canvas.light,
            "亮色默认 tint 下用户气泡仍是近黑底 + 浅字"
        )
        XCTAssertEqual(
            AppearanceStore.onAccentHex(accentHex: ThemeTint.ink.hex.dark, canvasHex: NeutralTokens.canvas.dark),
            NeutralTokens.canvas.dark,
            "暗色默认 tint 下用户气泡仍是近白底 + 深字"
        )
    }
}
