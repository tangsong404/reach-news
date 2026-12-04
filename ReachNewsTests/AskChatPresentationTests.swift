import XCTest
@testable import ReachNews

final class AskChatPresentationTests: XCTestCase {
    func testMessageWithoutMarkerIsOneBlock() {
        let text = "第一段。\n\n第二段，含[链接](https://example.invalid)。\n\n第三段。"
        XCTAssertEqual(AskMessageBlocks.parts(text), [text])
    }

    func testMarkerSplitsIntoOneThoughtPerBlock() {
        let text = "第一点。<message_break/>第二点，含[链接](https://example.invalid)。<message_break/>第三点。"
        XCTAssertEqual(AskMessageBlocks.parts(text), ["第一点。", "第二点，含[链接](https://example.invalid)。", "第三点。"])
    }

    func testCodeFencesAndListsAreNotSplit() {
        let text = "说明。\n\n```swift\nlet one = 1\n\nlet two = 2\n```\n\n结束。"
        XCTAssertEqual(AskMessageBlocks.parts(text), [text])
        let list = "1. 第一项\n\n   同一项第二段\n\n2. 第二项"
        XCTAssertEqual(AskMessageBlocks.parts(list), [list])
    }

    func testEmptySegmentsAroundMarkersAreDropped() {
        XCTAssertEqual(AskMessageBlocks.parts("<message_break/>只有这一段<message_break/>"), ["只有这一段"])
        XCTAssertEqual(AskMessageBlocks.parts(""), [])
        XCTAssertEqual(AskMessageBlocks.parts("   \n  "), [])
    }

    func testLongPlainParagraphIsNotSplit() {
        let sentence = String(repeating: "内容", count: 65) + "。"
        let text = String(repeating: sentence, count: 6)
        XCTAssertEqual(AskMessageBlocks.parts(text), [text])
    }

    func testToolStatusUsesKnownSemanticCopyWithoutRawTitles() {
        XCTAssertEqual(AskActivityPresentation.key(for: "get_brief"), "ask.chat.readingBrief")
        XCTAssertEqual(AskActivityPresentation.key(for: "read_item"), "ask.chat.readingSource")
        XCTAssertEqual(AskActivityPresentation.key(for: "propose_action"), "ask.chat.preparingProposal")
        XCTAssertEqual(AskActivityPresentation.key(for: "web_search"), "ask.private.searchUnavailable")
        XCTAssertEqual(AskActivityPresentation.key(for: "unknown /private/secret"), "ask.chat.working")
    }
}
