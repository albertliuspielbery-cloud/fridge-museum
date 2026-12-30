import CoreGraphics
import Foundation

/// 1.6 冰冰動畫: when Bibi may move, which little move plays, and how long each one lasts. No SwiftUI here, so all of
/// it is unit-tested (FridgeMuseumTests/BibiMotionTests.swift); the views are in UI/BibiAnimations.swift.
///
/// The rules the owner agreed to (DECISIONS 四之六, "不影響使用"):
/// - every move is over within a second; nothing waits for it (no button held, no navigation or save delayed);
/// - it never pushes other views around: offset / scale / rotation / opacity / overlays only;
/// - it plays only after the thing it is about is done (preview ready, card shown, artwork kept);
/// - with Reduce Motion on it doesn't play at all; it makes no sound;
/// - it never plays in the screenshot / UI-test runs (DemoMode), so ReadyMarker never waits on a moving screen;
/// - it only moves Bibi poses already in the asset catalog (no new art).
enum BibiMotion {
    /// Bibi may move: Reduce Motion is off and this isn't a screenshot / UI-test launch.
    static func isAllowed(reduceMotion: Bool, demo: Bool) -> Bool {
        !reduceMotion && !demo
    }

    /// Same, for the running app (DemoMode = the screenshot UI tests' `-FMDemo` launches; never in Release builds).
    static func isAllowed(reduceMotion: Bool) -> Bool {
        isAllowed(reduceMotion: reduceMotion, demo: DemoMode.isActive)
    }

    // MARK: Timing

    /// Lengths in seconds. Each single move is ≤ 1 s, and the whole banner celebration ends ≤ 1 s after it appears.
    enum Timing {
        /// BibiHint: the small bounce (appears / text changes) and the hop (capture ready) share one shape.
        static let hint = 0.55
        /// BibiHint breathing: a pause, then 3 % taller (and back, the same again). At most `breathsPerMessage`
        /// breaths after each new message, and none while a tool, 比較 or part picking is open.
        static let breathHalf = 0.5
        static let breathPause = 4.5
        /// KindAdviceBanner: the icon turns into bibi-think, tilts its head twice and turns back.
        static let think = 0.95
        /// 已掛上冰箱！ banner. The print waits until the banner has mostly slid in, then flies into Bibi.
        static let flyDelay = 0.2
        static let fly = 0.35
        /// Without a print, Bibi starts once the banner has mostly slid in.
        static let settleDelay = 0.2
        /// Bibi's little wiggle after a keep / save, or the wave at a museum milestone.
        static let wiggle = 0.4
        static let wave = 0.45
        /// Milestone confetti, alongside.
        static let confettiDelay = 0.2
        static let confetti = 0.8

        /// When Bibi starts moving in the banner (after the print has landed, if there is one).
        static func swayStart(flies: Bool) -> Double {
            flies ? flyDelay + fly : settleDelay
        }

        /// When the last part of the banner celebration ends, from the moment the banner appears.
        static func celebrationEnd(flies: Bool, milestone: Bool) -> Double {
            let sway = swayStart(flies: flies) + (milestone ? wave : wiggle)
            let confettiEnd = milestone ? confettiDelay + confetti : 0
            return max(sway, confettiEnd)
        }

        /// Every single move, for the "within a second" test.
        static let moves: [Double] = [hint, breathHalf * 2, think, flyDelay + fly, wiggle, wave, confetti]
    }

    // MARK: Hint line (BibiHint)

    /// What the hint line shows. Bibi only reacts to the main message (`motionKey`): the extras at the end of the line
    /// (「· 已自動清掉 N 個小黑點」 changing as 調整 re-renders, 「兩指可以放大、移動」) never make Bibi move.
    struct HintState: Equatable, Sendable {
        /// The whole line as shown (message + extras).
        var text: String
        /// The main message, without the extras.
        var motionKey: String
        /// 「冰冰正在整理這張作品…」 (no preview yet): no move — the ready message follows within a moment.
        var waiting: Bool
        /// The editor's "capture ready" counter.
        var hop: Int
    }

    enum HintMove: Equatable, Sendable {
        case none
        /// A small bounce: the hint line appeared or says something new.
        case bounce
        /// A happy hop: the capture is ready (看起來可以了…).
        case hop
    }

    /// nil `old`: the hint line just appeared.
    static func hintMove(from old: HintState?, to new: HintState) -> HintMove {
        if new.waiting { return .none }
        guard let old else { return .bounce }
        if new.hop != old.hop { return .hop }
        return new.motionKey == old.motionKey ? .none : .bounce
    }

    /// The line as shown: the main message, then each extra — after 「。」 directly, else with 「 · 」 in Chinese and
    /// Japanese, with a space in English (as the editor always joined them).
    static func joinHint(_ message: String, extras: [String], cjk: Bool) -> String {
        var line = message
        for extra in extras {
            if cjk {
                if !line.hasSuffix("。") { line += " · " }
            } else {
                line += " "
            }
            line += extra
        }
        return line
    }

    /// Breaths after each new main message, then Bibi stays still until the message changes.
    static let breathsPerMessage = 3

    /// Bibi breathes only while the hint line is just a hint: not while 裁切 / 筆刷 / 調整, 比較 or part picking is open
    /// (the parent is working), nor while the preview is still on its way.
    static func mayBreathe(toolOpen: Bool, comparing: Bool, pickingParts: Bool, waiting: Bool) -> Bool {
        !toolOpen && !comparing && !pickingParts && !waiting
    }

    // MARK: Editor: capture ready

    /// Notes that say something went wrong: Bibi doesn't hop over 找不到紙的邊 / 可能被切到 / 沒能分開.
    static let problemNotes: Set<ProcessingNote> = [.paperNotFound, .touchesEdge, .cutoutFallback]

    /// The editor's first finished preview of a capture (not an artwork already in the museum being edited again):
    /// Bibi hops once, unless the hint line is about a problem. Decided once, at that first preview.
    static func hopsWhenReady(isKept: Bool, notes: [ProcessingNote], alreadyHopped: Bool) -> Bool {
        !alreadyHopped && !isKept && !notes.contains { problemNotes.contains($0) }
    }

    // MARK: 已掛上冰箱！ banner

    /// The kept artwork's preview is shrunk to this before it goes into the banner (long edge 150 px, never enlarged),
    /// so the toast never holds the editor's full-size preview.
    static let flyThumbnailEdge = 150.0

    static func flyThumbnailSize(for size: CGSize) -> CGSize {
        let long = max(size.width, size.height)
        guard long > flyThumbnailEdge, size.width > 0, size.height > 0 else { return size }
        let k = flyThumbnailEdge / long
        return CGSize(width: (size.width * k).rounded(), height: (size.height * k).rounded())
    }

    /// iPad (regular width): the banner is at most 560 pt wide, centred; iPhone (and narrow Split View): full width.
    static func bannerMaxWidth(regularWidth: Bool) -> CGFloat? {
        regularWidth ? 560 : nil
    }

    /// The banner slides down from the top; with Reduce Motion it fades in instead.
    static func bannerSlidesIn(reduceMotion: Bool) -> Bool {
        !reduceMotion
    }

    // MARK: Milestone confetti

    /// One confetti piece: where it ends up (points from Bibi's centre, before gravity), its size, brand colour index,
    /// shape and spin.
    struct ConfettiPiece: Equatable, Sendable {
        var dx: Double
        var dy: Double
        var size: Double
        var color: Int
        var round: Bool
        var spin: Double
    }

    /// The brand colours the confetti uses (Palette.red, orange, yellow, blue, green, pink, purple).
    static let confettiColorCount = 7
    /// How far a piece may fly (it stays around the banner).
    static let confettiReach = 100.0

    /// Always the same pieces (a fixed seed): mostly up and to the sides, like a little party popper behind Bibi.
    static func confetti(count: Int = 22) -> [ConfettiPiece] {
        var state: UInt64 = 0x5EED_B1B1_F00D
        func next() -> Double {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(state >> 11) / Double(UInt64(1) << 53)
        }
        return (0..<count).map { i in
            // Spread over 250°, centred straight up (−90°).
            let angle = (-90 + (next() - 0.5) * 250) * .pi / 180
            let distance = 48 + next() * 46
            return ConfettiPiece(dx: cos(angle) * distance, dy: sin(angle) * distance,
                                 size: 4.5 + next() * 3, color: i % confettiColorCount,
                                 round: i % 3 == 0, spin: (next() - 0.5) * 540)
        }
    }

    static let confettiPieces = confetti()

    /// A piece at progress `t` (0…1): eased out along its path, gravity pulls it down a little, fades at the end.
    static func confettiPosition(_ p: ConfettiPiece, t: Double) -> (x: Double, y: Double, opacity: Double, angle: Double) {
        let t = min(max(t, 0), 1)
        let eased = 1 - pow(1 - t, 3)
        let opacity = t >= 1 ? 0 : t < 0.6 ? 1 : max(0, 1 - (t - 0.6) / 0.4)
        return (p.dx * eased, p.dy * eased + 30 * t * t, opacity, p.spin * t)
    }
}

/// 美術館第 10、50、100 件 (samples, captures not kept yet and the trash never count): a one-time confetti + Bibi
/// waving in the 已掛上冰箱！ banner. Remembered per device in UserDefaults, so each milestone plays once.
enum MuseumMilestones {
    static let counts = [10, 50, 100]
    /// The milestones already celebrated (or passed) on this device.
    static let playedKey = "bibiMilestonesPlayed"
    /// Set at the first keep after 1.6: milestones the museum had already passed then count as played.
    static let seededKey = "bibiMilestonesSeeded"

    /// The milestones the museum passed growing from `before` to `after` artworks.
    static func crossed(before: Int, after: Int) -> [Int] {
        counts.filter { before < $0 && $0 <= after }
    }

    /// The milestone to celebrate (the highest one passed that hasn't played yet), or nil.
    static func toCelebrate(before: Int, after: Int, played: Set<Int>) -> Int? {
        crossed(before: before, after: after).filter { !played.contains($0) }.max()
    }

    /// Call when the museum grew from `before` to `after` because the parent kept / saved artworks. Returns the
    /// milestone to celebrate now and remembers every milestone passed (one celebration even when 全部收進 passes two).
    /// The first time (1.6 installed on a museum that already has artworks), milestones the museum was already past
    /// count as played: no late parties. Nothing at all in screenshot / UI-test runs (`demo`).
    static func record(before: Int, after: Int, defaults: UserDefaults, demo: Bool) -> Int? {
        guard !demo, after > before else { return nil }
        var played = Set(defaults.array(forKey: playedKey) as? [Int] ?? [])
        if !defaults.bool(forKey: seededKey) {
            played.formUnion(counts.filter { $0 <= before })
            defaults.set(true, forKey: seededKey)
        }
        let celebrate = toCelebrate(before: before, after: after, played: played)
        played.formUnion(crossed(before: before, after: after))
        defaults.set(played.sorted(), forKey: playedKey)
        return celebrate
    }

    /// Whether this milestone has already played on this device.
    static func hasPlayed(_ milestone: Int, defaults: UserDefaults) -> Bool {
        (defaults.array(forKey: playedKey) as? [Int] ?? []).contains(milestone)
    }
}
