import Foundation
import SwiftData
import Testing
@testable import FridgeMuseum

/// 1.6 評分提示: Apple's rating prompt only after the 5th museum artwork (samples don't count) or a share card going
/// out; never in the first launch, after an error, the paywall or 兌換代碼, while busy, or in screenshot mode; once
/// per app version and 120 days apart. The request waits for a calm screen.
@MainActor
struct ReviewPromptTests {
    typealias Policy = ReviewPromptPolicy

    private let now = Date(timeIntervalSinceReferenceDate: 820_000_000)   // late December 2026
    private let days: TimeInterval = 86_400

    /// A later launch (not the install's first), nothing in the way, never asked before.
    private var calmSession: Policy.Session {
        var s = Policy.Session()
        s.launchedAt = now.addingTimeInterval(-600)
        return s
    }

    private func skip(_ trigger: Policy.Trigger, history: Policy.History = .init(), session: Policy.Session? = nil,
                      version: String = "1.6.0") -> Policy.Skip? {
        Policy.skipReason(for: trigger, history: history, session: session ?? calmSession, version: version, now: now)
    }

    // MARK: Policy — when

    @Test(arguments: [5, 6, 40])
    func fifthMuseumArtworkIsTheMoment(total: Int) {
        #expect(skip(.kept(total: total)) == nil)
    }

    @Test(arguments: [0, 1, 2, 3, 4])
    func fewerThanFiveArtworksDoNotAsk(total: Int) {
        #expect(skip(.kept(total: total)) == .notEnoughArtworks)
    }

    @Test func aShareCardNeedsNoCount() {
        #expect(skip(.sharedCard) == nil)
    }

    @Test func firstLaunchNeverAsks() {
        var first = calmSession
        first.isFirstLaunch = true
        first.launchedAt = now.addingTimeInterval(-2 * 3600)
        #expect(skip(.kept(total: 12), session: first) == .firstSession)
        #expect(skip(.sharedCard, session: first) == .firstSession)
    }

    /// A first launch that iOS kept alive in the background for more than a day is a later visit by then.
    @Test func aFirstLaunchKeptAliveForDaysIsALaterVisit() {
        var first = calmSession
        first.isFirstLaunch = true
        first.launchedAt = now.addingTimeInterval(-25 * 3600)
        #expect(skip(.kept(total: 5), session: first) == nil)
    }

    @Test func screenshotModeNeverAsks() {
        var demo = calmSession
        demo.isScreenshotMode = true
        #expect(skip(.kept(total: 9), session: demo) == .screenshotMode)
        #expect(skip(.sharedCard, session: demo) == .screenshotMode)
        // Comes first, whatever else is going on.
        demo.isFirstLaunch = true
        demo.isBusy = true
        demo.sawPaywall = true
        #expect(skip(.kept(total: 1), session: demo) == .screenshotMode)
    }

    // MARK: Policy — how often

    @Test func oncePerAppVersion() {
        let asked = Policy.History(lastRequestedAt: now.addingTimeInterval(-300 * days), lastRequestedVersion: "1.6.0")
        #expect(skip(.kept(total: 5), history: asked) == .askedThisVersion)
        #expect(skip(.sharedCard, history: asked) == .askedThisVersion)
    }

    @Test func aNewVersionStillWaits120Days() {
        let recent = Policy.History(lastRequestedAt: now.addingTimeInterval(-119 * days), lastRequestedVersion: "1.6.0")
        #expect(skip(.kept(total: 5), history: recent, version: "1.7.0") == .tooSoon)
        let old = Policy.History(lastRequestedAt: now.addingTimeInterval(-120 * days), lastRequestedVersion: "1.6.0")
        #expect(skip(.kept(total: 5), history: old, version: "1.7.0") == nil)
    }

    /// The clock was moved back after a request: still too soon, not "very long ago".
    @Test func aRequestInTheFutureCountsAsTooSoon() {
        let future = Policy.History(lastRequestedAt: now.addingTimeInterval(10 * days), lastRequestedVersion: "1.5.0")
        #expect(skip(.kept(total: 5), history: future) == .tooSoon)
    }

    // MARK: Policy — not a happy moment

    @Test func notRightAfterAnError() {
        var s = calmSession
        s.lastProblemAt = now.addingTimeInterval(-5 * 60)
        #expect(skip(.kept(total: 5), session: s) == .recentProblem)
        #expect(skip(.sharedCard, session: s) == .recentProblem)
        s.lastProblemAt = now.addingTimeInterval(-11 * 60)
        #expect(skip(.kept(total: 5), session: s) == nil)
    }

    @Test func notInALaunchThatShowedThePaywall() {
        var s = calmSession
        s.sawPaywall = true
        #expect(skip(.kept(total: 8), session: s) == .sawPaywall)
        #expect(skip(.sharedCard, session: s) == .sawPaywall)
    }

    @Test func notInALaunchThatRedeemedACode() {
        var s = calmSession
        s.redeemedCode = true
        #expect(skip(.kept(total: 8), session: s) == .redeemedCode)
    }

    /// Camera, 連拍, stepping through captures, an editor or a sheet: wait (ReviewPrompt holds the moment).
    @Test func busyMeansWait() {
        var s = calmSession
        s.isBusy = true
        #expect(skip(.kept(total: 5), session: s) == .busy)
        #expect(skip(.sharedCard, session: s) == .busy)
    }

    // MARK: ReviewPrompt — launch, count, request

    /// A private defaults suite per test, so the real app's keys are never touched.
    private func freshDefaults() -> UserDefaults {
        let name = "review-prompt-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @MainActor
    final class Probe {
        var appBusy = false
        var screenBusy = false
        var requests = 0
    }

    private func makePrompt(_ defaults: UserDefaults, probe: Probe, returning: Bool = true) -> ReviewPrompt {
        if returning { defaults.set(true, forKey: OnboardingCoordinator.completedKey) }
        let prompt = ReviewPrompt(defaults: defaults, isScreenshotMode: false)
        prompt.version = "1.6.0"
        prompt.isAppBusy = { probe.appBusy }
        prompt.isScreenBusy = { probe.screenBusy }
        prompt.requestReview = { probe.requests += 1 }
        prompt.start()
        return prompt
    }

    @Test func theInstallsFirstLaunchIsRemembered() {
        let defaults = freshDefaults()
        let first = makePrompt(defaults, probe: Probe(), returning: false)
        #expect(first.session.isFirstLaunch)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.firstSeenAt) != nil)
        #expect(first.attempt(.kept(total: 7)) == false)   // first launch: never

        let next = makePrompt(defaults, probe: Probe(), returning: false)
        #expect(!next.session.isFirstLaunch)
    }

    /// Upgrading from 1.5: the tutorial was already done (or skipped as an existing user), so 1.6's first launch is
    /// not the install's first.
    @Test func upgradingUsersAreNotNew() {
        let prompt = makePrompt(freshDefaults(), probe: Probe(), returning: true)
        #expect(!prompt.session.isFirstLaunch)
    }

    @Test func screenshotModeWritesNothingAndNeverAsks() {
        let defaults = freshDefaults()
        let probe = Probe()
        let prompt = ReviewPrompt(defaults: defaults, isScreenshotMode: true)
        prompt.requestReview = { probe.requests += 1 }
        prompt.isAppBusy = { false }
        prompt.isScreenBusy = { false }
        prompt.start()
        prompt.noteNewKeep()
        #expect(prompt.attempt(.kept(total: 20)) == false)
        prompt.moment(.sharedCard)
        #expect(!prompt.isWaiting)
        #expect(probe.requests == 0)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.firstSeenAt) == nil)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.keptCount) == nil)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.lastRequestedAt) == nil)
    }

    @Test func keepsAreCounted() {
        let prompt = makePrompt(freshDefaults(), probe: Probe())
        #expect(prompt.keptCount == 0)
        for _ in 0..<3 { prompt.noteNewKeep() }
        #expect(prompt.keptCount == 3)
    }

    @Test func asksOncePerVersionAndRecordsIt() {
        let defaults = freshDefaults()
        let probe = Probe()
        let prompt = makePrompt(defaults, probe: probe)
        #expect(prompt.attempt(.kept(total: 5), at: now))
        #expect(probe.requests == 1)
        #expect(prompt.history.lastRequestedVersion == "1.6.0")
        #expect(prompt.history.lastRequestedAt == now)
        #expect(prompt.attempt(.sharedCard, at: now.addingTimeInterval(200 * days)) == false)
        #expect(probe.requests == 1)

        // Next version, a launch later: still 120 days apart.
        let later = makePrompt(defaults, probe: probe)
        later.version = "1.7.0"
        #expect(later.attempt(.sharedCard, at: now.addingTimeInterval(30 * days)) == false)
        #expect(later.attempt(.sharedCard, at: now.addingTimeInterval(121 * days)))
        #expect(probe.requests == 2)
    }

    @Test func busyOrUnhappyAttemptsRecordNothing() {
        let defaults = freshDefaults()
        let probe = Probe()
        let prompt = makePrompt(defaults, probe: probe)
        probe.screenBusy = true
        #expect(prompt.attempt(.kept(total: 5)) == false)
        probe.screenBusy = false
        probe.appBusy = true
        #expect(prompt.attempt(.kept(total: 5)) == false)
        probe.appBusy = false
        prompt.notePaywall()
        #expect(prompt.attempt(.kept(total: 5)) == false)
        #expect(probe.requests == 0)
        #expect(prompt.history == ReviewPromptPolicy.History())
    }

    @Test func anErrorOrACodeStopsIt() {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.noteProblem()
        #expect(prompt.attempt(.sharedCard) == false)

        let other = makePrompt(freshDefaults(), probe: probe)
        other.noteRedeem()
        #expect(other.attempt(.sharedCard) == false)
        #expect(probe.requests == 0)
    }

    @Test func aMomentThatDoesNotCountDoesNotWait() {
        let prompt = makePrompt(freshDefaults(), probe: Probe())
        prompt.moment(.kept(total: 3))
        #expect(!prompt.isWaiting)
    }

    // MARK: ReviewPrompt — waiting for a calm screen

    private func quickTiming(patience: TimeInterval = 10) -> ReviewPrompt.Timing {
        var timing = ReviewPrompt.Timing()
        timing.settleDelay = 0.2
        timing.calmSpan = 0.1
        timing.pollInterval = .milliseconds(20)
        timing.keptPatience = patience
        timing.sharePatience = patience
        return timing
    }

    /// The share sheet (or the editor) is still up: nothing until it has closed, then one request.
    @Test func waitsForACalmScreenThenAsksOnce() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming()
        probe.screenBusy = true
        prompt.moment(.sharedCard)
        #expect(prompt.isWaiting)
        try await Task.sleep(for: .milliseconds(600))
        #expect(probe.requests == 0)

        probe.screenBusy = false
        for _ in 0..<250 where probe.requests == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(probe.requests == 1)
        try await Task.sleep(for: .milliseconds(200))
        #expect(probe.requests == 1)
        #expect(!prompt.isWaiting)
    }

    /// Not right away: the request comes after the settle delay, never in the same tap.
    @Test func neverAsksInTheSameInstant() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        var timing = quickTiming()
        timing.settleDelay = 0.5
        prompt.timing = timing
        prompt.moment(.kept(total: 5))
        #expect(probe.requests == 0)
        try await Task.sleep(for: .milliseconds(200))
        #expect(probe.requests == 0)
        for _ in 0..<250 where probe.requests == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(probe.requests == 1)
    }

    /// Still in the camera (or stepping through captures) when the moment runs out: dropped, nothing recorded, and
    /// the next moment can try again.
    @Test func aMomentThatRunsOutIsDropped() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(patience: 0.3)
        probe.appBusy = true
        prompt.moment(.kept(total: 6))
        try await Task.sleep(for: .milliseconds(900))
        #expect(!prompt.isWaiting)
        #expect(probe.requests == 0)
        #expect(prompt.history == ReviewPromptPolicy.History())

        probe.appBusy = false
        prompt.timing = quickTiming()
        prompt.moment(.kept(total: 7))
        for _ in 0..<250 where probe.requests == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(probe.requests == 1)
    }

    /// An error toast while the moment waits: no request.
    @Test func anErrorWhileWaitingCancelsIt() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(patience: 1)
        probe.screenBusy = true
        prompt.moment(.kept(total: 5))
        prompt.noteProblem()
        probe.screenBusy = false
        try await Task.sleep(for: .milliseconds(1500))
        #expect(probe.requests == 0)
        #expect(!prompt.isWaiting)
    }

    // MARK: AppModel

    @Test func theAppHoldsThePromptWhileCapturing() {
        let app = AppModel()
        #expect(!app.holdsReviewPrompt)
        app.beginBurst()
        #expect(app.holdsReviewPrompt)
        app.beginImport()
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        app.endBurst(context: context)
        #expect(app.holdsReviewPrompt)   // the import is still loading
        app.endImport(opening: nil, context: context)
        #expect(!app.holdsReviewPrompt)
    }
}
