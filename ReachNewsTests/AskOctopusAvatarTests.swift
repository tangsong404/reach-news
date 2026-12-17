import XCTest
import SwiftUI
import UIKit
import CryptoKit
@testable import ReachNews

@MainActor
final class AskOctopusAvatarTests: XCTestCase {
    func testOriginalUserAnimationIsBundledWithoutChangingGeometryOrTiming() throws {
        let bundle = Bundle(for: AppEnvironment.self)
        let url = try XCTUnwrap(bundle.url(forResource: "reach-octopus", withExtension: "json", subdirectory: "Animations"))
        let data = try Data(contentsOf: url)
        XCTAssertEqual(data.count, 47_245)
        XCTAssertEqual(SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined(),
                       "5a3281d212be2353f748be3d65141924e82106404f1b8612181094b0b69144fd")
        let json = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(json["w"] as? Int, 512)
        XCTAssertEqual(json["h"] as? Int, 512)
        XCTAssertEqual(json["fr"] as? Int, 30)
        XCTAssertEqual(json["ip"] as? Int, 0)
        XCTAssertEqual(json["op"] as? Int, 90)
        XCTAssertEqual((json["assets"] as? [Any])?.count, 0)
        let layers = try XCTUnwrap(json["layers"] as? [[String: Any]])
        XCTAssertEqual(layers.count, 1)
        XCTAssertEqual(layers[0]["nm"] as? String, "Octopus")
        var paths: Set<String> = []
        func collect(_ shapes: [[String: Any]], prefix: [String]) {
            for shape in shapes {
                let next = prefix + [shape["nm"] as? String ?? ""]
                if ["fl", "st"].contains(shape["ty"] as? String ?? "") { paths.insert((next + ["Color"]).joined(separator: ".")) }
                collect(shape["it"] as? [[String: Any]] ?? [], prefix: next)
            }
        }
        collect(layers[0]["shapes"] as? [[String: Any]] ?? [], prefix: ["Octopus"])
        XCTAssertEqual(paths, Set(AskOctopusTheme.bodyKeypaths + AskOctopusTheme.faceKeypaths))
        XCTAssertEqual(AskOctopusTheme.bodyKeypaths.count, 5)
        XCTAssertEqual(AskOctopusTheme.faceKeypaths.count, 3)
        XCTAssertFalse(paths.contains { $0.contains("*") })
    }

    func testAllActualThemeAccentsKeepEyesAndMouthHighContrastInBothModes() {
        for tint in ThemeTint.allCases {
            for style in [UIUserInterfaceStyle.light, .dark] {
                let traits = UITraitCollection(userInterfaceStyle: style)
                let actual = UIColor(tint.color).resolvedColor(with: traits)
                let palette = AskOctopusTheme.palette(accent: UIColor(tint.color), traits: traits)
                var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
                XCTAssertTrue(actual.getRed(&red, green: &green, blue: &blue, alpha: &alpha))
                XCTAssertEqual(palette.body.red, Double(red), accuracy: 0.0001)
                XCTAssertEqual(palette.body.green, Double(green), accuracy: 0.0001)
                XCTAssertEqual(palette.body.blue, Double(blue), accuracy: 0.0001)
                XCTAssertEqual(palette.body.alpha, 1)
                XCTAssertGreaterThanOrEqual(palette.face.contrast(with: palette.body), 4.5,
                                            "Eyes and mouth must remain visible for \(tint.rawValue) / \(style.rawValue)")
            }
        }
    }

    func testDynamicInkSelectsWhiteFaceOnDarkBodyAndBlackFaceOnLightBody() {
        let light = AskOctopusTheme.palette(accent: UIColor(ThemeTint.ink.color), traits: UITraitCollection(userInterfaceStyle: .light))
        let dark = AskOctopusTheme.palette(accent: UIColor(ThemeTint.ink.color), traits: UITraitCollection(userInterfaceStyle: .dark))
        XCTAssertEqual(light.face.red, 1)
        XCTAssertEqual(dark.face.red, 0)
        XCTAssertNotEqual(light.body, dark.body)
    }
}
