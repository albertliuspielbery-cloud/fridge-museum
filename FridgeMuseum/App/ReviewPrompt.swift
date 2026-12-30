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
    /// A problem (an error toast, Photos refused) this recently: not a happy moment.
    static let problemQuiet: TimeInterval = 10 * 60
    /// The very first launch counts as the first visit for this long (a process iOS keeps alive in the background for
    /// days is a later visit by then).
    static let firstSessionSpan: TimeInterval = 24 * 3600

    enum Trigger: Equatable, Sendable {
        /// 收進這次 / 存到手機 / 全部收進 / 全部存到照片 just succeeded. `total`: museum artworks now (samples don't count).
        case kept(total: Int)
        /// A share card was just handed to the destination the parent picked in the share sheet.
        case sharedCard
    }

    /// Why not now. `.busy` only means "wait" (ReviewPrompt holds the moment until the screen is calm); the others
    /// drop it, and a later moment tries again (nothing is recorded until a request is actually made).
    enum Skip: Equatable, Sendable {
        case screenshotMode
        case firstSession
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
        /// This launch is the install's first.
        var isFirstLaunch = false
        var launchedAt = Date.distantPast
        /// The paywall came up during this launch.
        var sawPaywall = false
        /// 兌換代碼 was opened during this launch.
        var redeemedCode = false
        var lastProblemAt: Date?
        /// The camera, 連拍, stepping through captures, an editor, a sheet or alert, a batch save, the app not active.
        var isBusy = false
    }

    /// nil = request now.
    static func skipReason(for trigger: Trigger, history: History, session: Session, version: String,
                           now: Date) -> Skip? {
        if session.isScreenshotMode { return .screenshotMode }
        if session.isFirstLaunch && now.timeIntervalSince(session.launchedAt) < firstSessionSpan { return .firstSession }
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
}

/// 1.6 評分提示: hears about the happy moments (AppModel: keeps and saves; ShareCardItem: a share card went out) and
/// the unhappy ones (errors, the paywall, 兌換代碼), waits until nothing is in the way, then asks iOS once —
/// `AppStore.requestReview(in:)`, Apple's own prompt.
///
/// Timing: about 1.5 s after the moment, once nothing has been in the way for 1.2 s — the editor has closed and the
/// fridge is back (收進這次), or the share sheet has closed (分享卡片). A keep's moment waits at most 15 s (by then
/// the parent is probably back in the camera); a share card waits up to 5 minutes for the share sheet, and the app it
/// went to, to close. A moment that runs out is dropped; the next one tries again.
@MainActor
final class ReviewPrompt {
    static let shared = ReviewPrompt()

    enum Keys {
        static let lastRequestedAt = "reviewPrompt.lastRequestedAt"
        static let lastRequestedVersion = "reviewPrompt.lastRequestedVersion"
        /// When this install was first opened (distantPast for a device that used the app before 1.6).
        static let firstSeenAt = "reviewPrompt.firstSeenAt"
        /// Artworks this device has put in the museum (samples don't count). With the museum's own count, the larger
        /// one is the total, so people upgrading from 1.5 count what they already have.
        static let keptCount = "reviewPrompt.keptCount"
    }

    struct Timing {
        /// From the moment to the request, at least.
        var settleDelay: TimeInterval = 1.5
        /// Nothing in the way for this long before asking.
        var calmSpan: TimeInterval = 1.2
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
    /// The app's own reasons to wait: 連拍, stepping through captures, an editor open, an import loading, a batch save
    /// (AppModel sets this).
    var isAppBusy: @MainActor () -> Bool = { false }
    /// Anything presented over the app (the camera, a sheet, the share sheet, an alert), or the app not active.
    var isScreenBusy: @MainActor () -> Bool = { ReviewPrompt.screenIsBusy() }
    /// Asks iOS. Apple decides whether the prompt shows.
    var requestReview: @MainActor () -> Void = { ReviewPrompt.requestInActiveScene() }

    private var started = false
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

    /// At launch (AppModel.init — before the tutorial can mark itself done): is this the install's first launch?
    /// A device whose tutorial was already finished or skipped used the app before 1.6, so it isn't new.
    func start(at date: Date? = nil) {
        guard !started else { return }
        started = true
        let launched = date ?? now()
        session.launchedAt = launched
        guard !session.isScreenshotMode, defaults.object(forKey: Keys.firstSeenAt) == nil else { return }
        let returning = defaults.bool(forKey: OnboardingCoordinator.completedKey)
        defaults.set(returning ? Date.distantPast : launched, forKey: Keys.firstSeenAt)
        session.isFirstLaunch = !returning
    }

    /// An artwork joined the museum on this device (not a sample).
    func noteNewKeep() {
        guard !session.isScreenshotMode else { return }
        defaults.set(keptCount + 1, forKey: Keys.keptCount)
    }

    /// An error toast or Photos refused.
    func noteProblem() { session.lastProblemAt = now() }

    /// The paywall came up.
    func notePaywall() { session.sawPaywall = true }

    /// 兌換代碼 was opened.
    func noteRedeem() { session.redeemedCode = true }

    /// A happy moment. If nothing rules it out, the request waits for a calm screen (see the type's comment).
    func moment(_ trigger: ReviewPromptPolicy.Trigger) {
        let start = now()
        var eligibility = session
        eligibility.isBusy = false   // the editor is usually still closing right now: that is what the wait is for
        guard ReviewPromptPolicy.skipReason(for: trigger, history: history, session: eligibility, version: version,
                                            now: start) == nil else { return }
        waiting?.cancel()
        waitToken += 1
        let token = waitToken
        isWaiting = true
        let deadline = start.addingTimeInterval(timing.patience(for: trigger))
        waiting = Task { [weak self] in
            await self?.waitForCalm(trigger, since: start, deadline: deadline)
            guard let self, self.waitToken == token else { return }
            self.isWaiting = false
        }
    }

    private func waitForCalm(_ trigger: ReviewPromptPolicy.Trigger, since start: Date, deadline: Date) async {
        var calmSince: Date?
        while !Task.isCancelled {
            try? await Task.sleep(for: timing.pollInterval)
            if Task.isCancelled { return }
            let t = now()
            if t > deadline { return }
            if isAppBusy() || isScreenBusy() {
                calmSince = nil
                continue
            }
            let calm = calmSince ?? t
            calmSince = calm
            if t.timeIntervalSince(start) >= timing.settleDelay && t.timeIntervalSince(calm) >= timing.calmSpan {
                attempt(trigger, at: t)
                return
            }
        }
    }

    /// Checks everything again (an error or the paywall may have come up meanwhile) and asks iOS. The request is
    /// recorded whether or not Apple shows the prompt (StoreKit doesn't say).
    @discardableResult
    func attempt(_ trigger: ReviewPromptPolicy.Trigger, at date: Date? = nil) -> Bool {
        let t = date ?? now()
        var current = session
        current.isBusy = isAppBusy() || isScreenBusy()
        guard ReviewPromptPolicy.skipReason(for: trigger, history: history, session: current, version: version,
                                            now: t) == nil else { return false }
        defaults.set(t, forKey: Keys.lastRequestedAt)
        defaults.set(version, forKey: Keys.lastRequestedVersion)
        requestReview()
        return true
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

    static func requestInActiveScene() {
        guard let scene = activeScene else { return }
        AppStore.requestReview(in: scene)
    }
}
