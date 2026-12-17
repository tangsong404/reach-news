import XCTest
@testable import ReachNews

final class AskScrollTests: XCTestCase {
    func testNearBottomUsesThe80ptThreshold() {
        XCTAssertTrue(AskView.isNearBottom(visibleMaxY: 920, contentHeight: 1000))
        XCTAssertTrue(AskView.isNearBottom(visibleMaxY: 921, contentHeight: 1000))
        XCTAssertFalse(AskView.isNearBottom(visibleMaxY: 919, contentHeight: 1000))
        XCTAssertFalse(AskView.isNearBottom(visibleMaxY: 500, contentHeight: 1000))
    }

    func testNearBottomWhenContentFits() {
        XCTAssertTrue(AskView.isNearBottom(visibleMaxY: 800, contentHeight: 600))
    }
}
