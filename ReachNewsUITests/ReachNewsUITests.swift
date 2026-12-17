import XCTest

/// Runs the real app and native UIKit/SwiftUI controls with an explicit offline launch fixture.
/// Screenshots are device screenshots, not ImageRenderer output.
final class ReachNewsUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    private func launch(appearance: String = "light", accessibilityText: Bool = false, style: String = "editorial", layoutStress: Bool = false, askPhase: String? = nil, askAttachments: Bool = false, historyCount: Int? = nil, refreshMode: String? = nil, archiveMode: String? = nil) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-AppleLanguages", "(zh-Hans)", "-AppleLocale", "zh_CN"]
        if accessibilityText {
            app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        }
        app.launchEnvironment["UI_TEST_APPEARANCE"] = appearance
        app.launchEnvironment["UI_TEST_STYLE"] = style
        if layoutStress { app.launchEnvironment["UI_TEST_LAYOUT_STRESS"] = "1" }
        if let askPhase { app.launchEnvironment["UI_TEST_ASK_PHASE"] = askPhase }
        if askAttachments { app.launchEnvironment["UI_TEST_ASK_ATTACHMENTS"] = "1" }
        if let historyCount { app.launchEnvironment["UI_TEST_AGENT_HISTORY_COUNT"] = String(historyCount) }
        if let refreshMode { app.launchEnvironment["UI_TEST_AGENT_REFRESH_MODE"] = refreshMode }
        if let archiveMode { app.launchEnvironment["UI_TEST_AGENT_ARCHIVES"] = archiveMode }
        app.launch()
        XCTAssertTrue(element("feed-row-ui-fixture-brief", in: app).waitForExistence(timeout: 15))
        return app
    }

    private func element(_ identifier: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func screenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFeedLayoutAndActualArticleNavigation() throws {
        let app = launch()
        assertFeedLayout(in: app)
        screenshot("feed-editorial-light")

        let row = element("feed-row-ui-fixture-brief", in: app)
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10), "Tapping the actual feed row must navigate to detail")
        XCTAssertTrue(app.searchFields["brief-ask-field"].waitForExistence(timeout: 10), "Detail must expose the native ask field")
        XCTAssertEqual(app.tabBars.count, 0, "Only the three root pages show the tab bar")
        screenshot("detail-editorial-light")

        let back = app.navigationBars.buttons.element(boundBy: 0)
        XCTAssertTrue(back.isHittable)
        back.tap()
        let returnedRow = element("feed-row-ui-fixture-brief", in: app)
        XCTAssertTrue(returnedRow.waitForExistence(timeout: 10))
        returnedRow.tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10), "Navigation must still work after going back")
    }

    func testArticleTapWhileSearchKeyboardIsVisible() throws {
        let app = launch()
        let search = app.searchFields["feed-search-field"]
        XCTAssertTrue(search.waitForExistence(timeout: 10), "Feed search must be UISearchBar's native search field")
        search.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        search.typeText("离线")
        let row = element("feed-row-ui-fixture-brief", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        XCTAssertTrue(row.isHittable)
        row.tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10), "Keyboard dismissal must not consume the article tap")
        screenshot("detail-after-search-tap")
    }

    func testNativeAskFieldFocusAndDismissal() throws {
        let app = launch()
        element("feed-row-ui-fixture-brief", in: app).tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10))
        let ask = app.searchFields["brief-ask-field"]
        XCTAssertTrue(ask.waitForExistence(timeout: 5))
        ask.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        ask.typeText("后续影响是什么")
        screenshot("detail-native-ask-keyboard")

        // Tap the article title, not the input/toolbar; the background observer must dismiss only the keyboard.
        let title = app.staticTexts["离线测试日报：市场与技术动态"]
        XCTAssertTrue(title.isHittable)
        title.tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        XCTAssertTrue(element("brief-detail", in: app).exists)
        screenshot("detail-native-ask-dismissed")
    }

    func testDarkFeedAndDetailScreenshots() throws {
        let app = launch(appearance: "dark")
        assertFeedLayout(in: app)
        screenshot("feed-editorial-dark")
        element("feed-row-ui-fixture-brief", in: app).tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.searchFields["brief-ask-field"].waitForExistence(timeout: 5))
        screenshot("detail-editorial-dark")
    }

    func testGroupedSettingsNavigationAndTextSize() throws {
        let app = launch()
        app.tabBars.buttons["我的"].tap()
        XCTAssertTrue(element("me-preferences", in: app).waitForExistence(timeout: 10))
        screenshot("settings-me-light")
        element("me-plan", in: app).tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        screenshot("subscription-unavailable")
        app.alerts.buttons["完成"].tap()
        app.tabBars.buttons["频道"].tap()
        screenshot("density-channels")
        app.tabBars.buttons["我的"].tap()
        element("me-account-card", in: app).tap()
        XCTAssertTrue(element("account-detail", in: app).waitForExistence(timeout: 10))
        screenshot("settings-account-light")
        XCTAssertFalse(app.staticTexts["套餐"].exists)
        element("account-edit-password", in: app).tap()
        XCTAssertTrue(app.secureTextFields.firstMatch.waitForExistence(timeout: 10))
        screenshot("settings-password-light")
        app.buttons["取消"].firstMatch.tap()
        element("account-edit-nickname", in: app).tap()
        XCTAssertTrue(app.textFields.firstMatch.waitForExistence(timeout: 10))
        screenshot("settings-nickname-light")
        app.buttons["取消"].firstMatch.tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        element("me-preferences", in: app).tap()
        XCTAssertTrue(element("appearance-reading", in: app).waitForExistence(timeout: 10))
        screenshot("settings-appearance-light")
        let styleRow = element("preferences-style", in: app)
        XCTAssertLessThanOrEqual(styleRow.frame.height, 64, "Ordinary settings rows should use medium density, not stacked minimum heights")
        XCTAssertFalse(element("preferences-text-preview", in: app).exists)
        let slider = app.sliders["preferences-text-size-slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        slider.adjust(toNormalizedSliderPosition: 0.8)
        screenshot("settings-text-slider-larger")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        element("me-help", in: app).tap()
        XCTAssertTrue(element("help-about", in: app).waitForExistence(timeout: 10))
        screenshot("settings-help-light")
        element("help-check-updates", in: app).tap()
        XCTAssertTrue(element("update-check-page", in: app).waitForExistence(timeout: 10))
        element("update-check-button", in: app).tap()
        XCTAssertTrue(app.staticTexts["更新检查暂不可用，等待服务端接口接入。"].waitForExistence(timeout: 5))
        screenshot("updates-unavailable")
    }

    func testCollectorSkillSelection() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        element("channel-create-button", in: app).tap()
        XCTAssertTrue(element("channel-create-sheet", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(app.tabBars.count, 0, "Channel creation must not show the root tab bar")
        screenshot("channel-create-no-tabbar")
        let sources = element("channel-create-connectors", in: app)
        if !sources.isHittable { app.swipeUp() }
        sources.tap()
        let source = element("collector-picker-ui-fixture-skill", in: app)
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        screenshot("collector-sources")
        source.tap()
        element("collector-picker-done", in: app).tap()
        XCTAssertTrue(element("channel-create-enabled", in: app).exists)
        let preview = element("channel-create-connector-preview", in: app)
        XCTAssertTrue(preview.exists)
        XCTAssertEqual(preview.value as? String, "1")
        screenshot("collector-create-binding")
    }

    func testLoginBrandAndAccountHint() throws {
        let app = XCUIApplication()
        app.launchArguments += ["-ui-testing", "-ui-login", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        let brand = element("connection-brand", in: app)
        XCTAssertTrue(brand.waitForExistence(timeout: 10))
        XCTAssertEqual(brand.frame.midX, app.frame.midX, accuracy: 8)
        XCTAssertTrue(app.textFields["login-username"].exists)
        XCTAssertTrue(app.staticTexts["Username or email"].exists)
        screenshot("login-brand-centered")
    }

    func testSavedChannelNameWithoutFeedPayloadName() throws {
        let app = launch()
        app.tabBars.buttons["我的"].tap()
        element("me-saved", in: app).tap()
        XCTAssertTrue(element("saved-list", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["离线测试频道"].waitForExistence(timeout: 10))
        screenshot("saved-resolved-channel")
    }

    func testChannelCategoriesAndNoInternalStatusCopy() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        XCTAssertTrue(element("channels-category-picker", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(app.segmentedControls.buttons.count, 2)
        XCTAssertTrue(app.staticTexts["已订阅测试频道"].waitForExistence(timeout: 5))
        app.segmentedControls.buttons["发现"].tap()
        let discoverCard = element("discover-row-ui-discover-channel", in: app)
        XCTAssertTrue(discoverCard.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(discoverCard.frame.height, 96)
        XCTAssertLessThan(discoverCard.frame.height, 180)
        XCTAssertTrue(element("discover-connectors-ui-discover-channel", in: app).exists)
        XCTAssertTrue(element("discover-schedule-ui-discover-channel", in: app).exists)
        XCTAssertFalse(app.staticTexts["林川"].exists)
        XCTAssertFalse(element("discover-row-ui-fixture-channel", in: app).exists)
        screenshot("channels-discover-full-card")
        XCTAssertFalse(app.staticTexts["Bind an approved collection Skill"].exists)
        XCTAssertFalse(app.staticTexts["No brief this run"].exists)
        app.segmentedControls.buttons["我的"].tap()
        screenshot("channels-mine-category")
    }

    func testOwnChannelFooterAndImmediateMenuTogglePreserveDraft() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        let toggle = app.buttons["channel-toggle-ui-fixture-channel"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertEqual(toggle.label, "关闭")
        toggle.tap()
        XCTAssertTrue(app.buttons.matching(identifier: "channel-toggle-ui-fixture-channel").matching(NSPredicate(format: "label == %@", "启用")).firstMatch.waitForExistence(timeout: 10))
        let own = app.buttons["channel-open-ui-fixture-channel"]
        let subscribed = app.buttons["channel-open-ui-subscribed-channel"]
        XCTAssertGreaterThan(own.frame.minY, subscribed.frame.minY)
        screenshot("mine-own-disabled-bottom")
        own.tap()
        XCTAssertTrue(element("channel-edit-view", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(element("channel-edit-enabled", in: app).exists)
        let name = app.textFields["channel-edit-name"]
        name.tap()
        name.typeText(" draft")
        element("channel-edit-menu", in: app).tap()
        app.buttons["启用"].firstMatch.tap()
        XCTAssertTrue(element("channel-edit-view", in: app).exists)
        XCTAssertTrue((name.value as? String)?.contains("draft") == true)
        element("channel-edit-menu", in: app).tap()
        XCTAssertTrue(app.buttons["关闭"].waitForExistence(timeout: 10))
        screenshot("channel-edit-enable-menu")
    }

    func testChannelEditAndSubscribedSourcePreviews() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        let own = app.buttons["channel-open-ui-fixture-channel"]
        XCTAssertTrue(own.waitForExistence(timeout: 10))
        own.tap()
        XCTAssertTrue(element("channel-edit-view", in: app).waitForExistence(timeout: 10))
        let editPreview = element("channel-edit-connector-preview", in: app)
        for _ in 0..<3 {
            if editPreview.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(editPreview.exists)
        XCTAssertEqual(editPreview.value as? String, "1")
        screenshot("channel-edit-source-preview")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let subscribed = app.buttons["channel-open-ui-subscribed-channel"]
        XCTAssertTrue(subscribed.waitForExistence(timeout: 10))
        subscribed.tap()
        XCTAssertTrue(element("subscribed-channel-detail", in: app).waitForExistence(timeout: 10))
        let subscribedPreview = element("subscribed-detail-connectors", in: app)
        for _ in 0..<3 {
            if subscribedPreview.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(subscribedPreview.exists)
        XCTAssertEqual(subscribedPreview.value as? String, "1")
        XCTAssertTrue(subscribedPreview.label.contains("离线采集方法"))
        let subscribedIcons = element("subscribed-detail-connector-preview", in: app)
        XCTAssertTrue(subscribedIcons.exists)
        XCTAssertGreaterThanOrEqual(subscribedIcons.frame.minY, subscribedPreview.frame.maxY)
        XCTAssertFalse(app.buttons["保存"].exists)
        screenshot("subscribed-source-preview")
        subscribedPreview.tap()
        XCTAssertTrue(element("connector-source-list", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["离线采集方法"].exists)
        XCTAssertFalse(app.buttons["collector-picker-done"].exists)
        XCTAssertFalse(app.buttons["connector-source-ui-fixture-skill"].exists)
        screenshot("subscribed-connectors-readonly")
    }

    func testBriefHistoricalConnectorsExpandIncludingDeletedSource() throws {
        let app = launch()
        element("feed-row-ui-fixture-brief", in: app).tap()
        let sources = element("brief-connectors", in: app)
        XCTAssertTrue(sources.waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(sources.frame.width, 54, "Four overlapping 16pt icons must remain compact")
        XCTAssertGreaterThanOrEqual(sources.frame.width, 50, "The four visible icons must not collapse into an empty or single-icon layout")
        screenshot("brief-connectors-stacked")
        sources.tap()
        XCTAssertTrue(element("connector-source-list", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["历史连接器5"].exists, "Deleted historical sources must remain visible")
        XCTAssertFalse(app.staticTexts["离线采集方法"].exists, "Never infer historical sources from current channel")
        screenshot("brief-connectors-expanded")
        app.buttons["完成"].firstMatch.tap()
        XCTAssertTrue(element("brief-detail", in: app).exists)
    }

    func testBodyLinkOpensNativeInAppBrowser() throws {
        let app = launch()
        element("feed-row-ui-fixture-brief", in: app).tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10))
        let link = app.links.matching(NSPredicate(format: "label CONTAINS %@", "来源")).firstMatch
        for _ in 0..<3 {
            if link.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(element("native-in-app-browser", in: app).waitForExistence(timeout: 10))
        screenshot("body-native-browser")
    }

    func testConnectorExpandsThisBriefsLinksInNativeBrowser() throws {
        let app = launch()
        element("feed-row-ui-fixture-brief", in: app).tap()
        let sources = element("brief-connectors", in: app)
        XCTAssertTrue(sources.waitForExistence(timeout: 10))
        let date = element("brief-published-time", in: app)
        XCTAssertLessThanOrEqual(sources.frame.minY - date.frame.maxY, 2)
        sources.tap()
        let connector = app.buttons["connector-source-ui-historical-1"]
        XCTAssertTrue(connector.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(connector.frame.height, 46, "Header must not stack system row padding on top of a 44pt minimum")
        connector.tap()
        let link = app.buttons["connector-link-ui-source-1"]
        XCTAssertTrue(link.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["example.invalid"].exists)
        screenshot("connector-links-expanded")
        connector.tap()
        XCTAssertTrue(link.waitForNonExistence(timeout: 5))
        connector.tap()
        XCTAssertTrue(link.waitForExistence(timeout: 5))
        link.tap()
        XCTAssertTrue(element("native-in-app-browser", in: app).waitForExistence(timeout: 10))
        screenshot("connector-native-browser")
    }

    func testDiscoverDetailAllowsReadOnlyViewingAndToolbarSubscribe() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        app.segmentedControls.buttons["发现"].tap()
        let open = app.buttons["discover-open-ui-discover-channel"]
        XCTAssertTrue(open.waitForExistence(timeout: 10))
        open.tap()
        XCTAssertTrue(element("subscribed-channel-detail", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["channel-edit-save"].exists)
        XCTAssertFalse(element("channel-edit-menu", in: app).exists)
        XCTAssertFalse(element("subscribed-detail-menu", in: app).exists)
        let subscribe = app.buttons["channel-detail-subscribe"]
        XCTAssertTrue(subscribe.exists)
        XCTAssertTrue(app.staticTexts["Mon 08:00"].exists)
        screenshot("discover-readonly-detail")
        let connectors = app.buttons["subscribed-detail-connectors"]
        if !connectors.isHittable { app.swipeUp() }
        XCTAssertTrue(connectors.label.contains("离线采集方法"))
        let previewIcons = element("subscribed-detail-connector-preview", in: app)
        XCTAssertTrue(previewIcons.exists)
        XCTAssertGreaterThanOrEqual(previewIcons.frame.minY, connectors.frame.maxY)
        connectors.tap()
        XCTAssertTrue(element("connector-source-list", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["离线采集方法"].exists)
        XCTAssertFalse(app.buttons["connector-source-ui-fixture-skill"].exists)
        XCTAssertFalse(app.buttons["collector-picker-done"].exists)
        screenshot("discover-connectors-readonly")
        app.buttons["完成"].firstMatch.tap()
        subscribe.tap()
        XCTAssertTrue(element("subscribed-detail-menu", in: app).waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertFalse(element("discover-row-ui-discover-channel", in: app).exists)
        app.segmentedControls.buttons["我的"].tap()
        XCTAssertTrue(app.buttons["channel-unsubscribe-ui-discover-channel"].waitForExistence(timeout: 5))
    }

    func testDiscoverHidesSubscriptionAndMineConfirmsUnsubscribe() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        app.segmentedControls.buttons["发现"].tap()
        let identifier = "channel-subscribe-ui-discover-channel"
        let subscribe = element(identifier, in: app)
        XCTAssertTrue(subscribe.waitForExistence(timeout: 10))
        subscribe.tap()
        XCTAssertTrue(element("discover-row-ui-discover-channel", in: app).waitForNonExistence(timeout: 10))
        app.segmentedControls.buttons["我的"].tap()
        let unsubscribe = app.buttons["channel-unsubscribe-ui-discover-channel"]
        XCTAssertTrue(unsubscribe.waitForExistence(timeout: 10))
        unsubscribe.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.buttons["取消"].tap()
        XCTAssertTrue(unsubscribe.exists)
        screenshot("mine-unsubscribe-action")
        unsubscribe.tap()
        app.alerts.buttons["取消订阅"].tap()
        XCTAssertTrue(unsubscribe.waitForNonExistence(timeout: 10))
        app.segmentedControls.buttons["发现"].tap()
        let resubscribe = app.buttons.matching(identifier: identifier).matching(NSPredicate(format: "label == %@", "订阅")).firstMatch
        XCTAssertTrue(resubscribe.waitForExistence(timeout: 10))
        XCTAssertTrue(element("discover-row-ui-discover-channel", in: app).exists)
        app.segmentedControls.buttons["我的"].tap()
        XCTAssertFalse(app.staticTexts["发现测试频道"].exists)
    }

    func testCompactChannelMetadataUsesOneFooterRow() throws {
        let app = launch()
        app.tabBars.buttons["频道"].tap()
        app.segmentedControls.buttons["发现"].tap()
        let card = element("discover-row-ui-discover-channel", in: app)
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        let icons = element("discover-connectors-ui-discover-channel", in: app)
        let schedule = element("discover-schedule-ui-discover-channel", in: app)
        XCTAssertEqual(icons.frame.midY, schedule.frame.midY, accuracy: 5)
        XCTAssertLessThanOrEqual(icons.frame.height, 18)
        XCTAssertLessThan(card.frame.height, 140)
        screenshot("polished-discover-compact")
    }

    func testLongChannelMetadataDarkAndAccessibilityLayouts() throws {
        for largeText in [false, true] {
            let app = launch(appearance: "dark", accessibilityText: largeText, layoutStress: true)
            app.tabBars.buttons["频道"].tap()
            app.segmentedControls.buttons["发现"].tap()
            let card = element("discover-row-ui-discover-channel", in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 10))
            let action = app.buttons["channel-subscribe-ui-discover-channel"]
            XCTAssertTrue(action.isHittable)
            XCTAssertGreaterThanOrEqual(card.frame.minX, app.frame.minX)
            XCTAssertLessThanOrEqual(card.frame.maxX, app.frame.maxX + 1)
            XCTAssertLessThanOrEqual(action.frame.maxX, card.frame.maxX)
            XCTAssertGreaterThanOrEqual(action.frame.minX, card.frame.minX)
            screenshot(largeText ? "polished-discover-long-ax" : "polished-discover-long-dark")
            app.terminate()
        }
    }

    func testAccountCardHitRegions() throws {
        let app = launch()
        app.tabBars.buttons["我的"].tap()
        for point in [CGVector(dx: 0.03, dy: 0.10), CGVector(dx: 0.85, dy: 0.5), CGVector(dx: 0.5, dy: 0.90)] {
            let card = element("me-account-card", in: app)
            XCTAssertTrue(card.waitForExistence(timeout: 5))
            card.coordinate(withNormalizedOffset: point).tap()
            XCTAssertTrue(element("account-detail", in: app).waitForExistence(timeout: 10))
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    func testRootTitlesUseLeadingNavigationSpace() throws {
        let app = launch()
        let feed = element("feed-brand", in: app)
        let feedFrame = feed.frame
        XCTAssertLessThan(feedFrame.minY, 120, "Root title should use top toolbar, not a low content row")
        app.tabBars.buttons["频道"].tap()
        let channels = element("main-heading-channels", in: app)
        XCTAssertTrue(channels.waitForExistence(timeout: 5))
        XCTAssertLessThan(channels.frame.minY, 120)
        screenshot("root-channels-top")
        app.tabBars.buttons["我的"].tap()
        let me = element("main-heading-me", in: app)
        XCTAssertTrue(me.waitForExistence(timeout: 5))
        XCTAssertLessThan(me.frame.minY, 120)
        let channelsHeight = feedFrame.height
        XCTAssertEqual(me.frame.height, channelsHeight, accuracy: 4)
        screenshot("root-me-top")
    }

    func testPrivateAskDarkAccessibilityLongMessageLayout() throws {
        let app = launch(appearance: "dark", accessibilityText: true)
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        let nativeReferenceHeight = field.frame.height
        field.tap()
        field.typeText("请结合本篇日报分析长期影响，并说明现有归档资料能够支持哪些结论、哪些问题仍然没有证据。\n")
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("ask-assistant-ui-assistant-1", in: app).waitForExistence(timeout: 10))
        let composer = app.searchFields["ask-composer-field"]
        XCTAssertTrue(composer.waitForExistence(timeout: 5))
        XCTAssertGreaterThan(composer.frame.height, 0)
        XCTAssertEqual(composer.frame.height, nativeReferenceHeight, accuracy: 1, "Use the same system input as the brief page, including native Dynamic Type sizing")
        XCTAssertFalse(app.buttons["ask-composer-send"].exists)
        let header = app.buttons["agent-settings-entry"]
        XCTAssertTrue(header.exists)
        XCTAssertEqual(app.buttons.matching(identifier: "agent-settings-entry").count, 1)
        XCTAssertLessThanOrEqual(app.scrollViews.firstMatch.frame.minY, header.frame.minY + 1, "Even at large text sizes the viewport must extend behind the floating block, not begin below a reserved header row")
        XCTAssertTrue(element("ask-composer-region", in: app).exists)
        XCTAssertFalse(header.label.isEmpty)
        XCTAssertTrue(app.buttons["agent-chat-menu"].exists)
        XCTAssertFalse(app.navigationBars.staticTexts["Ask"].exists)
        screenshot("ask-avatar-dark-accessibility")
        screenshot("private-ask-dark-accessibility-long-message")
        composer.tap()
        composer.typeText("继续核对并保留不同结论")
        XCTAssertTrue((composer.value as? String)?.contains("继续核对") == true)
        XCTAssertGreaterThanOrEqual(composer.frame.minY, header.frame.maxY)
        let sourceChip = element("ask-context-chip", in: app)
        XCTAssertTrue(sourceChip.exists)
        XCTAssertLessThanOrEqual(sourceChip.frame.maxY, composer.frame.minY + 1, "The native input's Dynamic Type height must not cover its source reference")
        XCTAssertLessThanOrEqual(composer.frame.maxY, app.keyboards.firstMatch.frame.minY + 1, "The native input must remain above the keyboard")
        screenshot("private-ask-dark-accessibility-keyboard")
    }

    func testPrivateAskInlineApprovalFilesAndMultipleBubbles() throws {
        let app = launch(askPhase: "chat")
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap()
        field.typeText("分析本期\n")
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(element("ask-work-button", in: app).exists)
        XCTAssertFalse(element("ask-work-panel", in: app).exists)
        XCTAssertFalse(element("ask-composer-add", in: app).exists)
        let proposal = element("ask-question-ui-proposal", in: app)
        XCTAssertTrue(proposal.waitForExistence(timeout: 20))
        let approve = app.buttons["ask-question-option-ui-proposal-approve"]
        XCTAssertTrue(approve.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["ask-question-option-ui-proposal-reject"].exists)
        XCTAssertFalse(app.buttons["查看变更"].exists)
        XCTAssertFalse(element("ask-reply-dots", in: app).exists, "Approval waiting must not pretend the model is thinking")
        XCTAssertFalse(element("ask-assistant-ui-assistant-1", in: app).exists, "The agent must pause instead of emitting a long proposal explanation")
        screenshot("approval-v2-waiting-summary")
        screenshot("chat-inline-proposal")
        approve.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        screenshot("chat-native-approval")
        app.alerts.firstMatch.buttons["确认执行"].tap()
        XCTAssertTrue(app.staticTexts["同意"].waitForExistence(timeout: 10), "The user decision must come from the persistent backend Message")
        XCTAssertTrue(app.staticTexts["业务操作已完成"].waitForExistence(timeout: 10))
        screenshot("approval-v2-resumed-real-result")
        screenshot("chat-inline-approved")
        let file = app.buttons["ask-file-ui-artifact"]
        for _ in 0..<4 {
            if file.isHittable { break }
            app.swipeUp()
        }
        file.tap()
        XCTAssertTrue(element("ask-file-preview", in: app).waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["<html>This is plain text, not executable HTML.</html>"].exists)
        screenshot("chat-inline-file-preview")
        app.buttons["完成"].firstMatch.tap()
        let reply = element("ask-assistant-ui-assistant-1", in: app)
        for _ in 0..<5 {
            if reply.exists && reply.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(reply.exists, "One durable assistant message renders as one document, not paragraph bubbles")
        // The reply container uses .accessibilityElement(children:
        // .contain), so its own label does not carry the document text:
        // assert on the second paragraph's own text element instead,
        // which also proves it renders as its own block. Poll because
        // the post-approval message arrives on the next snapshot.
        let secondParagraph = app.staticTexts.containing(
            NSPredicate(format: "label CONTAINS %@", "这是第二段回复，独立气泡展示。")).firstMatch
        var paragraphAppeared = false
        for _ in 0..<30 {
            if secondParagraph.exists { paragraphAppeared = true; break }
            Thread.sleep(forTimeInterval: 0.5)
        }
        XCTAssertTrue(paragraphAppeared, "Assistant reply shows the second paragraph as its own block")
        screenshot("chat-assistant-multiple-bubbles")
        let composer = element("ask-composer-field", in: app)
        composer.tap()
        composer.typeText("继续补充\n")
        XCTAssertFalse(app.buttons["ask-composer-send"].exists)
        // A follow-up send starts a new execution: the animated dots
        // appear, and no stop control exists anywhere.
        XCTAssertTrue(element("ask-reply-dots", in: app).waitForExistence(timeout: 15))
        XCTAssertFalse(app.buttons["ask-execution-cancel-ui-execution-2"].exists)
        screenshot("chat-continuous-send")
    }

    func testApprovalV2RejectContinuesAgentWithoutApplyingAction() throws {
        let app = launch(askPhase: "chat")
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("先提出请求\n")
        let reject = app.buttons["ask-question-option-ui-proposal-reject"]
        XCTAssertTrue(reject.waitForExistence(timeout: 20))
        reject.tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        app.alerts.firstMatch.buttons["拒绝"].tap()
        XCTAssertTrue(app.staticTexts["已跳过此操作"].waitForExistence(timeout: 10))
        let reply = app.staticTexts["已跳过，不会创建该频道。"]
        for _ in 0..<4 {
            if reply.exists && reply.isHittable { break }
            app.swipeUp()
        }
        XCTAssertTrue(reply.waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["业务操作已完成"].exists)
        XCTAssertFalse(element("ask-reply-dots", in: app).exists)
        screenshot("approval-v2-reject-agent-continued")
    }

    func testAskLiveStatusUnderLatestUserMessageWithoutTopStatus() throws {
        let app = launch(askPhase: "waiting")
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("等待回复\n")
        let status = element("ask-live-status", in: app)
        XCTAssertTrue(status.waitForExistence(timeout: 20))
        // Running with no running activity shows the animated dots, not
        // a status text line (spec 7.4.3 fallback key is the dots' label).
        let dots = element("ask-reply-dots", in: app)
        XCTAssertTrue(dots.waitForExistence(timeout: 5))
        assertStatusBubble(in: app)
        let user = element("ask-bubble-user", in: app)
        XCTAssertGreaterThanOrEqual(status.frame.minY, user.frame.maxY)
        XCTAssertFalse(element("ask-work-button", in: app).exists)
        screenshot("chat-live-status-below-user")
    }

    func testAskSemanticToolStatusOccupiesReplySlot() throws {
        let app = launch(askPhase: "tool")
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("查阅日报\n")
        // The running tool activity shows the animated dots in the reply
        // slot, below the latest user message — no status text line.
        let dots = element("ask-reply-dots", in: app)
        XCTAssertTrue(dots.waitForExistence(timeout: 10))
        assertStatusBubble(in: app)
        XCTAssertGreaterThanOrEqual(dots.frame.minY, element("ask-bubble-user", in: app).frame.maxY)
        screenshot("chat-semantic-tool-same-slot")
    }

    func testQuestionUsesKeyboardSendOnly() throws {
        let app = launch()
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        XCTAssertFalse(element("brief-ask-send", in: app).exists)
        field.tap()
        field.typeText("后续影响是什么\n")
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 10))
        // The header avatar is hidden from VoiceOver so the name is read
        // once; its 44pt size is set in AskHeader. The test checks the name.
        XCTAssertTrue(app.buttons["agent-settings-entry"].exists)
        XCTAssertTrue(app.buttons["agent-settings-entry"].label.contains("可及"))
        XCTAssertFalse(app.navigationBars.staticTexts["Ask"].exists)
        screenshot("ask-avatar-light")
        screenshot("ask-keyboard-send")
    }

    func testAgentV3DoesNotInventUndocumentedAttachmentCapability() throws {
        let app = launch(askAttachments: true)
        element("feed-row-ui-fixture-brief", in: app).tap()
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("带图提问\n")
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(element("ask-question-ui-proposal", in: app).waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["ask-composer-add"].exists, "The formal v3 contract does not advertise attachments")
        screenshot("agent-v3-no-undocumented-attachments")
    }

    func testAgentTabAndBriefBottomShareTheSameConversation() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 20))
        XCTAssertFalse(element("ask-context-chip", in: app).exists)
        let composer = element("ask-composer-field", in: app)
        composer.tap(); composer.typeText("主智能体消息\n")
        XCTAssertTrue(app.staticTexts["主智能体消息"].waitForExistence(timeout: 20))
        screenshot("agent-v3-root-tab")
        if app.keyboards.count > 0 {
            app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.3)).tap()
            let keyboardDismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 0"), object: app.keyboards)
            XCTAssertEqual(XCTWaiter.wait(for: [keyboardDismissed], timeout: 10), .completed, "A background tap must release the tab bar from the keyboard")
        }
        app.tabBars.buttons["日报"].tap()
        XCTAssertTrue(app.tabBars.buttons["日报"].isSelected)
        let feedRow = element("feed-row-ui-fixture-brief", in: app)
        XCTAssertTrue(feedRow.waitForExistence(timeout: 20), "Switching back must restore the real brief list")
        feedRow.tap()
        XCTAssertFalse(element("ask-pill", in: app).exists)
        let field = app.searchFields["brief-ask-field"]
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        field.tap(); field.typeText("附带本篇来源\n")
        XCTAssertTrue(element("ask-context-chip", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["主智能体消息"].exists, "Entering from a brief must reuse the main Agent")
        screenshot("agent-v3-brief-source-shared-history")
    }

    func testAgentFloatingIdentityNativeInputAndManagementEntry() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["agent-settings-entry"].exists)
        XCTAssertTrue(app.buttons["agent-chat-menu"].exists)
        XCTAssertEqual(app.navigationBars.count, 0, "The chat home has only the floating identity, not a top navigation bar")
        let header = app.buttons["agent-settings-entry"]
        XCTAssertTrue(header.exists)
        XCTAssertGreaterThan(header.frame.width, header.frame.height)
        XCTAssertLessThanOrEqual(app.scrollViews.firstMatch.frame.minY, header.frame.minY + 1, "The conversation viewport must extend behind the block instead of beginning below a fixed header row")
        XCTAssertGreaterThanOrEqual(header.frame.height, 44)
        let field = app.searchFields["ask-composer-field"]
        XCTAssertTrue(field.exists)
        XCTAssertFalse(app.buttons["ask-composer-send"].exists)
        XCTAssertLessThanOrEqual(field.frame.maxY, app.tabBars.firstMatch.frame.minY + 1, "Native input must be above, not under, the system tab bar")
        XCTAssertGreaterThanOrEqual(app.scrollViews.firstMatch.frame.maxY, element("ask-composer-region", in: app).frame.minY, "The footer is an overlay, not an opaque reserved row")
        field.tap(); field.typeText("请帮我整理这个较长的问题，并保留需要后续核对的事实与线索。\n")
        let user = element("ask-bubble-user", in: app)
        XCTAssertTrue(user.waitForExistence(timeout: 20))
        XCTAssertGreaterThanOrEqual(user.frame.minX, app.frame.minX + 48)
        let assistant = element("ask-assistant-ui-assistant-1", in: app)
        XCTAssertTrue(assistant.waitForExistence(timeout: 20))
        XCTAssertLessThanOrEqual(assistant.frame.maxX, app.frame.maxX - 48)
        screenshot("agent-ui-native-input-flat-header-bubble-gutters")
    }

    func testMessageActionsAppearOnlyAfterLongPress() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        let composer = app.searchFields["ask-composer-field"]
        XCTAssertTrue(composer.waitForExistence(timeout: 20))
        composer.tap(); composer.typeText("长按操作测试\n")
        let assistant = element("ask-assistant-ui-assistant-1", in: app)
        XCTAssertTrue(assistant.waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["复制回复"].exists)
        XCTAssertFalse(app.buttons["分享"].exists)
        assistant.press(forDuration: 1)
        XCTAssertTrue(app.buttons["复制回复"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["分享"].exists)
        screenshot("agent-message-long-press-actions")
        app.buttons["复制回复"].tap()
        let menuDismissed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["分享"])
        XCTAssertEqual(XCTWaiter.wait(for: [menuDismissed], timeout: 5), .completed, "The native long-press menu must finish dismissing before opening the next bubble")
        let user = element("ask-bubble-user", in: app)
        if !user.isHittable { app.swipeDown() }
        user.press(forDuration: 1)
        XCTAssertTrue(app.buttons["复制回复"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["分享"].exists)
        screenshot("agent-user-long-press-actions")
    }

    func testMessageTextSelectionAndQuotedReply() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        let composer = app.searchFields["ask-composer-field"]
        XCTAssertTrue(composer.waitForExistence(timeout: 20))
        composer.tap(); composer.typeText("选择引用测试\n")
        let assistant = element("ask-assistant-ui-assistant-1", in: app)
        XCTAssertTrue(assistant.waitForExistence(timeout: 20))
        assistant.press(forDuration: 1)
        app.buttons["选择文本"].tap()
        let text = app.textViews["ask-selectable-message"]
        XCTAssertTrue(text.waitForExistence(timeout: 10))
        let topInset = max(0, app.navigationBars.firstMatch.frame.maxY - text.frame.minY)
        text.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 40, dy: topInset + 20)).press(forDuration: 1)
        screenshot("agent-native-text-selection")
        let reply = app.navigationBars.buttons["回复"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: reply)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 5), .completed)
        reply.tap()
        XCTAssertTrue(element("ask-quote-preview", in: app).waitForExistence(timeout: 10))
        app.buttons["ask-quote-remove"].tap()
        let cancelled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element("ask-quote-preview", in: app))
        XCTAssertEqual(XCTWaiter.wait(for: [cancelled], timeout: 5), .completed)
        assistant.press(forDuration: 1); app.buttons["回复"].tap()
        XCTAssertTrue(element("ask-quote-preview", in: app).waitForExistence(timeout: 5))
        composer.tap(); composer.typeText("追问引用内容\n")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "追问引用内容")).firstMatch.waitForExistence(timeout: 15))
        let quoteRemoved = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element("ask-quote-preview", in: app))
        XCTAssertEqual(XCTWaiter.wait(for: [quoteRemoved], timeout: 10), .completed)
        screenshot("agent-quoted-reply")
    }

    func testFindOldChatMessageBeyondTheVisibleWindow() throws {
        let app = launch(historyCount: 140)
        app.tabBars.buttons["可及"].tap()
        XCTAssertTrue(app.buttons["agent-chat-menu"].waitForExistence(timeout: 20))
        app.buttons["agent-chat-menu"].tap(); app.buttons["查找聊天"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        search.tap(); search.typeText("历史第1条")
        let hit = app.buttons["ask-search-hit-ui-history-1"]
        XCTAssertTrue(hit.waitForExistence(timeout: 15))
        screenshot("agent-find-full-history")
        hit.tap()
        XCTAssertTrue(element("ask-bubble-user", in: app).waitForExistence(timeout: 10))
        let old = app.staticTexts.containing(NSPredicate(format: "label CONTAINS %@", "历史第1条")).firstMatch
        XCTAssertTrue(old.waitForExistence(timeout: 10))
        XCTAssertTrue(old.isHittable)
        screenshot("agent-find-jump-old-message")
    }

    func testManagementPromptSaveArchiveAndUnsupportedDelete() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        let entry = app.buttons["agent-settings-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20)); entry.tap()
        XCTAssertTrue(app.buttons["agent-edit-prompt"].waitForExistence(timeout: 10)); app.buttons["agent-edit-prompt"].tap()
        let prompt = app.textViews["agent-personal-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 10)); prompt.tap(); prompt.typeText("请简洁回答")
        app.navigationBars.buttons["保存"].tap()
        let save = app.buttons["agent-save-context"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        save.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("测试存档")
        app.alerts.buttons["保存"].tap()
        let archive = app.buttons["测试存档"]
        XCTAssertTrue(archive.waitForExistence(timeout: 15))
        screenshot("agent-management-archive-list")
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "agent-archive-menu-")).firstMatch.tap()
        app.buttons["删除"].tap()
        XCTAssertTrue(app.alerts.staticTexts["服务暂不支持"].waitForExistence(timeout: 5))
        app.alerts.buttons["完成"].tap()
        XCTAssertTrue(archive.exists, "Unsupported deletion must never hide the archive locally")
        archive.tap()
        XCTAssertTrue(app.alerts.buttons["进入存档"].waitForExistence(timeout: 5))
        screenshot("agent-archive-enter-confirmation")
        app.alerts.buttons["取消"].tap()
        app.buttons["agent-clear-context"].tap()
        XCTAssertTrue(app.alerts.buttons["存档并清空"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.alerts.buttons["直接清空"].exists)
        screenshot("agent-clear-save-warning")
        app.alerts.buttons["取消"].tap()
    }

    func testCurrentChatMarkdownExportUsesNativeShareSheet() throws {
        let app = launch(historyCount: 140)
        app.tabBars.buttons["可及"].tap()
        XCTAssertTrue(app.buttons["agent-chat-menu"].waitForExistence(timeout: 20))
        app.buttons["agent-chat-menu"].tap(); app.buttons["导出聊天"].tap()
        let nativeFile = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "ReachNews-chat")).firstMatch
        XCTAssertTrue(nativeFile.waitForExistence(timeout: 20), "The native share sheet must display the actual Markdown file, not just an app wrapper identifier")
        screenshot("agent-chat-markdown-export-sheet")
    }

    func testArchiveMarkdownExportUsesReadOnlyMaterialAndNativeShare() throws {
        let app = launch()
        app.tabBars.buttons["可及"].tap()
        let entry = app.buttons["agent-settings-entry"]
        XCTAssertTrue(entry.waitForExistence(timeout: 20)); entry.tap()
        let save = app.buttons["agent-save-context"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        save.tap()
        let name = app.alerts.textFields.firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 5)); name.tap(); name.typeText("导出测试存档")
        app.alerts.buttons["保存"].tap()
        let archive = app.buttons["导出测试存档"]
        XCTAssertTrue(archive.waitForExistence(timeout: 15))
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "agent-archive-menu-")).firstMatch.tap()
        app.buttons["导出存档"].tap()
        let nativeFile = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "ReachNews-chat")).firstMatch
        XCTAssertTrue(nativeFile.waitForExistence(timeout: 20))
        screenshot("agent-archive-markdown-export-sheet")
    }

    func testGroupedSettingsDarkScreenshots() throws {
        let app = launch(appearance: "dark")
        app.tabBars.buttons["我的"].tap()
        screenshot("settings-me-dark")
        element("me-preferences", in: app).tap()
        XCTAssertTrue(element("appearance-reading", in: app).waitForExistence(timeout: 10))
        screenshot("settings-appearance-dark")
    }

    func testPlainTitleHierarchyAndDensityScreenshots() throws {
        let app = launch(style: "plain")
        screenshot("density-feed-plain")
        element("feed-row-ui-fixture-brief", in: app).tap()
        XCTAssertTrue(element("brief-detail", in: app).waitForExistence(timeout: 10))
        screenshot("density-detail-plain-headings")
    }

    func testSettingsAccessibilityTextLayout() throws {
        let app = launch(accessibilityText: true)
        app.tabBars.buttons["我的"].tap()
        element("me-preferences", in: app).tap()
        XCTAssertTrue(element("appearance-reading", in: app).waitForExistence(timeout: 10))
        screenshot("settings-accessibility-text")
        // Fixed icon columns must not overflow when text grows to AX5.
        let row = element("preferences-style", in: app)
        XCTAssertTrue(row.exists)
        XCTAssertLessThanOrEqual(row.frame.maxX, app.frame.maxX + 1)
        XCTAssertGreaterThanOrEqual(row.frame.minX, app.frame.minX - 1)
    }

    func testIdentitySingleTapAcrossAvatarNameAndGapWithKeyboardAtRoot() throws {
        try identitySingleTapJourney(fromBrief: false)
    }

    func testIdentitySingleTapAcrossAvatarNameAndGapWithKeyboardFromBrief() throws {
        try identitySingleTapJourney(fromBrief: true)
    }

    private func identitySingleTapJourney(fromBrief: Bool) throws {
        let app = launch()
        if fromBrief {
            element("feed-row-ui-fixture-brief", in: app).tap()
            let field = app.searchFields["brief-ask-field"]
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap(); field.typeText("导航入口验证\n")
        } else { app.tabBars.buttons["可及"].tap() }
        assertChatNavigation(in: app)
        for keyboard in [false, true] {
            for x in [0.26, 0.78, 0.56] {
                if keyboard {
                    app.searchFields["ask-composer-field"].tap()
                    XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
                } else if app.keyboards.count > 0 {
                    app.scrollViews.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.04, dy: 0.3)).tap()
                }
                let header = app.buttons["agent-settings-entry"]
                XCTAssertEqual(app.buttons.matching(identifier: "agent-settings-entry").count, 1)
                header.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.5)).tap() // Exactly once; no retry.
                XCTAssertTrue(app.buttons["agent-edit-prompt"].waitForExistence(timeout: 10), "One tap must navigate, including with a keyboard")
                XCTAssertEqual(app.navigationBars.count, 1)
                XCTAssertLessThanOrEqual(app.navigationBars.firstMatch.frame.height, 60, "Management is inline")
                XCTAssertEqual(app.keyboards.count, 0)
                app.navigationBars.buttons.element(boundBy: 0).tap()
                assertChatNavigation(in: app)
            }
        }
        XCUIDevice.shared.press(.home)
        app.activate()
        assertChatNavigation(in: app)
        app.buttons["agent-settings-entry"].tap()
        XCTAssertTrue(app.buttons["agent-edit-prompt"].waitForExistence(timeout: 10))
        app.buttons["agent-edit-prompt"].tap()
        XCTAssertTrue(app.textViews["agent-personal-prompt"].waitForExistence(timeout: 10))
        XCTAssertLessThanOrEqual(app.navigationBars.firstMatch.frame.height, 60, "Personal prompt must not inherit a large title")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        assertChatNavigation(in: app)
        screenshot("agent-polish-single-tap-\(fromBrief ? "brief" : "root")")
    }

    func testAgentThemedSurfacesEditorialLight() throws { try themedAgentJourney(style: "editorial", appearance: "light") }
    func testAgentThemedSurfacesEditorialDark() throws { try themedAgentJourney(style: "editorial", appearance: "dark") }
    func testAgentThemedSurfacesPlainLight() throws { try themedAgentJourney(style: "plain", appearance: "light") }
    func testAgentThemedSurfacesPlainDark() throws { try themedAgentJourney(style: "plain", appearance: "dark") }

    private func themedAgentJourney(style: String, appearance: String) throws {
        let tag = "agent-theme-\(style)-\(appearance)-azure"
        let app = launch(appearance: appearance, style: style, archiveMode: "slow")
        app.tabBars.buttons["可及"].tap()
        assertChatNavigation(in: app)
        let composer = app.searchFields["ask-composer-field"]
        composer.tap(); composer.typeText("主题表面验证\n")
        let assistant = element("ask-assistant-ui-assistant-1", in: app)
        XCTAssertTrue(assistant.waitForExistence(timeout: 20))
        screenshot(tag + "-chat")
        assistant.press(forDuration: 1); app.buttons["选择文本"].tap()
        XCTAssertTrue(app.textViews["ask-selectable-message"].waitForExistence(timeout: 10))
        screenshot(tag + "-selection")
        app.navigationBars.buttons["完成"].tap()
        let artifact = app.buttons["ask-file-ui-artifact"]
        if !artifact.isHittable { app.swipeUp() }
        XCTAssertTrue(artifact.waitForExistence(timeout: 10)); artifact.tap()
        XCTAssertTrue(element("ask-file-preview", in: app).waitForExistence(timeout: 10))
        screenshot(tag + "-file")
        app.navigationBars.buttons["完成"].tap()
        app.buttons["agent-chat-menu"].tap(); app.buttons["查找聊天"].tap()
        let search = app.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        screenshot(tag + "-search-empty")
        search.tap(); search.typeText("主题表面验证")
        XCTAssertTrue(app.buttons["ask-search-hit-ui-message-1"].waitForExistence(timeout: 15))
        screenshot(tag + "-search-result")
        search.typeText("无匹配")
        XCTAssertFalse(app.buttons["ask-search-hit-ui-message-1"].exists)
        screenshot(tag + "-search-no-results")
        app.navigationBars.buttons["完成"].tap()
        app.buttons["agent-settings-entry"].tap()
        let save = app.buttons["agent-save-context"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        XCTAssertTrue(element("agent-archives-loading", in: app).waitForExistence(timeout: 5))
        screenshot(tag + "-management-loading")
        XCTAssertTrue(app.staticTexts["暂无存档"].waitForExistence(timeout: 10))
        screenshot(tag + "-management-empty")
        app.buttons["agent-edit-prompt"].tap()
        let prompt = app.textViews["agent-personal-prompt"]
        XCTAssertTrue(prompt.waitForExistence(timeout: 10))
        screenshot(tag + "-prompt")
        prompt.tap(); prompt.typeText("请保持简洁 🐙")
        screenshot(tag + "-prompt-keyboard")
        app.navigationBars.buttons["保存"].tap()
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 10), .completed)
        save.tap()
        app.alerts.textFields.firstMatch.tap(); app.alerts.textFields.firstMatch.typeText("主题存档")
        app.alerts.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["主题存档"].waitForExistence(timeout: 15))
        screenshot(tag + "-management-archive")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        assertChatNavigation(in: app)
    }

    func testIdentitySurvivesRefreshWhileTouchIsDown() throws {
        for mode in ["same", "change"] {
            let app = launch(historyCount: 2, refreshMode: mode)
            app.tabBars.buttons["可及"].tap()
            assertChatNavigation(in: app)
            let oldMessage = element("ask-assistant-ui-history-2", in: app)
            XCTAssertTrue(oldMessage.waitForExistence(timeout: 10))
            XCUIDevice.shared.press(.home)
            app.activate()
            XCTAssertTrue(oldMessage.exists, "The delayed refresh must not already have replaced the fixture before touch-down")
            app.buttons["agent-settings-entry"].coordinate(withNormalizedOffset: CGVector(dx: 0.26, dy: 0.5)).press(forDuration: 3)
            XCTAssertTrue(app.buttons["agent-edit-prompt"].waitForExistence(timeout: 10), "The owner-level button must survive a refresh between touch-down/up")
            app.navigationBars.buttons.element(boundBy: 0).tap()
            assertChatNavigation(in: app)
            if mode == "change" { XCTAssertFalse(oldMessage.exists, "Old private chat must retire even while the identity button survives") }
            else { XCTAssertTrue(oldMessage.exists) }
            screenshot("agent-polish-delayed-\(mode)-context-touch")
            app.terminate()
        }
    }

    func testClearRestoreAndArchiveReturnWithoutNavigationTitleLeak() throws {
        let app = launch(historyCount: 2)
        app.tabBars.buttons["可及"].tap()
        assertChatNavigation(in: app)
        app.buttons["agent-settings-entry"].tap()
        let save = app.buttons["agent-save-context"]
        XCTAssertTrue(save.waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: save)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
        save.tap(); app.alerts.textFields.firstMatch.tap(); app.alerts.textFields.firstMatch.typeText("导航存档")
        app.alerts.buttons["保存"].tap()
        XCTAssertTrue(app.buttons["导航存档"].waitForExistence(timeout: 15))
        app.buttons["agent-clear-context"].tap(); app.alerts.buttons["直接清空"].tap()
        assertChatNavigation(in: app)
        app.buttons["agent-settings-entry"].tap()
        XCTAssertTrue(app.buttons["导航存档"].waitForExistence(timeout: 15)); app.buttons["导航存档"].tap()
        app.alerts.buttons["进入存档"].tap()
        assertChatNavigation(in: app)
        XCTAssertTrue(element("ask-assistant-ui-restored-3-2", in: app).waitForExistence(timeout: 10))
        screenshot("agent-polish-restore-return-inline")
        app.buttons["agent-settings-entry"].tap()
        XCTAssertTrue(app.buttons["agent-clear-context"].waitForExistence(timeout: 10))
        app.buttons["agent-clear-context"].tap(); app.alerts.buttons["存档并清空"].tap()
        assertChatNavigation(in: app)
        screenshot("agent-polish-archive-return-inline")
        app.tabBars.buttons["日报"].tap(); app.tabBars.buttons["可及"].tap()
        assertChatNavigation(in: app)
    }

    func testAgentTypingBubbleAcrossThemesAndAccessibilitySize() throws {
        for style in ["editorial", "plain"] {
            for appearance in ["light", "dark"] {
                let app = launch(appearance: appearance, accessibilityText: style == "plain" && appearance == "dark", style: style, askPhase: "tool")
                app.tabBars.buttons["可及"].tap()
                let composer = app.searchFields["ask-composer-field"]
                XCTAssertTrue(composer.waitForExistence(timeout: 20)); composer.tap(); composer.typeText("主题气泡\n")
                XCTAssertTrue(element("ask-reply-dots", in: app).waitForExistence(timeout: 15))
                assertStatusBubble(in: app)
                XCTAssertFalse(element("ask-work-button", in: app).exists)
                screenshot("agent-theme-\(style)-\(appearance)-typing-bubble")
                app.terminate()
            }
        }
    }

    func testManagementErrorSurfaceAcrossThemes() throws {
        for style in ["editorial", "plain"] {
            for appearance in ["light", "dark"] {
                let app = launch(appearance: appearance, style: style, archiveMode: "error")
                app.tabBars.buttons["可及"].tap()
                XCTAssertTrue(app.buttons["agent-settings-entry"].waitForExistence(timeout: 20)); app.buttons["agent-settings-entry"].tap()
                XCTAssertTrue(element("agent-management-error", in: app).waitForExistence(timeout: 15))
                XCTAssertFalse(app.staticTexts["暂无存档"].exists, "A read failure must not look like an empty archive list")
                screenshot("agent-theme-\(style)-\(appearance)-management-error")
                app.terminate()
            }
        }
    }

    private func assertChatNavigation(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element("ask-view", in: app).waitForExistence(timeout: 20), file: file, line: line)
        let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "count == 0"), object: app.navigationBars)
        XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 10), .completed, "Chat must have no system title or reserved navigation bar", file: file, line: line)
        XCTAssertTrue(app.buttons["agent-settings-entry"].isHittable, file: file, line: line)
    }

    private func assertStatusBubble(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let bubble = element("ask-status-bubble", in: app)
        let dots = element("ask-reply-dots", in: app)
        XCTAssertTrue(bubble.waitForExistence(timeout: 5), file: file, line: line)
        XCTAssertTrue(bubble.frame.contains(dots.frame), "Dots must actually be inside assistant chrome", file: file, line: line)
        XCTAssertGreaterThan(bubble.frame.width, dots.frame.width + 20, file: file, line: line)
        XCTAssertGreaterThan(bubble.frame.height, dots.frame.height + 20, file: file, line: line)
        XCTAssertLessThan(bubble.frame.width, app.frame.width / 2, "Not a full-width status strip", file: file, line: line)
        XCTAssertLessThanOrEqual(bubble.frame.maxX, app.frame.maxX - 48, file: file, line: line)
    }

    private func assertFeedLayout(in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let brand = element("feed-brand", in: app)
        let search = app.searchFields["feed-search-field"]
        XCTAssertFalse(element("feed-meta", in: app).exists, "Removed count row must not reappear")
        XCTAssertFalse(element("feed-date-header", in: app).exists)
        let date = element("feed-row-time-ui-fixture-brief", in: app)
        let article = element("feed-row-ui-fixture-brief", in: app)
        for item in [brand, search, date, article] {
            XCTAssertTrue(item.waitForExistence(timeout: 10), file: file, line: line)
        }
        XCTAssertLessThanOrEqual(brand.frame.maxY, search.frame.minY + 2, "Brand must be above search, not below it or centered in the toolbar", file: file, line: line)
        XCTAssertGreaterThanOrEqual(date.frame.midX, article.frame.midX, "Time must be in the article row trailing half", file: file, line: line)
        XCTAssertGreaterThan(date.frame.midY, article.frame.midY, "Time must be in the article row lower half", file: file, line: line)
    }
}
