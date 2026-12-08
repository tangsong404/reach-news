import XCTest
import UIKit
@testable import ReachNews

@MainActor
final class NativeSearchFieldSizingTests: XCTestCase {
    func testNativeSearchContainerAccommodatesItsIntrinsicFieldAtAccessibilitySizes() {
        let bar = UISearchBar()
        bar.searchBarStyle = .minimal
        for category in [UIContentSizeCategory.large, .accessibilityLarge, .accessibilityExtraExtraExtraLarge] {
            bar.searchTextField.font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: UITraitCollection(preferredContentSizeCategory: category))
            let height = NativeSearchField.fittingHeight(for: bar, width: 370)
            XCTAssertGreaterThanOrEqual(height, 56)
            XCTAssertGreaterThanOrEqual(height, bar.searchTextField.intrinsicContentSize.height + 16)
            XCTAssertGreaterThanOrEqual(height, (bar.searchTextField.font?.lineHeight ?? 0) + 28)
        }
    }
}
