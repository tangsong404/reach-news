import SwiftUI
import UIKit

/// The original animation owns geometry, timing, alpha and transparent margins.
/// Only these eight explicitly named color properties are overridden at runtime.
enum AskOctopusTheme {
    static let bodyKeypaths = [
        "Octopus.Right Hang Tentacle.Fill.Color",
        "Octopus.Left Arm.Fill.Color",
        "Octopus.Head.Head Fill.Color",
        "Octopus.Left Bottom Tentacle.Fill.Color",
        "Octopus.Far Right Tentacle.Fill.Color"
    ]
    static let faceKeypaths = [
        "Octopus.Face.Eye L.Eye Fill.Color",
        "Octopus.Face.Eye R.Eye Fill.Color",
        "Octopus.Face.Mouth.Mouth Stroke.Color"
    ]

    struct RGBA: Equatable {
        let red: Double
        let green: Double
        let blue: Double
        let alpha: Double

        var relativeLuminance: Double {
            func linear(_ value: Double) -> Double {
                value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
        }
        func contrast(with other: RGBA) -> Double {
            let lhs = relativeLuminance
            let rhs = other.relativeLuminance
            return (max(lhs, rhs) + 0.05) / (min(lhs, rhs) + 0.05)
        }
    }
    struct Palette: Equatable {
        let body: RGBA
        let face: RGBA
    }

    static func palette(accent: UIColor, traits: UITraitCollection) -> Palette {
        let resolved = accent.resolvedColor(with: traits)
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 1
        if !resolved.getRed(&red, green: &green, blue: &blue, alpha: &alpha) {
            var white: CGFloat = 0
            resolved.getWhite(&white, alpha: &alpha)
            red = white; green = white; blue = white
        }
        // The supplied JSON has alpha 1 at all eight color properties and separate
        // opacity/geometry tracks. Do not tint those tracks or flatten the artwork.
        let body = RGBA(red: Double(red), green: Double(green), blue: Double(blue), alpha: 1)
        let black = RGBA(red: 0, green: 0, blue: 0, alpha: 1)
        let white = RGBA(red: 1, green: 1, blue: 1, alpha: 1)
        let face = body.contrast(with: black) >= body.contrast(with: white) ? black : white
        return Palette(body: body, face: face)
    }
}
