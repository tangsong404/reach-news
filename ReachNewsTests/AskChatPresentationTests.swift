import XCTest
@testable import ReachNews

final class AskChatPresentationTests: XCTestCase {
    func testNaturalParagraphsBecomeSeparateBubblesWithoutChangingSource() {
        let text = "第一段。\n\n第二段，含[链接](https://example.invalid)。\n\n第三段。"
        let parts = AskBubbleSplitter.parts(text)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts.joined(separator: "\n\n"), text)
    }
    func testFenceAndBlankLinesRemainInsideOneCodeBubble() {
        let text = "说明。\n\n```swift\nlet one = 1\n\nlet two = 2\n```\n\n结束。"
        let parts = AskBubbleSplitter.parts(text)
        XCTAssertEqual(parts.count, 3)
        XCTAssertEqual(parts[1], "```swift\nlet one = 1\n\nlet two = 2\n```")
    }
    func testListContinuationAndIndentedCodeRetainMarkdownStructure() {
        let list = "1. 第一项\n\n   同一项第二段\n\n2. 第二项"
        XCTAssertEqual(AskBubbleSplitter.parts(list), [list])
        let code = "    first line\n    second line"
        XCTAssertEqual(AskBubbleSplitter.parts(code), [code])
    }
    func testLongPlainParagraphSplitsOnlyAtSentenceBoundaries() {
        let sentence = String(repeating: "内容", count: 65) + "。"
        let parts = AskBubbleSplitter.parts(String(repeating: sentence, count: 6))
        XCTAssertGreaterThan(parts.count, 1)
        XCTAssertEqual(parts.joined(), String(repeating: sentence, count: 6))
        XCTAssertTrue(parts.allSatisfy { $0.hasSuffix("。") })
    }
    func testReferenceDefinitionsAreNotSeparatedFromTheirLink() {
        let text = "[来源][one]\n\n[one]: https://example.invalid"
        XCTAssertEqual(AskBubbleSplitter.parts(text), [text])
    }
    func testToolStatusUsesKnownSemanticCopyWithoutRawTitles() {
        XCTAssertEqual(AskActivityPresentation.key(for: "get_brief"), "ask.chat.readingBrief")
        XCTAssertEqual(AskActivityPresentation.key(for: "read_item"), "ask.chat.readingSource")
        XCTAssertEqual(AskActivityPresentation.key(for: "propose_action"), "ask.chat.preparingProposal")
        XCTAssertEqual(AskActivityPresentation.key(for: "web_search"), "ask.private.searchUnavailable")
        XCTAssertEqual(AskActivityPresentation.key(for: "unknown /private/secret"), "ask.chat.working")
    }
}
