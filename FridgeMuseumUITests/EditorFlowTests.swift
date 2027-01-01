import XCTest

/// Walks through the editor with its panels opening and closing (UI round 4, B4: 收進這次 / 存到手機 step aside while a
/// panel is open), so no way in or out leaves the parent without them. Not part of the screenshot runs: only when the
/// workflow's `only` names `flow-editor`. A picture of every step goes to SHOTS_DIR as zh-light-flow-….png.
final class EditorFlowTests: XCTestCase {
    override func setUpWithError() throws {
        let only = ProcessInfo.processInfo.environment["SHOTS_ONLY"] ?? ""
        try XCTSkipUnless(only.contains("flow-editor"), "only when SHOTS_ONLY names flow-editor")
        continueAfterFailure = true
    }

    @MainActor
    private func launch(_ scenario: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-FMDemo", scenario, "-FMAppearance", "light", "-AppleLanguages", "(zh-Hant)", "-AppleLocale", "zh_TW"]
        XCUIDevice.shared.orientation = .portrait
        if let dir = Bundle(for: EditorFlowTests.self).resourcePath { app.launchEnvironment["FM_SEED_DIR"] = dir }
        app.launch()
        // The sample photos are developed first; on a busy CI Mac that takes as long as ScreenshotTests waits for it.
        XCTAssert(app.descendants(matching: .any)["fm.ready"].firstMatch.waitForExistence(timeout: 90), "\(scenario): never ready")
        settle()
        return app
    }

    @MainActor
    private func save(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"], !dir.isEmpty else { return }
        let url = URL(fileURLWithPath: dir).appendingPathComponent("zh-light-flow-\(name).png")
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: url)
    }

    /// 收進這次 and 存到手機 can be tapped.
    @MainActor
    private func expectActions(_ app: XCUIApplication, _ step: String) {
        for name in ["收進這次", "存到手機"] {
            let button = app.buttons[name].firstMatch
            XCTAssert(button.waitForExistence(timeout: 20), "\(step): \(name) is missing")
            let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true AND isHittable == true"), object: button)
            XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 20), .completed, "\(step): \(name) can't be tapped")
        }
        XCTAssertFalse(app.buttons["完成"].exists, "\(step): a panel is still open")
    }

    /// A panel is open: its 完成 is there, the two buttons are not.
    @MainActor
    private func expectPanel(_ app: XCUIApplication, _ step: String) {
        XCTAssert(app.buttons["完成"].firstMatch.waitForExistence(timeout: 5), "\(step): no panel")
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: app.buttons["收進這次"].firstMatch)
        XCTAssertEqual(XCTWaiter().wait(for: [gone], timeout: 5), .completed, "\(step): 收進這次 is still there")
    }

    /// After the 0.45 s without taps that follow a panel opening or closing.
    private func settle() { Thread.sleep(forTimeInterval: 0.8) }

    @MainActor func testPanelsGiveTheButtonsBack() {
        let app = launch("edit-flat")
        expectActions(app, "start")
        for (i, tool) in ["調整", "裁切", "筆刷"].enumerated() {
            app.buttons[tool].firstMatch.tap()
            expectPanel(app, tool)
            settle()
            save("\(i + 1)-\(tool)")
            app.buttons["完成"].firstMatch.tap()      // closed with 完成
            expectActions(app, "\(tool) 完成")
            settle()
            app.buttons[tool].firstMatch.tap()
            expectPanel(app, "\(tool) again")
            settle()
            app.buttons[tool].firstMatch.tap()        // closed with its own knob
            expectActions(app, "\(tool) closed with its knob")
            settle()
        }
        // From one tool to another without closing.
        app.buttons["調整"].firstMatch.tap()
        settle()
        app.buttons["裁切"].firstMatch.tap()
        expectPanel(app, "調整 → 裁切")
        settle()
        // Two quick taps on the open tool's knob: the second opens the panel again, or falls where 收進這次 comes back and
        // must do nothing there. Either way the editor stays and nothing is kept.
        app.buttons["裁切"].firstMatch.doubleTap()
        settle()
        XCTAssert(app.buttons["裁切"].exists, "double tap: the editor is gone")
        save("4-double-tap")
        if app.buttons["完成"].exists { app.buttons["完成"].firstMatch.tap() }
        expectActions(app, "after the double tap")
        settle()
        // Two quick taps that open 裁切: the second must not reach 整張, which comes up under the finger (the corners in the
        // picture stay on the paper).
        app.buttons["裁切"].firstMatch.doubleTap()
        settle()
        XCTAssert(app.buttons["裁切"].exists, "double tap to open: the editor is gone")
        save("5-double-tap-open")
    }

    @MainActor func testSwitchingTheKindWithAPanelOpen() {
        let app = launch("edit-flat")
        expectActions(app, "start")
        app.buttons["裁切"].firstMatch.tap()
        expectPanel(app, "裁切")
        settle()
        app.buttons["勞作"].firstMatch.tap()           // 勞作 has no 裁切: the panel closes and the buttons come back
        expectActions(app, "裁切 → 勞作")
        XCTAssertFalse(app.buttons["裁切"].exists)
        settle()
        app.buttons["調整"].firstMatch.tap()
        expectPanel(app, "調整 (勞作)")
        settle()
        save("6-craft-panel")
        app.buttons["畫作"].firstMatch.tap()           // the panel stays, with the other kind's controls
        XCTAssert(app.sliders["紙張變白"].firstMatch.waitForExistence(timeout: 20), "the drawing's sliders")
        settle()
        app.buttons["完成"].firstMatch.tap()
        expectActions(app, "back to 畫作")
    }

    @MainActor func testTheKindCardWaitsForThePanel() {
        let app = launch("kind-ask")
        let card = app.buttons["保持畫作"].firstMatch
        XCTAssert(card.waitForExistence(timeout: 60), "the card")
        app.buttons["調整"].firstMatch.tap()
        expectPanel(app, "調整 over the card")
        XCTAssertFalse(card.exists, "the card steps aside")
        settle()
        app.buttons["完成"].firstMatch.tap()
        XCTAssert(card.waitForExistence(timeout: 5), "the card is back with the buttons")
        settle()
        save("7-kind-card")
        card.tap()
        expectActions(app, "card answered")
    }

    @MainActor func testLeavingWithAPanelOpen() {
        let app = launch("edit-flat")
        expectActions(app, "start")
        app.buttons["調整"].firstMatch.tap()
        expectPanel(app, "調整")
        settle()
        app.navigationBars.buttons.firstMatch.tap()    // back
        XCTAssert(app.buttons["拍一張作品"].firstMatch.waitForExistence(timeout: 10), "the fridge")
        save("8-back-home")
    }

    @MainActor func testThePaywallComesAndGoes() {
        let app = launch("paywall")
        let close = app.buttons["關閉"].firstMatch
        XCTAssert(close.waitForExistence(timeout: 60), "the paywall")
        close.tap()
        expectActions(app, "paywall closed")
        app.buttons["調整"].firstMatch.tap()
        expectPanel(app, "調整")
        settle()
        app.buttons["完成"].firstMatch.tap()
        expectActions(app, "調整 完成")
        settle()
        app.buttons["收進這次"].firstMatch.tap()       // no quota left: the paywall again, nothing kept
        XCTAssert(close.waitForExistence(timeout: 20), "the paywall again")
        save("9-paywall")
        close.tap()
        expectActions(app, "still in the editor")
    }
}
