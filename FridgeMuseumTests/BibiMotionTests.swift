import Foundation
import SwiftData
import Testing
@testable import FridgeMuseum

/// 1.6 冰冰動畫: when Bibi may move (Reduce Motion, screenshot runs), which move plays, that every move is over within
/// a second, and the one-time museum milestones (10 / 50 / 100, samples never count).
@MainActor
struct BibiMotionTests {
    /// A private defaults suite per test, so the app's own milestone record is never touched. Remove it when done:
    /// `let (defaults, suite) = freshDefaults(); defer { defaults.removePersistentDomain(forName: suite) }`.
    private func freshDefaults() -> (UserDefaults, String) {
        let name = "bibi-motion-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return (defaults, name)
    }

    private func hint(_ text: String, key: String? = nil, waiting: Bool = false, hop: Int = 0) -> BibiMotion.HintState {
        BibiMotion.HintState(text: text, motionKey: key ?? text, waiting: waiting, hop: hop)
    }

    // MARK: On / off

    @Test func bibiStaysStillWithReduceMotionOrInScreenshots() {
        #expect(BibiMotion.isAllowed(reduceMotion: false, demo: false))
        #expect(!BibiMotion.isAllowed(reduceMotion: true, demo: false))
        #expect(!BibiMotion.isAllowed(reduceMotion: false, demo: true))
        #expect(!BibiMotion.isAllowed(reduceMotion: true, demo: true))
    }

    @Test func unitTestHostIsNotAScreenshotRun() {
        // The test host is launched without -FMDemo: the app's own check follows Reduce Motion alone.
        #expect(!DemoMode.isActive)
        #expect(BibiMotion.isAllowed(reduceMotion: false))
        #expect(!BibiMotion.isAllowed(reduceMotion: true))
    }

    // MARK: Within a second

    @Test func everyMoveIsOverWithinASecond() {
        for length in BibiMotion.Timing.moves {
            #expect(length > 0)
            #expect(length <= 1.0)
        }
        // The whole banner celebration, every combination, from the moment the banner appears.
        for flies in [false, true] {
            for milestone in [false, true] {
                #expect(BibiMotion.Timing.celebrationEnd(flies: flies, milestone: milestone) <= 1.0 + 1e-9)
            }
        }
        // The banner stays up 3.2 s: everything has long finished before it goes.
        #expect(BibiMotion.Timing.celebrationEnd(flies: true, milestone: true) < 3.2)
        // Bibi only wiggles once the print has landed.
        #expect(BibiMotion.Timing.swayStart(flies: true) >= BibiMotion.Timing.flyDelay + BibiMotion.Timing.fly)
        // Breathing: short, and rare.
        #expect(BibiMotion.Timing.breathPause >= 3)
    }

    /// The lengths the review settled on (UI/UX, 12/30).
    @Test func reviewedTimings() {
        #expect(BibiMotion.Timing.flyDelay == 0.2)
        #expect(BibiMotion.Timing.fly == 0.35)
        #expect(BibiMotion.Timing.wave == 0.45)
        #expect(BibiMotion.Timing.breathHalf == 0.5)
        #expect(BibiMotion.breathsPerMessage == 3)
        // The print waits until the banner (a 0.35 s spring) has mostly slid in.
        #expect(BibiMotion.Timing.flyDelay >= BibiMotion.Timing.settleDelay)
    }

    // MARK: Hint line

    @Test func hintLineBouncesWhenItAppearsOrItsMessageChanges() {
        let a = hint("看起來可以了，就存到手機或收進這次。")
        let b = hint("左右拖曳白線，比較前後")
        #expect(BibiMotion.hintMove(from: nil, to: a) == .bounce)
        #expect(BibiMotion.hintMove(from: a, to: b) == .bounce)
        #expect(BibiMotion.hintMove(from: a, to: a) == .none)
    }

    /// Dragging 調整: every re-render changes 「· 已自動清掉 N 個小黑點」 — Bibi mustn't bounce each time.
    @Test func onlyTheSpeckCountChangingIsNoMove() {
        let message = "看起來可以了，就存到手機或收進這次。"
        let three = hint(BibiMotion.joinHint(message, extras: ["已自動清掉 3 個小黑點"], cjk: true), key: message)
        let five = hint(BibiMotion.joinHint(message, extras: ["已自動清掉 5 個小黑點"], cjk: true), key: message)
        let none = hint(message, key: message)
        #expect(three.text != five.text)
        #expect(BibiMotion.hintMove(from: three, to: five) == .none)
        #expect(BibiMotion.hintMove(from: five, to: none) == .none)
        // The brush's 「兩指可以放大、移動」 is an extra too.
        let brush = "塗抹要去掉的背景部分。"
        #expect(BibiMotion.hintMove(from: hint(brush),
                                    to: hint(BibiMotion.joinHint(brush, extras: ["兩指可以放大、移動"], cjk: true), key: brush))
                == .none)
    }

    /// 「冰冰正在整理這張作品…」 lasts a moment and the ready message follows: no move for it (two moves in half a second).
    @Test func waitingTextIsNoMove() {
        let waiting = hint("冰冰正在整理這張作品，請稍等一下。", waiting: true)
        let ready = hint("看起來可以了，就存到手機或收進這次。")
        #expect(BibiMotion.hintMove(from: nil, to: waiting) == .none)
        #expect(BibiMotion.hintMove(from: ready, to: waiting) == .none)
        // Then the ready message: one bounce (or the hop, below).
        #expect(BibiMotion.hintMove(from: waiting, to: ready) == .bounce)
    }

    @Test func readyCaptureHopsEvenWhenTheTextChangesAtTheSameTime() {
        let working = hint("冰冰正在整理這張作品，請稍等一下。", waiting: true)
        let ready = hint("看起來可以了，就存到手機或收進這次。", hop: 1)
        #expect(BibiMotion.hintMove(from: working, to: ready) == .hop)
        #expect(BibiMotion.hintMove(from: ready, to: ready) == .none)
    }

    /// The line reads exactly as before 1.6: extras after 「。」 directly, else 「 · 」 (zh / ja) or a space (en).
    @Test func hintLineJoinsItsExtrasAsBefore() {
        #expect(BibiMotion.joinHint("看起來可以了，就存到手機或收進這次。", extras: ["已自動清掉 3 個小黑點"], cjk: true)
                == "看起來可以了，就存到手機或收進這次。已自動清掉 3 個小黑點")
        #expect(BibiMotion.joinHint("顏料幾乎蓋滿紙，只輕調光線", extras: ["已自動清掉 3 個小黑點"], cjk: true)
                == "顏料幾乎蓋滿紙，只輕調光線 · 已自動清掉 3 個小黑點")
        #expect(BibiMotion.joinHint("Rub over specks.", extras: ["Pinch to zoom", "3 specks removed"], cjk: false)
                == "Rub over specks. Pinch to zoom 3 specks removed")
        #expect(BibiMotion.joinHint("在髒點上塗抹，會塗成白色。只建議用在空白紙面。", extras: ["兩指可以放大、移動", "已自動清掉 2 個小黑點"],
                                    cjk: true)
                == "在髒點上塗抹，會塗成白色。只建議用在空白紙面。兩指可以放大、移動 · 已自動清掉 2 個小黑點")
        #expect(BibiMotion.joinHint("左右拖曳白線，比較前後", extras: [], cjk: true) == "左右拖曳白線，比較前後")
    }

    @Test func breathingOnlyWhileTheLineIsJustAHint() {
        #expect(BibiMotion.mayBreathe(toolOpen: false, comparing: false, pickingParts: false, waiting: false))
        #expect(!BibiMotion.mayBreathe(toolOpen: true, comparing: false, pickingParts: false, waiting: false))   // 裁切／筆刷／調整
        #expect(!BibiMotion.mayBreathe(toolOpen: false, comparing: true, pickingParts: false, waiting: false))   // 比較
        #expect(!BibiMotion.mayBreathe(toolOpen: false, comparing: false, pickingParts: true, waiting: false))   // 選部分
        #expect(!BibiMotion.mayBreathe(toolOpen: false, comparing: false, pickingParts: false, waiting: true))   // 整理中
    }

    // MARK: Banner

    @Test func flyingPrintIsASmallCopy() {
        #expect(BibiMotion.flyThumbnailSize(for: CGSize(width: 2400, height: 1800)) == CGSize(width: 150, height: 113))
        #expect(BibiMotion.flyThumbnailSize(for: CGSize(width: 1536, height: 2048)) == CGSize(width: 113, height: 150))
        // Already small: never enlarged.
        #expect(BibiMotion.flyThumbnailSize(for: CGSize(width: 120, height: 90)) == CGSize(width: 120, height: 90))
        #expect(BibiMotion.flyThumbnailSize(for: .zero) == .zero)
    }

    @Test func bannerIsNarrowOnIPadAndFadesWithReduceMotion() {
        #expect(BibiMotion.bannerMaxWidth(regularWidth: true) == 560)
        #expect(BibiMotion.bannerMaxWidth(regularWidth: false) == nil)   // iPhone: as before
        #expect(BibiMotion.bannerSlidesIn(reduceMotion: false))
        #expect(!BibiMotion.bannerSlidesIn(reduceMotion: true))
    }

    @Test func hopsOnceForAFreshCaptureAndNotOverAProblem() {
        #expect(BibiMotion.hopsWhenReady(isKept: false, notes: [], alreadyHopped: false))
        // Only once per editor.
        #expect(!BibiMotion.hopsWhenReady(isKept: false, notes: [], alreadyHopped: true))
        // Re-editing an artwork already in the museum isn't "拍完".
        #expect(!BibiMotion.hopsWhenReady(isKept: true, notes: [], alreadyHopped: false))
        // Problem notes: no happy hop.
        for note in [ProcessingNote.paperNotFound, .touchesEdge, .cutoutFallback] {
            #expect(!BibiMotion.hopsWhenReady(isKept: false, notes: [note], alreadyHopped: false))
        }
        // Informational notes are fine.
        for note in [ProcessingNote.notWhitePaper, .dotsKeptAsPattern, .autoDroppedEdgeParts] {
            #expect(BibiMotion.hopsWhenReady(isKept: false, notes: [note], alreadyHopped: false))
        }
    }

    // MARK: Confetti

    @Test func confettiIsTheSameEveryTimeAndStaysNearBibi() {
        let pieces = BibiMotion.confetti()
        #expect(pieces == BibiMotion.confetti())
        #expect(pieces == BibiMotion.confettiPieces)
        #expect(pieces.count == 22)
        for p in pieces {
            #expect((0..<BibiMotion.confettiColorCount).contains(p.color))
            #expect((p.dx * p.dx + p.dy * p.dy).squareRoot() <= BibiMotion.confettiReach)
            #expect(p.size > 0)
        }
        // Every brand colour shows up.
        #expect(Set(pieces.map(\.color)).count == BibiMotion.confettiColorCount)
        // Mostly upward, like a party popper.
        #expect(pieces.filter { $0.dy < 0 }.count > pieces.count / 2)
    }

    @Test func confettiStartsAtBibiAndHasFadedOutAtTheEnd() {
        for p in BibiMotion.confettiPieces {
            let start = BibiMotion.confettiPosition(p, t: 0)
            #expect(start.x == 0 && start.y == 0 && start.opacity == 1)
            #expect(BibiMotion.confettiPosition(p, t: 1).opacity == 0)
            #expect(BibiMotion.confettiPosition(p, t: 0.5).opacity == 1)
        }
    }

    // MARK: Museum milestones

    @Test func milestonesAreTenFiftyAndAHundred() {
        #expect(MuseumMilestones.counts == [10, 50, 100])
        #expect(MuseumMilestones.crossed(before: 9, after: 10) == [10])
        #expect(MuseumMilestones.crossed(before: 10, after: 11).isEmpty)
        #expect(MuseumMilestones.crossed(before: 8, after: 55) == [10, 50])
        #expect(MuseumMilestones.toCelebrate(before: 8, after: 55, played: []) == 50)
        #expect(MuseumMilestones.toCelebrate(before: 8, after: 55, played: [50]) == 10)
        #expect(MuseumMilestones.toCelebrate(before: 8, after: 55, played: [10, 50]) == nil)
    }

    /// The banner's English line is "Your museum’s %lldth artwork!": "th" is only right for numbers ending in 0 (10th,
    /// 50th, 100th — not 1st, 2nd, 3rd, 11th…). A new milestone that doesn't end in 0 needs a plural-aware string.
    @Test func everyMilestoneEndsInZero() {
        #expect(!MuseumMilestones.counts.isEmpty)
        for count in MuseumMilestones.counts {
            #expect(count > 0 && count % 10 == 0, "milestone \(count) would read wrong as \(count)th")
        }
    }

    @Test func eachMilestonePlaysOncePerDevice() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // A new museum: nothing until the 10th artwork.
        for n in 0..<9 {
            #expect(MuseumMilestones.record(before: n, after: n + 1, defaults: defaults, demo: false) == nil)
        }
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: false) == 10)
        #expect(MuseumMilestones.hasPlayed(10, defaults: defaults))
        // One deleted and kept again: no second party.
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: false) == nil)
        #expect(MuseumMilestones.record(before: 49, after: 50, defaults: defaults, demo: false) == 50)
        #expect(MuseumMilestones.record(before: 99, after: 100, defaults: defaults, demo: false) == 100)
        #expect(MuseumMilestones.record(before: 100, after: 101, defaults: defaults, demo: false) == nil)
    }

    @Test func keepAllPassingAMilestoneCelebratesItOnce() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MuseumMilestones.record(before: 0, after: 1, defaults: defaults, demo: false) == nil)
        // 全部收進 takes the museum from 8 to 12.
        #expect(MuseumMilestones.record(before: 8, after: 12, defaults: defaults, demo: false) == 10)
        // From 45 straight past 100: one celebration (the biggest), both marked as played.
        #expect(MuseumMilestones.record(before: 45, after: 101, defaults: defaults, demo: false) == 100)
        #expect(MuseumMilestones.hasPlayed(50, defaults: defaults))
        #expect(MuseumMilestones.record(before: 49, after: 50, defaults: defaults, demo: false) == nil)
    }

    @Test func aMuseumAlreadyPastAMilestoneWhenUpdatingGetsNoLateParty() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        // 1.6 installed on a museum of 60: the first keep makes 61 — 10 and 50 are behind it already.
        #expect(MuseumMilestones.record(before: 60, after: 61, defaults: defaults, demo: false) == nil)
        #expect(MuseumMilestones.hasPlayed(10, defaults: defaults))
        #expect(MuseumMilestones.hasPlayed(50, defaults: defaults))
        #expect(!MuseumMilestones.hasPlayed(100, defaults: defaults))
        // A clean-up to 45 and back up to 50: still no party for 50.
        #expect(MuseumMilestones.record(before: 49, after: 50, defaults: defaults, demo: false) == nil)
        // 100 is new.
        #expect(MuseumMilestones.record(before: 99, after: 100, defaults: defaults, demo: false) == 100)
    }

    @Test func screenshotRunsNeverRecordOrCelebrate() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: true) == nil)
        #expect(!MuseumMilestones.hasPlayed(10, defaults: defaults))
        #expect(!defaults.bool(forKey: MuseumMilestones.seededKey))
        // …so a real run later still gets it.
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: false) == 10)
    }

    @Test func nothingWhenTheMuseumDidNotGrow() {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        #expect(MuseumMilestones.record(before: 10, after: 10, defaults: defaults, demo: false) == nil)
        #expect(MuseumMilestones.record(before: 11, after: 10, defaults: defaults, demo: false) == nil)
    }

    @Test func museumCountLeavesOutSamplesPendingAndTrash() throws {
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        func artwork(kept: Bool, sample: Bool = false, trashed: Bool = false) -> Artwork {
            let a = Artwork(kind: .flat, child: nil, capturedAt: Date(), originalImageData: Data([1]))
            a.isKept = kept
            a.isSample = sample
            if trashed { a.deletedAt = Date() }
            context.insert(a)
            return a
        }
        _ = artwork(kept: true)
        _ = artwork(kept: true)
        _ = artwork(kept: true, sample: true)     // 範例
        _ = artwork(kept: false)                  // 還沒收進
        _ = artwork(kept: false, sample: true)    // 範例 opened from the empty fridge
        _ = artwork(kept: true, trashed: true)    // 最近刪除
        try context.save()
        #expect(AppModel.museumCount(context: context) == 2)
    }

    // MARK: Keeping, end to end (AppModel)

    /// In-memory museum with `kept` artworks in it and `pending` captures waiting (this device's), plus a sample that
    /// never counts. The app has the Full Version, so the free quota never stops a keep.
    private func museum(kept: Int, pending: Int, defaults: UserDefaults) throws
        -> (app: AppModel, context: ModelContext, pending: [Artwork], container: ModelContainer) {
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let app = AppModel(milestoneDefaults: defaults)
        app.store.familyAccess.grant()
        func artwork() -> Artwork {
            let a = Artwork(kind: .flat, child: nil, capturedAt: Date(), originalImageData: Data([1]))
            context.insert(a)
            return a
        }
        for _ in 0..<kept { _ = artwork() }
        let sample = artwork()
        sample.isSample = true
        var waiting: [Artwork] = []
        for _ in 0..<pending {
            let a = artwork()
            a.isKept = false
            a.originDeviceID = DeviceIdentity.storedID
            waiting.append(a)
        }
        try context.save()
        return (app, context, waiting, container)
    }

    @Test func keepingTheTenthArtworkCelebratesTen() throws {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let (app, context, pending, container) = try museum(kept: 9, pending: 2, defaults: defaults)
        defer { withExtendedLifetime(container) {} }
        #expect(app.keep(pending[0], context: context))
        #expect(app.toast?.milestone == 10)
        #expect(app.toast?.isCelebration == true)
        #expect(AppModel.museumCount(context: context) == 10)
        // The 11th: an ordinary banner.
        #expect(app.keep(pending[1], context: context))
        #expect(app.toast?.milestone == nil)
        // Recorded in the injected suite only.
        #expect(MuseumMilestones.hasPlayed(10, defaults: defaults))
    }

    @Test func keepAllFromEightToTwelveCelebratesTenOnce() throws {
        let (defaults, suite) = freshDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let (app, context, _, container) = try museum(kept: 8, pending: 4, defaults: defaults)
        defer { withExtendedLifetime(container) {} }
        #expect(app.keepAllPending(child: nil, context: context) == 4)
        #expect(AppModel.museumCount(context: context) == 12)
        #expect(app.toast?.milestone == 10)
        #expect(MuseumMilestones.hasPlayed(10, defaults: defaults))
        #expect(!MuseumMilestones.hasPlayed(50, defaults: defaults))
    }
}
