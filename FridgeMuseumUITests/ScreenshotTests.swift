import XCTest

/// Renders the key screens in zh-Hant / en (/ ja, 1.5: only when SHOTS_LANGS asks for it) × light / dark for visual
/// review without a Mac.
/// The app is launched with `-FMDemo <scenario>` (see FridgeMuseum/App/DemoMode.swift): in-memory store, demo museum
/// seeded from the two sample photos in this test bundle, and the requested screen opened directly.
/// PNGs go to $SHOTS_DIR (CI: TEST_RUNNER_SHOTS_DIR) and are also attached to the result bundle.
final class ScreenshotTests: XCTestCase {
    /// The default set. More scenes are only taken when the workflow's `only` names them: pending, duplicates, trash,
    /// and for the 1.5 UI review kind-switched, kind-ask (the editor's 畫作／勞作 card) and school-calendar (學期制度);
    /// 1.6: settings-about (Settings scrolled down to 關於, with 給冰箱美術館評分) and milestone (the 已掛上冰箱！ banner
    /// at the museum's 10th artwork, with 「美術館第 10 件作品！」). UI round 4: crop, brush, adjust-craft, adjust-wide (the
    /// editor's panels), detail-wide / -tall / -voice / -empty / -long, museum-long (long names, four children) and the
    /// *-ax5 variants.
    static let allScenarios = [
        "home-empty", "home-full", "success", "edit-flat", "edit-craft", "crop-loupe", "adjust", "brush-craft",
        "label", "paywall", "museum", "museum-filter", "museum-small", "museum-large", "detail",
        "share-card", "settings", "onboarding", "home-color",
    ]

    /// Extra shots that are another scenario with a setting changed (UserDefaults from launch arguments).
    static let variants: [String: (scenario: String, arguments: [String])] = [
        "home-color": ("home-full", ["-fridgeColor", "peach"]),
        // UI polish round 3: the butter-yellow fridge (door marker, cabinet, corner shadows follow the fridge colour).
        "home-butter": ("home-full", ["-fridgeColor", "butter"]),
        "home-one": ("home-full", ["-FMDemoSessionCount", "1"]),
        "home-five": ("home-full", ["-FMDemoSessionCount", "5"]),
        // Round 4, the home's other states (only when `only` names them): works of every shape, a long name, no child,
        // new works for nobody, no free drawings left, the backup card, larger text.
        "home-shapes": ("home-full", ["-FMDemoSessionCount", "6", "-FMDemoShapes", "mixed"]),
        "home-name": ("home-full", ["-FMDemoSessionCount", "4", "-FMDemoChild", "Charlotte"]),
        "home-nochild": ("home-full", ["-FMDemoHome", "nochild"]),
        "home-unassigned": ("home-full", ["-FMDemoHome", "unassigned"]),
        "home-out": ("home-full", ["-FMDemoHome", "out"]),
        "home-backup": ("home-full", ["-FMDemoHome", "backup"]),
        "home-xxxl": ("home-full", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"]),
        "home-ax5": ("home-full", ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]),
        // 1.6: Settings scrolled to 關於 (給冰箱美術館評分). Only when `only` names it.
        "settings-about": ("settings", []),
        // UI round 4: the biggest accessibility text size (AX5). Only when `only` names them.
        "adjust-ax5": ("adjust", ax5), "crop-ax5": ("crop", ax5), "detail-ax5": ("detail", ax5), "museum-ax5": ("museum", ax5),
    ]

    private static let ax5 = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    private static var suffix: String {
        ProcessInfo.processInfo.environment["SHOTS_ORIENTATION"] == "landscape" ? "-landscape" : ""
    }

    override func setUp() {
        continueAfterFailure = true
    }

    private func list(_ key: String, default value: [String]) -> [String] {
        let raw = ProcessInfo.processInfo.environment[key] ?? ""
        let items = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        return items.isEmpty ? value : items
    }

    // One test per language × appearance, so a stuck simulator query only costs that set, not all shots.
    @MainActor func testZhLight() { run(lang: "zh", look: "light") }
    @MainActor func testZhDark() { run(lang: "zh", look: "dark") }
    @MainActor func testEnLight() { run(lang: "en", look: "light") }
    @MainActor func testEnDark() { run(lang: "en", look: "dark") }
    @MainActor func testJaLight() { run(lang: "ja", look: "light") }
    @MainActor func testJaDark() { run(lang: "ja", look: "dark") }

    @MainActor
    private func run(lang: String, look: String) {
        guard list("SHOTS_LANGS", default: ["zh", "en"]).contains(lang),
              list("SHOTS_LOOKS", default: ["light", "dark"]).contains(look) else { return }
        let done = Set((try? FileManager.default.contentsOfDirectory(atPath: ProcessInfo.processInfo.environment["SHOTS_DIR"] ?? "")) ?? [])
        for scenario in list("SHOTS_ONLY", default: Self.allScenarios) where !done.contains("\(lang)-\(look)-\(scenario)\(Self.suffix).png") {
            if scenario.hasPrefix("flow-") { continue }   // EditorFlowTests
            shoot(scenario, lang: lang, look: look)
        }
    }

    @MainActor
    private func shoot(_ scenario: String, lang: String, look: String) {
        let app = XCUIApplication()
        let (language, locale): (String, String) = lang.hasPrefix("zh") ? ("(zh-Hant)", "zh_TW")
            : lang.hasPrefix("ja") ? ("(ja)", "ja_JP") : ("(en)", "en_US")
        // 學期制度 (1.5): Japanese shots show the Japanese terms (1学期…, 年度); zh / en stay on Taiwan's, as before.
        let schoolCalendar = lang.hasPrefix("ja") ? "japan" : "taiwan"
        let variant = Self.variants[scenario]
        app.launchArguments = [
            "-FMDemo", variant?.scenario ?? scenario,
            "-FMAppearance", look,
            "-AppleLanguages", language,
            "-AppleLocale", locale,
            "-schoolCalendar", schoolCalendar,
        ] + (variant?.arguments ?? [])
        // iPad landscape shots (1.4.0): SHOTS_ORIENTATION=landscape turns the simulator before launch.
        let landscape = ProcessInfo.processInfo.environment["SHOTS_ORIENTATION"] == "landscape"
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        if let dir = Bundle(for: ScreenshotTests.self).resourcePath {
            app.launchEnvironment["FM_SEED_DIR"] = dir
        }
        app.launch()
        let ready = app.descendants(matching: .any)["fm.ready"].firstMatch
        let ok = ready.waitForExistence(timeout: 90)
        // settings-about (1.6): 關於 is at the bottom of Settings.
        if ok && scenario == "settings-about" {
            let list = app.collectionViews.firstMatch
            for _ in 0..<6 { list.swipeUp() }
        }
        // UI round 4, only when `only` names it: back-menu, an artwork opened from 美術館 with the back button held down —
        // its menu names the pages; what VoiceOver says for the button goes next to the picture as .txt.
        var spoken: String?
        if ok && scenario == "back-menu" {
            Thread.sleep(forTimeInterval: 1.5)   // the push has finished: held any earlier, iPad took it for a tap
            let back = app.navigationBars.buttons.element(boundBy: 0)
            spoken = back.label
            back.press(forDuration: 1.5)
        }
        // Let animations, sheets and the last preview render settle.
        Thread.sleep(forTimeInterval: ["paywall", "label", "settings", "settings-about"].contains(scenario) ? 2.5 : 1.5)
        let shot = XCUIScreen.main.screenshot()
        let name = "\(lang)-\(look)-\(scenario)\(landscape ? "-landscape" : "")\(ok ? "" : "-notready")"
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let dir = ProcessInfo.processInfo.environment["SHOTS_DIR"], !dir.isEmpty {
            let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try? shot.pngRepresentation.write(to: url)
            if let spoken {
                try? "back button label: \(spoken)\n".write(to: url.deletingPathExtension().appendingPathExtension("txt"),
                                                            atomically: true, encoding: .utf8)
            }
        }
        if !ok { XCTFail("\(name): screen never became ready") }
        app.terminate()
    }
}
