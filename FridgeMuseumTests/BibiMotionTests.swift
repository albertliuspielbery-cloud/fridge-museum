import Foundation
import SwiftData
import Testing
@testable import FridgeMuseum

/// 1.6 冰冰動畫: when Bibi may move (Reduce Motion, screenshot runs), which move plays, that every move is over within
/// a second, and the one-time museum milestones (10 / 50 / 100, samples never count).
@MainActor
struct BibiMotionTests {
    /// A private defaults suite per test, so the app's own milestone record is never touched.
    private func freshDefaults() -> UserDefaults {
        let name = "bibi-motion-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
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
        // Bibi only wiggles once the print has landed in her.
        #expect(BibiMotion.Timing.swayStart(flies: true) >= BibiMotion.Timing.flyDelay + BibiMotion.Timing.fly)
        // Breathing: short, and rare.
        #expect(BibiMotion.Timing.breathPause >= 3)
    }

    // MARK: Hint line

    @Test func hintLineBouncesWhenItAppearsOrChanges() {
        let a = BibiMotion.HintState(text: "冰冰正在整理這張作品，請稍等一下。", hop: 0)
        let b = BibiMotion.HintState(text: "左右拖曳白線，比較前後", hop: 0)
        #expect(BibiMotion.hintMove(from: nil, to: a) == .bounce)
        #expect(BibiMotion.hintMove(from: a, to: b) == .bounce)
        #expect(BibiMotion.hintMove(from: a, to: a) == .none)
    }

    @Test func readyCaptureHopsEvenWhenTheTextChangesAtTheSameTime() {
        let working = BibiMotion.HintState(text: "冰冰正在整理這張作品，請稍等一下。", hop: 0)
        let ready = BibiMotion.HintState(text: "看起來可以了，就存到手機或收進這次。", hop: 1)
        #expect(BibiMotion.hintMove(from: working, to: ready) == .hop)
        #expect(BibiMotion.hintMove(from: ready, to: ready) == .none)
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

    @Test func eachMilestonePlaysOncePerDevice() {
        let defaults = freshDefaults()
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
        let defaults = freshDefaults()
        #expect(MuseumMilestones.record(before: 0, after: 1, defaults: defaults, demo: false) == nil)
        // 全部收進 takes the museum from 8 to 12.
        #expect(MuseumMilestones.record(before: 8, after: 12, defaults: defaults, demo: false) == 10)
        // From 45 straight past 100: one celebration (the biggest), both marked as played.
        #expect(MuseumMilestones.record(before: 45, after: 101, defaults: defaults, demo: false) == 100)
        #expect(MuseumMilestones.hasPlayed(50, defaults: defaults))
        #expect(MuseumMilestones.record(before: 49, after: 50, defaults: defaults, demo: false) == nil)
    }

    @Test func aMuseumAlreadyPastAMilestoneWhenUpdatingGetsNoLateParty() {
        let defaults = freshDefaults()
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
        let defaults = freshDefaults()
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: true) == nil)
        #expect(!MuseumMilestones.hasPlayed(10, defaults: defaults))
        #expect(!defaults.bool(forKey: MuseumMilestones.seededKey))
        // …so a real run later still gets it.
        #expect(MuseumMilestones.record(before: 9, after: 10, defaults: defaults, demo: false) == 10)
    }

    @Test func nothingWhenTheMuseumDidNotGrow() {
        let defaults = freshDefaults()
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
}
