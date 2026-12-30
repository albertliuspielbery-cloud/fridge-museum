import Foundation
import SwiftData
import Testing
@testable import FridgeMuseum

/// 1.6 評分提示: Apple's rating prompt only after the 5th museum artwork (samples don't count) or a share card going
/// out; never within two days of installing, after an error, the paywall or 兌換代碼, while busy, or in screenshot
/// mode; once per app version and 120 days apart. The request waits for a calm screen.
@MainActor
struct ReviewPromptTests {
    typealias Policy = ReviewPromptPolicy

    private let now = Date(timeIntervalSinceReferenceDate: 820_000_000)   // late December 2026
    private let days: TimeInterval = 86_400

    /// Installed long ago, nothing in the way, never asked before.
    private var calmSession: Policy.Session {
        var s = Policy.Session()
        s.firstSeenAt = now.addingTimeInterval(-30 * days)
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

    /// A new install waits two full days after its first launch, for keeps and share cards alike.
    @Test func aNewInstallWaitsTwoDays() {
        var s = calmSession
        s.firstSeenAt = now.addingTimeInterval(-2 * 3600)
        #expect(skip(.kept(total: 12), session: s) == .tooNew)
        #expect(skip(.sharedCard, session: s) == .tooNew)
        s.firstSeenAt = now.addingTimeInterval(-47 * 3600)
        #expect(skip(.kept(total: 12), session: s) == .tooNew)
        s.firstSeenAt = now.addingTimeInterval(-2 * days)
        #expect(skip(.kept(total: 12), session: s) == nil)
        #expect(skip(.sharedCard, session: s) == nil)
    }

    @Test func anUnknownInstallDateWaits() {
        var s = calmSession
        s.firstSeenAt = nil
        #expect(skip(.sharedCard, session: s) == .tooNew)
    }

    /// The clock moved back to before the first launch: still new.
    @Test func anInstallDateInTheFutureIsStillNew() {
        var s = calmSession
        s.firstSeenAt = now.addingTimeInterval(5 * days)
        #expect(skip(.sharedCard, session: s) == .tooNew)
    }

    /// Devices that used the app before 1.6 are stored as installed at distantPast.
    @Test func upgradedDevicesAreLongInstalled() {
        var s = calmSession
        s.firstSeenAt = .distantPast
        #expect(skip(.kept(total: 5), session: s) == nil)
    }

    @Test func screenshotModeNeverAsks() {
        var demo = calmSession
        demo.isScreenshotMode = true
        #expect(skip(.kept(total: 9), session: demo) == .screenshotMode)
        #expect(skip(.sharedCard, session: demo) == .screenshotMode)
        // Comes first, whatever else is going on.
        demo.firstSeenAt = now
        demo.isBusy = true
        demo.sawPaywall = true
        #expect(skip(.kept(total: 1), session: demo) == .screenshotMode)
    }

    /// 看範例's photo: neither keeping it nor sharing its card is the moment.
    @Test func samplesAreNeverTheMoment() {
        #expect(Policy.keptTrigger(isSample: true, total: 9) == nil)
        #expect(Policy.keptTrigger(isSample: false, total: 9) == .kept(total: 9))
        #expect(Policy.shareTrigger(isSample: true) == nil)
        #expect(Policy.shareTrigger(isSample: false) == .sharedCard)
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

    /// Camera, 連拍, stepping through captures, an editor, a toast or a sheet: wait (ReviewPrompt holds the moment).
    @Test func busyMeansWait() {
        var s = calmSession
        s.isBusy = true
        #expect(skip(.kept(total: 5), session: s) == .busy)
        #expect(skip(.sharedCard, session: s) == .busy)
    }

    // MARK: Counting the museum

    /// Kept artworks only — not samples, not pending captures, not 最近刪除 — or this device's count if larger.
    @Test func theCountLeavesOutSamplesAndTheTrashAndTakesTheLarger() throws {
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        func add(kept: Bool, sample: Bool = false, trashed: Bool = false) {
            let a = Artwork(kind: .flat, child: nil, capturedAt: day(2026, 12, 1), originalImageData: Data([0, 1, 2]))
            a.isKept = kept
            a.isSample = sample
            if trashed { a.deletedAt = day(2026, 12, 20) }
            context.insert(a)
        }
        for _ in 0..<3 { add(kept: true) }
        add(kept: true, sample: true)
        add(kept: true, trashed: true)
        add(kept: false)
        add(kept: false, sample: true)
        try context.save()
        #expect(AppModel.reviewKeptTotal(context: context, deviceCount: 0) == 3)
        #expect(AppModel.reviewKeptTotal(context: context, deviceCount: 2) == 3)
        #expect(AppModel.reviewKeptTotal(context: context, deviceCount: 5) == 5)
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
        var hasScene = true
        var requests = 0
        var notices = 0
    }

    /// `returning`: the device used the app before 1.6 (installed long ago).
    private func makePrompt(_ defaults: UserDefaults, probe: Probe, returning: Bool = true,
                            clock: Date? = nil) -> ReviewPrompt {
        if returning { defaults.set(true, forKey: OnboardingCoordinator.completedKey) }
        let prompt = ReviewPrompt(defaults: defaults, isScreenshotMode: false)
        prompt.version = "1.6.0"
        if let clock { prompt.now = { clock } }
        prompt.isAppBusy = { probe.appBusy }
        prompt.isScreenBusy = { probe.screenBusy }
        prompt.requestReview = {
            guard probe.hasScene else { return false }
            probe.requests += 1
            return true
        }
        prompt.onRequest = { probe.notices += 1 }
        prompt.recordsSkips = { true }
        prompt.start()
        return prompt
    }

    @Test func aNewInstallIsAskedOnlyFromItsThirdDay() {
        let defaults = freshDefaults()
        let probe = Probe()
        let first = makePrompt(defaults, probe: probe, returning: false, clock: now)
        #expect(first.session.firstSeenAt == now)
        #expect(first.attempt(.kept(total: 7)) == false)
        #expect(first.diagnostics.skip == "tooNew")

        // A later launch the next day: still new. Two days after the first launch: may ask.
        let nextDay = makePrompt(defaults, probe: probe, returning: false, clock: now.addingTimeInterval(1 * days))
        #expect(nextDay.session.firstSeenAt == now)
        #expect(nextDay.attempt(.sharedCard) == false)
        let later = makePrompt(defaults, probe: probe, returning: false, clock: now.addingTimeInterval(2 * days))
        #expect(later.attempt(.sharedCard))
        #expect(probe.requests == 1)
    }

    /// Upgrading from 1.5: the tutorial was already done (or skipped as an existing user), so the two days don't apply.
    @Test func upgradingUsersAreNotNew() {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe, returning: true, clock: now)
        #expect(prompt.session.firstSeenAt == .distantPast)
        #expect(prompt.attempt(.kept(total: 5)))
        #expect(probe.requests == 1)
    }

    @MainActor
    final class Counter {
        var count = 0
    }

    /// 1.1 updated straight to 1.6 (no tutorial flag yet), or a launch whose tutorial flag couldn't be read: start()
    /// wrote "first seen now", then 新手教學's launch check found saved work — installed long ago after all.
    @Test func savedWorkAtLaunchMeansLongInstalled() {
        let defaults = freshDefaults()
        let probe = Probe()
        let prompt = makePrompt(defaults, probe: probe, returning: false, clock: now)
        #expect(prompt.session.firstSeenAt == now)
        let onboarding = OnboardingCoordinator(defaults: defaults, demoScenario: nil)
        onboarding.onExistingWork = { prompt.noteExistingWork() }
        onboarding.evaluateAtLaunch(hasExistingWork: true)
        #expect(prompt.session.firstSeenAt == .distantPast)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.firstSeenAt) as? Date == .distantPast)
        #expect(prompt.attempt(.kept(total: 5)))
        #expect(probe.requests == 1)
        // The next launch reads it back.
        let next = makePrompt(defaults, probe: probe, returning: false, clock: now.addingTimeInterval(3600))
        #expect(next.session.firstSeenAt == .distantPast)
    }

    /// A date stored by an earlier launch stays: a new install that has since added a child or an artwork still waits
    /// its two days.
    @Test func savedWorkLeavesAnEarlierFirstSeenAlone() {
        let defaults = freshDefaults()
        let probe = Probe()
        _ = makePrompt(defaults, probe: probe, returning: false, clock: now)   // first launch, nothing saved
        let next = makePrompt(defaults, probe: probe, returning: false, clock: now.addingTimeInterval(3600))
        let onboarding = OnboardingCoordinator(defaults: defaults, demoScenario: nil)
        onboarding.onExistingWork = { next.noteExistingWork() }
        onboarding.evaluateAtLaunch(hasExistingWork: true)
        #expect(next.session.firstSeenAt == now)
        #expect(defaults.object(forKey: ReviewPrompt.Keys.firstSeenAt) as? Date == now)
        #expect(next.attempt(.sharedCard) == false)
        #expect(next.diagnostics.skip == "tooNew")
    }

    /// A fresh install with nothing saved stays new, and screenshot launches never tell the prompt.
    @Test func anEmptyFirstLaunchStaysNew() {
        let defaults = freshDefaults()
        let prompt = makePrompt(defaults, probe: Probe(), returning: false, clock: now)
        let told = Counter()
        let onboarding = OnboardingCoordinator(defaults: defaults, demoScenario: nil)
        onboarding.onExistingWork = { told.count += 1; prompt.noteExistingWork() }
        onboarding.evaluateAtLaunch(hasExistingWork: false)
        #expect(told.count == 0)
        #expect(prompt.session.firstSeenAt == now)

        let demo = OnboardingCoordinator(defaults: freshDefaults(), demoScenario: "home-full")
        demo.onExistingWork = { told.count += 1 }
        demo.evaluateAtLaunch(hasExistingWork: true)
        #expect(told.count == 0)
    }

    @Test func screenshotModeWritesNothingAndNeverAsks() {
        let defaults = freshDefaults()
        let probe = Probe()
        let prompt = ReviewPrompt(defaults: defaults, isScreenshotMode: true)
        prompt.requestReview = { probe.requests += 1; return true }
        prompt.isAppBusy = { false }
        prompt.isScreenBusy = { false }
        prompt.recordsSkips = { true }
        prompt.start()
        prompt.noteNewKeep()
        prompt.noteManualReview()
        #expect(prompt.attempt(.kept(total: 20)) == false)
        prompt.moment(.sharedCard)
        #expect(!prompt.isWaiting)
        #expect(probe.requests == 0)
        for key in [ReviewPrompt.Keys.firstSeenAt, ReviewPrompt.Keys.keptCount, ReviewPrompt.Keys.lastRequestedAt,
                    ReviewPrompt.Keys.lastTrigger, ReviewPrompt.Keys.lastSkip] {
            #expect(defaults.object(forKey: key) == nil)
        }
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
        #expect(probe.notices == 1)
        #expect(prompt.history.lastRequestedVersion == "1.6.0")
        #expect(prompt.history.lastRequestedAt == now)
        #expect(prompt.diagnostics.trigger == "kept:5")
        #expect(prompt.attempt(.sharedCard, at: now.addingTimeInterval(200 * days)) == false)
        #expect(prompt.diagnostics.skip == "askedThisVersion")
        #expect(probe.requests == 1)

        // Next version, a launch later: still 120 days apart.
        let later = makePrompt(defaults, probe: probe)
        later.version = "1.7.0"
        #expect(later.attempt(.sharedCard, at: now.addingTimeInterval(30 * days)) == false)
        #expect(later.attempt(.sharedCard, at: now.addingTimeInterval(121 * days)))
        #expect(later.diagnostics.trigger == "sharedCard")
        #expect(probe.requests == 2)
    }

    /// Settings › 給冰箱美術館評分: recorded like a request, so Apple's prompt doesn't ask again in this version.
    @Test func ratingFromSettingsCountsAsThisVersionsRequest() {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe, clock: now)
        probe.screenBusy = true
        prompt.moment(.sharedCard)
        #expect(prompt.isWaiting)
        prompt.noteManualReview()
        #expect(!prompt.isWaiting)   // a waiting moment ends too
        #expect(prompt.history.lastRequestedVersion == "1.6.0")
        #expect(prompt.history.lastRequestedAt == now)
        #expect(prompt.diagnostics.trigger == ReviewPrompt.manualTrigger)
        probe.screenBusy = false
        #expect(prompt.attempt(.kept(total: 9)) == false)
        #expect(probe.requests == 0)
    }

    /// No active window scene: nothing was requested, so nothing is recorded.
    @Test func noSceneRecordsNothing() {
        let probe = Probe()
        probe.hasScene = false
        let prompt = makePrompt(freshDefaults(), probe: probe)
        #expect(prompt.attempt(.kept(total: 5)) == false)
        #expect(prompt.history == ReviewPromptPolicy.History())
        #expect(prompt.diagnostics.trigger == nil)
        #expect(prompt.diagnostics.skip == ReviewPrompt.Drop.noScene.rawValue)
        #expect(probe.notices == 0)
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
        #expect(prompt.diagnostics.skip == "busy")
        probe.appBusy = false
        prompt.notePaywall()
        #expect(prompt.attempt(.kept(total: 5)) == false)
        #expect(prompt.diagnostics.skip == "sawPaywall")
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
        #expect(prompt.diagnostics.skip == "notEnoughArtworks")
    }

    /// Outside the test tools, skips leave nothing behind.
    @Test func skipsAreRememberedOnlyWithTheTestTools() {
        let defaults = freshDefaults()
        let prompt = makePrompt(defaults, probe: Probe())
        prompt.recordsSkips = { false }
        prompt.moment(.kept(total: 3))
        #expect(defaults.object(forKey: ReviewPrompt.Keys.lastSkip) == nil)
    }

    /// 重設評分紀錄（測試用）: the timing can be tried again on a test device.
    @Test func resetForTestingAllowsAnotherTry() {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        #expect(prompt.attempt(.kept(total: 5)))
        prompt.noteProblem()
        prompt.notePaywall()
        prompt.noteRedeem()
        prompt.resetForTesting()
        #expect(prompt.history == ReviewPromptPolicy.History())
        #expect(prompt.diagnostics == ReviewPrompt.DiagnosticsSnapshot())
        #expect(prompt.attempt(.kept(total: 5)))
        #expect(probe.requests == 2)
    }

    @Test func theTestToolsDescribeEveryCode() {
        let skips: [String] = ["screenshotMode", "tooNew", "notEnoughArtworks", "askedThisVersion", "tooSoon",
                               "recentProblem", "sawPaywall", "redeemedCode", "busy", "timedOut", "interrupted", "noScene"]
        for code in skips {
            #expect(ReviewPrompt.describe(skip: code) != code)
        }
        #expect(ReviewPrompt.describe(skip: "something-else") == "something-else")
        #expect(ReviewPrompt.describe(trigger: "kept:7").contains("7"))
        #expect(ReviewPrompt.describe(trigger: "sharedCard") != "sharedCard")
        #expect(ReviewPrompt.describe(trigger: ReviewPrompt.manualTrigger) != ReviewPrompt.manualTrigger)
    }

    // MARK: ReviewPrompt — waiting for a calm screen

    private func quickTiming(patience: TimeInterval = 10, calmSpan: TimeInterval = 0.1,
                             freeSpan: TimeInterval = 0.1) -> ReviewPrompt.Timing {
        var timing = ReviewPrompt.Timing()
        timing.settleDelay = 0.2
        timing.calmSpan = calmSpan
        timing.freeSpan = freeSpan
        timing.pollInterval = .milliseconds(20)
        timing.keptPatience = patience
        timing.sharePatience = patience
        return timing
    }

    /// Polls (up to `seconds`) until `done` holds.
    private func waitUntil(_ seconds: Double = 5, _ done: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !done() && Date() < end {
            try await Task.sleep(for: .milliseconds(20))
        }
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
        try await waitUntil { probe.requests > 0 }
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
        try await waitUntil { probe.requests > 0 }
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
        try await waitUntil { !prompt.isWaiting }
        #expect(!prompt.isWaiting)
        #expect(probe.requests == 0)
        #expect(prompt.history == ReviewPromptPolicy.History())
        #expect(prompt.diagnostics.skip == ReviewPrompt.Drop.timedOut.rawValue)

        probe.appBusy = false
        prompt.timing = quickTiming()
        prompt.moment(.kept(total: 7))
        try await waitUntil { probe.requests > 0 }
        #expect(probe.requests == 1)
    }

    /// The share sheet closed (the screen was free), then the parent opened the editor or the camera: this moment is
    /// over — no prompt minutes later when they come back.
    @Test func takenAgainAfterBeingFreeEndsTheMoment() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(calmSpan: 3)
        probe.screenBusy = true
        prompt.moment(.sharedCard)
        try await Task.sleep(for: .milliseconds(300))
        probe.screenBusy = false   // the share sheet closed
        try await Task.sleep(for: .milliseconds(200))
        probe.appBusy = true       // an editor opened
        try await waitUntil { !prompt.isWaiting }
        #expect(!prompt.isWaiting)
        #expect(prompt.diagnostics.skip == ReviewPrompt.Drop.interrupted.rawValue)
        probe.appBusy = false
        try await Task.sleep(for: .milliseconds(400))
        #expect(probe.requests == 0)
        #expect(prompt.history == ReviewPromptPolicy.History())
    }

    /// The share sheet handing over to Messages' or Mail's compose screen leaves the screen free for a moment: that
    /// gap (shorter than the free span) isn't "free, then taken again", so the moment keeps waiting and asks once the
    /// compose screen has closed.
    @Test func aShortGapIsNotAnInterruption() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(calmSpan: 0.8, freeSpan: 0.5)
        probe.screenBusy = true    // the share sheet
        prompt.moment(.sharedCard)
        try await Task.sleep(for: .milliseconds(300))
        probe.screenBusy = false   // the share sheet goes away…
        try await Task.sleep(for: .milliseconds(150))
        probe.screenBusy = true    // …and Messages' compose screen comes up
        try await Task.sleep(for: .milliseconds(400))
        #expect(prompt.isWaiting)
        #expect(prompt.diagnostics.skip == nil)
        #expect(probe.requests == 0)
        probe.screenBusy = false   // sent: back in the app
        try await waitUntil { probe.requests > 0 }
        #expect(probe.requests == 1)
        #expect(prompt.diagnostics.skip == nil)
    }

    /// The real free span is about half a second (and shorter than the calm span the request needs).
    @Test func theScreenCountsAsFreeAfterAboutHalfASecond() {
        let timing = ReviewPrompt.Timing()
        #expect(timing.freeSpan == 0.5)
        #expect(timing.freeSpan < timing.calmSpan)
    }

    /// Free for the whole free span, then taken again: over, as before.
    @Test func freeForTheFreeSpanThenTakenEndsTheMoment() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(calmSpan: 3, freeSpan: 0.3)
        probe.screenBusy = true
        prompt.moment(.sharedCard)
        try await Task.sleep(for: .milliseconds(200))
        probe.screenBusy = false
        try await Task.sleep(for: .milliseconds(600))
        probe.appBusy = true       // the camera opened
        try await waitUntil { !prompt.isWaiting }
        #expect(!prompt.isWaiting)
        #expect(prompt.diagnostics.skip == ReviewPrompt.Drop.interrupted.rawValue)
        #expect(probe.requests == 0)
    }

    /// An error toast while the moment waits: no request.
    @Test func anErrorWhileWaitingCancelsIt() async throws {
        let probe = Probe()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        prompt.timing = quickTiming(patience: 2)
        probe.screenBusy = true
        prompt.moment(.kept(total: 5))
        prompt.noteProblem()
        probe.screenBusy = false
        try await waitUntil { !prompt.isWaiting }
        #expect(!prompt.isWaiting)
        #expect(probe.requests == 0)
        #expect(prompt.diagnostics.skip == "recentProblem")
    }

    // MARK: AppModel

    /// An AppModel with its own ReviewPrompt (installed long ago, nothing on screen).
    private func makeApp(probe: Probe) -> (AppModel, ReviewPrompt) {
        let app = AppModel()
        let prompt = makePrompt(freshDefaults(), probe: probe)
        app.reviewPrompt = prompt
        return (app, prompt)
    }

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

    /// 已掛上冰箱！ (or any toast) is never covered by the rating prompt.
    @Test func aToastHoldsThePrompt() {
        let app = AppModel()
        app.show("hello")
        #expect(app.holdsReviewPrompt)
        app.toast = nil
        #expect(!app.holdsReviewPrompt)
    }

    /// Every way the paywall opens goes through AppModel.paywall, which tells the prompt.
    @Test func thePaywallTellsThePrompt() {
        let probe = Probe()
        let (app, prompt) = makeApp(probe: probe)
        #expect(!prompt.session.sawPaywall)
        app.paywall = PaywallRequest(kind: .flat, artworkID: nil, action: .browse)
        #expect(prompt.session.sawPaywall)
        app.paywall = nil
        #expect(prompt.session.sawPaywall)
        #expect(prompt.attempt(.kept(total: 5)) == false)
    }

    @Test func anErrorToastTellsThePrompt() {
        let (app, prompt) = makeApp(probe: Probe())
        app.show("oops", style: .problem)
        #expect(prompt.session.lastProblemAt != nil)
    }

    /// Keeping 看範例's photo is no moment, even with five artworks in the museum.
    @Test func keepingASampleIsNoMoment() throws {
        let probe = Probe()
        let (app, prompt) = makeApp(probe: probe)
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        for _ in 0..<5 {
            let a = Artwork(kind: .flat, child: nil, capturedAt: day(2026, 12, 1), originalImageData: Data([0, 1, 2]))
            a.isKept = true
            context.insert(a)
        }
        let sample = Artwork(kind: .flat, child: nil, capturedAt: day(2026, 12, 2), originalImageData: Data([0, 1, 2]))
        sample.isKept = false
        sample.isSample = true
        context.insert(sample)
        try context.save()

        #expect(app.keep(sample, context: context))
        #expect(!prompt.isWaiting)
        #expect(prompt.diagnostics.skip == nil)   // not even considered
        #expect(prompt.keptCount == 0)            // samples aren't counted either
    }

    /// 全部存到照片 that didn't save everything: a problem, so no prompt for a while.
    @Test func aBatchSaveThatFailsIsAProblem() async throws {
        let (app, prompt) = makeApp(probe: Probe())
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let a = Artwork(kind: .craft, child: nil, capturedAt: day(2026, 12, 1), originalImageData: Data([0, 1, 2]))
        a.isKept = true   // already in the museum: no quota involved
        context.insert(a)
        try context.save()
        // primed: skip the album explanation. The test data can't be exported, so the save fails.
        await app.saveAll([a], context: context, primed: true, addsToSession: false)
        #expect(prompt.session.lastProblemAt != nil)
        #expect(!prompt.isWaiting)
    }
}
