import Foundation
import StoreKit
import UIKit

/// 1.6 評分提示: when the App Store's own rating prompt may be requested. Only Apple's prompt is ever used — never a
/// custom "give us five stars" screen, never a reward for rating (App Review Guideline 5.6.1). Apple still decides
/// whether it actually shows (a few times a year per person at most; never in TestFlight).
///
/// Pure rule, unit-tested (FridgeMuseumTests/ReviewPromptTests.swift). `ReviewPrompt` below collects the inputs and
/// asks iOS at a calm moment. Reasons for each rule: DECISIONS.md「四之六」.
enum ReviewPromptPolicy {
    /// Museum artworks (kept, or saved to Photos; samples don't count) a keep needs before it can be the moment.
    static let keptThreshold = 5
    /// Days between two requests (and one request per app version at most).
    static let minimumIntervalDays = 120
    /// A problem (an error toast, Photos refused, a batch save that didn't finish) this recently: not a happy moment.
    static let problemQuiet: TimeInterval = 10 * 60
    /// A new install waits this many days after its first launch. Devices that used the app before 1.6 count as
    /// installed long ago.
    static let newInstallDays = 2

    enum Trigger: Equatable, Sendable {
        /// 收進這次 / 存到手機 / 全部收進 / 全部存到照片 just succeeded. `total`: museum artworks now (samples don't count).
        case kept(total: Int)
        /// A share card was just handed to the destination the parent picked in the share sheet.
        case sharedCard

        /// Stored for the test tools (ReviewPrompt.Keys.lastTrigger).
        var code: String {
            switch self {
            case .kept(let total): "kept:\(total)"
            case .sharedCard: "sharedCard"
            }
        }
    }

    /// Why not now. `.busy` only means "wait" (ReviewPrompt holds the moment until the screen is calm); the others
    /// drop it, and a later moment tries again (nothing is recorded until a request is actually made).
    enum Skip: String, Equatable, Sendable {
        case screenshotMode
        case tooNew
        case notEnoughArtworks
        case askedThisVersion
        case tooSoon
        case recentProblem
        case sawPaywall
        case redeemedCode
        case busy
    }

    /// What earlier requests left in UserDefaults.
    struct History: Equatable, Sendable {
        var lastRequestedAt: Date?
        var lastRequestedVersion: String?
    }

    /// This launch.
    struct Session: Equatable, Sendable {
        /// Screenshot demo (DemoMode) or a unit-test host: never.
        var isScreenshotMode = false
        /// The install's first launch (distantPast for a device that used the app before 1.6). nil = unknown: wait.
        var firstSeenAt: Date?
        /// The paywall came up during this launch.
        var sawPaywall = false
        /// 兌換代碼 was opened during this launch.
        var redeemedCode = false
        var lastProblemAt: Date?
        /// The camera, 連拍, stepping through captures, an editor, a toast, a sheet or alert, a batch save, the app
        /// not active.
        var isBusy = false
    }

    /// nil = request now.
    static func skipReason(for trigger: Trigger, history: History, session: Session, version: String,
                           now: Date) -> Skip? {
        if session.isScreenshotMode { return .screenshotMode }
        // Installed less than two days ago (a clock moved back to before the first launch counts as new too).
        guard let seen = session.firstSeenAt,
              now.timeIntervalSince(seen) >= Double(newInstallDays) * 86_400 else { return .tooNew }
        if case .kept(let total) = trigger, total < keptThreshold { return .notEnoughArtworks }
        if history.lastRequestedVersion == version { return .askedThisVersion }
        // A request "in the future" (the clock was moved back) also counts as too soon.
        if let last = history.lastRequestedAt, now.timeIntervalSince(last) < Double(minimumIntervalDays) * 86_400 {
            return .tooSoon
        }
        if let problem = session.lastProblemAt, now.timeIntervalSince(problem) < problemQuiet { return .recentProblem }
        if session.sawPaywall { return .sawPaywall }
        if session.redeemedCode { return .redeemedCode }
        if session.isBusy { return .busy }
        return nil
    }

    /// A keep or save of this artwork: 看範例's photo is never the moment.
    static func keptTrigger(isSample: Bool, total: Int) -> Trigger? {
        isSample ? nil : .kept(total: total)
    }

    /// A share card going out: 看範例's photo is never the moment.
    static func shareTrigger(isSample: Bool) -> Trigger? {
        isSample ? nil : .sharedCard
    }
}

/// 1.6 評分提示: hears about the happy moments (AppModel: keeps and saves; ShareCardItem: a share card went out) and
/// the unhappy ones (errors, the paywall, 兌換代碼), waits until nothing is in the way, then asks iOS once —
/// `AppStore.requestReview(in:)`, Apple's own prompt.
///
/// Timing: at least 1.5 s after the moment, once nothing has been in the way for 1.2 s — the editor has closed and the
/// 已掛上冰箱！ toast has gone (收進這次), or the share sheet has closed (分享卡片). A keep's moment waits at most 15 s;
/// a share card waits up to 5 minutes for the share sheet, and the app it went to, to close. Once the screen has been
/// free (nothing in the way for about 0.5 s on end), anything that takes it again (the camera, an editor, a sheet, a
/// toast) ends the moment — no prompt minutes later in the middle of something else. A shorter gap doesn't count: the
/// share sheet handing over to Messages' or Mail's compose screen leaves the screen free for a moment. A moment that
/// ends is dropped; the next one tries again.
@MainActor
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    enum Keys {
        static let lastRequestedAt = "reviewPrompt.lastRequestedAt"
        static let lastRequestedVersion = "reviewPrompt.lastRequestedVersion"
        /// What the last request came from: a Trigger code, or `manual` (Settings › 給冰箱美術館評分).
        static let lastTrigger = "reviewPrompt.lastTrigger"
        /// When this install was first opened (distantPast for a device that used the app before 1.6).
        static let firstSeenAt = "reviewPrompt.firstSeenAt"
        /// Artworks this device has put in the museum (samples don't count). With the museum's own count, the larger
        /// one is the total, so people upgrading from 1.5 count what they already have.
        static let keptCount = "reviewPrompt.keptCount"
        /// Test tools only: the last reason a moment was skipped (a Skip raw value or a Drop) and when.
        static let lastSkip = "reviewPrompt.lastSkip"
        static let lastSkipAt = "reviewPrompt.lastSkipAt"
    }

    /// Why a moment that passed the rule still didn't end in a request (test tools).
    enum Drop: String {
        /// The screen never became free within the moment's patience.
        case timedOut
        /// The screen was free, then something took it again.
        case interrupted
        /// No active window scene to show Apple's prompt in.
        case noScene
    }

    /// Trigger code for Settings › 給冰箱美術館評分.
    static let manualTrigger = "manual"

    struct Timing {
        /// From the moment to the request, at least.
        var settleDelay: TimeInterval = 1.5
        /// Nothing in the way for this long before asking.
        var calmSpan: TimeInterval = 1.2
        /// Nothing in the way for this long on end before the screen counts as having been free (after which anything
        /// that takes it again ends the moment). Shorter gaps — the share sheet switching to Messages' or Mail's compose
        /// screen — don't count.
        var freeSpan: TimeInterval = 0.5
        var pollInterval: Duration = .milliseconds(250)
        /// How long a keep's moment may wait for calm.
        var keptPatience: TimeInterval = 15
        /// How long a share card's moment may wait (the share sheet, and the app it went to, stay open a while).
        var sharePatience: TimeInterval = 300

        func patience(for trigger: ReviewPromptPolicy.Trigger) -> TimeInterval {
            switch trigger {
            case .kept: keptPatience
            case .sharedCard: sharePatience
            }
        }
    }

    private let defaults: UserDefaults
    private(set) var session: ReviewPromptPolicy.Session
    var timing = Timing()
    var version: String = Bundle.main.shortVersion
    var now: @MainActor () -> Date = { Date() }
    /// The app's own reasons to wait: 連拍, stepping through captures, an editor open, an import loading, a batch save,
    /// a toast on screen (AppModel sets this).
    var isAppBusy: @MainActor () -> Bool = { false }
    /// Anything presented over the app (the camera, a sheet, the share sheet, an alert), or the app not active.
    var isScreenBusy: @MainActor () -> Bool = { ReviewPrompt.screenIsBusy() }
    /// Asks iOS; false when there was no active window scene to ask in. Apple decides whether the prompt shows.
    var requestReview: @MainActor () -> Bool = { ReviewPrompt.requestInActiveScene() }
    /// Right after a request (AppModel: the test tools' 「（測試）這裡會請求評分」 toast).
    var onRequest: @MainActor () -> Void = {}
    /// Skips are remembered only while the test tools are on.
    var recordsSkips: @MainActor () -> Bool = { Diagnostics.isEnabled }

    private var started = false
    /// This launch's start() wrote "first seen now" (nothing was stored yet).
    private var firstSeenWrittenThisLaunch = false
    private var waiting: Task<Void, Never>?
    private var waitToken = 0
    /// A moment is waiting for a calm screen.
    private(set) var isWaiting = false

    init(defaults: UserDefaults = .standard, isScreenshotMode: Bool = ReviewPrompt.isScreenshotOrTestHost) {
        self.defaults = defaults
        session = ReviewPromptPolicy.Session(isScreenshotMode: isScreenshotMode)
    }

    /// Screenshot demos (DemoMode, Debug only) and unit-test hosts never ask, and never write anything.
    nonisolated static var isScreenshotOrTestHost: Bool {
        DemoMode.isActive || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    var history: ReviewPromptPolicy.History {
        ReviewPromptPolicy.History(lastRequestedAt: defaults.object(forKey: Keys.lastRequestedAt) as? Date,
                                   lastRequestedVersion: defaults.string(forKey: Keys.lastRequestedVersion))
    }

    var keptCount: Int { defaults.integer(forKey: Keys.keptCount) }

    /// At launch (AppModel.init — before the tutorial can mark itself done): when was this install first opened?
    /// A device whose tutorial was already finished or skipped used the app before 1.6: installed long ago.
    func start() {
        guard !started else { return }
        started = true
        guard !session.isScreenshotMode else { return }
        if let seen = defaults.object(forKey: Keys.firstSeenAt) as? Date {
            session.firstSeenAt = seen
            return
        }
        let returning = defaults.bool(forKey: OnboardingCoordinator.completedKey)
        let seen = returning ? Date.distantPast : now()
        defaults.set(seen, forKey: Keys.firstSeenAt)
        session.firstSeenAt = seen
        firstSeenWrittenThisLaunch = !returning
    }

    /// 新手教學's launch check found artworks or children already saved (OnboardingCoordinator.evaluateAtLaunch). If
    /// start() wrote "first seen now" in this launch, it was wrong: this device had the app before — 1.1 updated
    /// straight to 1.6 (no tutorial flag yet), or the tutorial flag couldn't be read when start() ran (a launch iOS
    /// started ahead of time). Installed long ago. A date stored by an earlier launch is never changed: a new install
    /// that has since added a child or an artwork still waits its two days.
    func noteExistingWork() {
        guard firstSeenWrittenThisLaunch, !session.isScreenshotMode else { return }
        firstSeenWrittenThisLaunch = false
        defaults.set(Date.distantPast, forKey: Keys.firstSeenAt)
        session.firstSeenAt = .distantPast
    }

    /// An artwork joined the museum on this device (not a sample).
    func noteNewKeep() {
        guard !session.isScreenshotMode else { return }
        defaults.set(keptCount + 1, forKey: Keys.keptCount)
    }

    /// An error toast, Photos refused, or a batch save that didn't finish.
    func noteProblem() { session.lastProblemAt = now() }

    /// The paywall came up (AppModel.paywall).
    func notePaywall() { session.sawPaywall = true }

    /// 兌換代碼 was opened.
    func noteRedeem() { session.redeemedCode = true }

    /// Settings › 給冰箱美術館評分: someone who rates on their own isn't asked by Apple's prompt in this version (or for
    /// 120 days). Recorded like a request.
    func noteManualReview() {
        guard !session.isScreenshotMode else { return }
        endWaiting()
        record(Self.manualTrigger, at: now())
    }

    /// A happy moment. If nothing rules it out, the request waits for a calm screen (see the type's comment).
    func moment(_ trigger: ReviewPromptPolicy.Trigger) {
        let start = now()
        var eligibility = session
        eligibility.isBusy = false   // the editor is usually still closing right now: that is what the wait is for
        if let skip = ReviewPromptPolicy.skipReason(for: trigger, history: history, session: eligibility,
                                                    version: version, now: start) {
            noteSkip(skip.rawValue, at: start)
            return
        }
        endWaiting()
        let token = waitToken
        isWaiting = true
        let deadline = start.addingTimeInterval(timing.patience(for: trigger))
        waiting = Task { [weak self] in
            await self?.waitForCalm(trigger, since: start, deadline: deadline)
            guard let self, self.waitToken == token else { return }
            self.isWaiting = false
        }
    }

    private func endWaiting() {
        waiting?.cancel()
        waiting = nil
        waitToken += 1
        isWaiting = false
    }

    private func waitForCalm(_ trigger: ReviewPromptPolicy.Trigger, since start: Date, deadline: Date) async {
        var calmSince: Date?
        var wasFree = false
        while !Task.isCancelled {
            try? await Task.sleep(for: timing.pollInterval)
            if Task.isCancelled { return }
            let t = now()
            if t > deadline {
                noteSkip(Drop.timedOut.rawValue, at: t)
                return
            }
            if isAppBusy() || isScreenBusy() {
                // Free once, then taken again (the camera, an editor, a sheet): this moment is over.
                if wasFree {
                    noteSkip(Drop.interrupted.rawValue, at: t)
                    return
                }
                calmSince = nil
                continue
            }
            let calm = calmSince ?? t
            calmSince = calm
            if t.timeIntervalSince(calm) >= timing.freeSpan { wasFree = true }
            if t.timeIntervalSince(start) >= timing.settleDelay && t.timeIntervalSince(calm) >= timing.calmSpan {
                attempt(trigger, at: t)
                return
            }
        }
    }

    /// Checks everything again (an error or the paywall may have come up meanwhile) and asks iOS. Recorded only when
    /// the request was actually made (an active window scene); StoreKit doesn't say whether Apple showed it.
    @discardableResult
    func attempt(_ trigger: ReviewPromptPolicy.Trigger, at date: Date? = nil) -> Bool {
        let t = date ?? now()
        var current = session
        current.isBusy = isAppBusy() || isScreenBusy()
        if let skip = ReviewPromptPolicy.skipReason(for: trigger, history: history, session: current, version: version,
                                                    now: t) {
            noteSkip(skip.rawValue, at: t)
            return false
        }
        guard requestReview() else {
            noteSkip(Drop.noScene.rawValue, at: t)
            return false
        }
        record(trigger.code, at: t)
        onRequest()
        return true
    }

    private func record(_ trigger: String, at date: Date) {
        defaults.set(date, forKey: Keys.lastRequestedAt)
        defaults.set(version, forKey: Keys.lastRequestedVersion)
        defaults.set(trigger, forKey: Keys.lastTrigger)
    }

    private func noteSkip(_ reason: String, at date: Date) {
        guard !session.isScreenshotMode, recordsSkips() else { return }
        defaults.set(reason, forKey: Keys.lastSkip)
        defaults.set(date, forKey: Keys.lastSkipAt)
    }

    // MARK: Test tools (TestFlight / Debug, 設定 › 測試工具)

    struct DiagnosticsSnapshot: Equatable {
        var requestedAt: Date?
        var trigger: String?
        var skip: String?
        var skippedAt: Date?
    }

    var diagnostics: DiagnosticsSnapshot {
        DiagnosticsSnapshot(requestedAt: defaults.object(forKey: Keys.lastRequestedAt) as? Date,
                            trigger: defaults.string(forKey: Keys.lastTrigger),
                            skip: defaults.string(forKey: Keys.lastSkip),
                            skippedAt: defaults.object(forKey: Keys.lastSkipAt) as? Date)
    }

    /// 重設評分紀錄（測試用）: forget the requests and this launch's unhappy moments, so the timing can be tried again
    /// on a test device. The install date and the keep count stay.
    func resetForTesting() {
        endWaiting()
        for key in [Keys.lastRequestedAt, Keys.lastRequestedVersion, Keys.lastTrigger, Keys.lastSkip, Keys.lastSkipAt] {
            defaults.removeObject(forKey: key)
        }
        session.sawPaywall = false
        session.redeemedCode = false
        session.lastProblemAt = nil
    }

    /// Test tools: what a trigger code means.
    static func describe(trigger code: String) -> String {
        if code == manualTrigger { return String(localized: "設定頁的「給冰箱美術館評分」") }
        if code == ReviewPromptPolicy.Trigger.sharedCard.code { return String(localized: "分享卡片") }
        if code.hasPrefix("kept:"), let total = Int(code.dropFirst(5)) {
            return String(localized: "收進或存好作品（美術館 \(total) 件）")
        }
        return code
    }

    /// Test tools: what a skip code means.
    static func describe(skip code: String) -> String {
        if let skip = ReviewPromptPolicy.Skip(rawValue: code) {
            switch skip {
            case .screenshotMode: return String(localized: "截圖模式")
            case .tooNew: return String(localized: "安裝未滿 2 天")
            case .notEnoughArtworks: return String(localized: "美術館不到 5 件")
            case .askedThisVersion: return String(localized: "這個版本已請求過")
            case .tooSoon: return String(localized: "距上次請求不到 120 天")
            case .recentProblem: return String(localized: "10 分鐘內出過錯")
            case .sawPaywall: return String(localized: "這次開 App 看過付費頁")
            case .redeemedCode: return String(localized: "這次開 App 按過兌換代碼")
            case .busy: return String(localized: "畫面忙碌中")
            }
        }
        switch Drop(rawValue: code) {
        case .timedOut?: return String(localized: "畫面一直沒空下來")
        case .interrupted?: return String(localized: "畫面空了又被占用")
        case .noScene?: return String(localized: "找不到可以顯示的畫面")
        case nil: return code
        }
    }

    // MARK: UIKit

    private static var activeScene: UIWindowScene? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
    }

    /// The app isn't active, or something is presented over it: SwiftUI sheets and full-screen covers (camera,
    /// paywall, Settings, the tutorial), alerts, and the share sheet are all UIKit presentations.
    static func screenIsBusy() -> Bool {
        guard UIApplication.shared.applicationState == .active, let scene = activeScene else { return true }
        return scene.windows.contains { window in
            !window.isHidden && window.windowLevel == .normal && window.rootViewController?.presentedViewController != nil
        }
    }

    /// False when there is no active window scene (nothing was requested).
    static func requestInActiveScene() -> Bool {
        guard let scene = activeScene else { return false }
        AppStore.requestReview(in: scene)
        return true
    }
}
