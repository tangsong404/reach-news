import XCTest
import SwiftUI
import UIKit
@testable import ReachNews

@MainActor
final class AskUIPolishTests: XCTestCase {
    func testSelectionThemeUpdatesDoNotReplaceUnicodeTextOrSelection() {
        let view = UITextView()
        let text = "中文 🐙 quoted selection"
        SelectableMessageText.apply(to: view, text: text, ink: UIColor(Palette.ink), accent: UIColor(ThemeTint.azure.color))
        let selected = NSRange(location: 3, length: 2)
        view.selectedRange = selected
        for style in [UIUserInterfaceStyle.light, .dark] {
            let trait = UITraitCollection(userInterfaceStyle: style)
            for tint in ThemeTint.allCases {
                let ink = UIColor(Palette.ink).resolvedColor(with: trait)
                let accent = UIColor(tint.color).resolvedColor(with: trait)
                SelectableMessageText.apply(to: view, text: text, ink: ink, accent: accent)
                XCTAssertEqual(view.text, text)
                XCTAssertEqual(view.selectedRange, selected)
                XCTAssertEqual(view.textColor, ink)
                XCTAssertEqual(view.tintColor, accent)
                XCTAssertEqual(view.backgroundColor, .clear)
            }
        }
    }

    func testKeyboardObserverExcludesOnlyDeclaredControlBoundsAndRefreshesThem() {
        let observer = KeyboardDismissObserver.ObserverView()
        observer.excludedFrames = [CGRect(x: 100, y: 60, width: 120, height: 52)]
        XCTAssertTrue(observer.excludes(CGPoint(x: 120, y: 80)))
        XCTAssertTrue(observer.excludes(CGPoint(x: 200, y: 80)))
        XCTAssertFalse(observer.excludes(CGPoint(x: 20, y: 80)), "Transparent remainder of the row remains background")
        observer.excludedFrames = [CGRect(x: 200, y: 60, width: 120, height: 52)]
        XCTAssertFalse(observer.excludes(CGPoint(x: 120, y: 80)))
        XCTAssertTrue(observer.excludes(CGPoint(x: 220, y: 80)))
        observer.excludedFrames = []
        XCTAssertFalse(observer.excludes(CGPoint(x: 220, y: 80)))
    }

    func testAgentActiveStatusDoesNotConfuseBusyApprovalOrTerminalWithTyping() {
        func state(_ phase: String) -> AskAgentState {
            AskAgentState(agentId: "a", conversationId: "c", epoch: "a:1", revision: 1, phase: phase,
                          queueCount: 0, activeExecutionId: "e", waitingRequestId: nil, runningActivity: nil)
        }
        for phase in ["queued", "running", "tool_running", "cancelling"] {
            let status = AskLiveStatus.active(agentState: state(phase))
            XCTAssertEqual(status?.executionID, "e")
            XCTAssertEqual(status?.key, phase == "queued" ? "ask.private.queued" : "ask.chat.working")
            XCTAssertEqual(status?.isTerminal, false)
        }
        for phase in ["waiting_approval", "idle", "completed", "error", "restricted", "cancelled"] {
            XCTAssertNil(AskLiveStatus.active(agentState: state(phase)), phase)
        }
        XCTAssertTrue(state("waiting_approval").busy, "Busy alone is not a typing predicate")
    }
}
