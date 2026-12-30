import Foundation
import Testing
@testable import FridgeMuseum

/// fix/v16-camera: phones with an ultra-wide open at 1× (depth) and move to 0.5× by themselves when 1× is too close.
/// The switch itself only runs on a real camera (checked on the device); these cover the rules (`CloseUpLensSwitch`,
/// alone and fed by `CloseFocusDetector` like the camera does), the capture log line, and a camera that isn't running.
struct CloseUpLensSwitchTests {
    private let settle = CloseUpLensSwitch.settle

    /// Where the camera opens: 1× on phones with the choice; iPads and phones without depth at 1× get no choice.
    @Test func phonesWithTheChoiceOpenAtOneX() {
        let zooms = LensZooms(ultraWide: 1, main: 2)
        let choice = DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                                   zoomRanges: [2.0...2.0])
        #expect(choice == zooms)
        let start = DepthCapturePolicy.startLens(testsUltraWide: false)
        #expect(start == .main && choice?.zoom(for: start) == 2)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: [2.0...2.0], zoom: 2) == .enabled)
        // iPad, and a phone whose depth isn't at 1×: no choice, the camera's own view as in 1.4
        #expect(DepthCapturePolicy.lensChoice(isPhone: false, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                              zoomRanges: [2.0...2.0]) == nil)
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: false, hasDepthFormats: true,
                                              zoomRanges: [2.0...2.0]) == nil)
        // a wide + telephoto camera (no ultra-wide) has no 0.5× to go to
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: false, switchOver: [2], minZoom: 1, maxZoom: 10) == nil)
    }

    @Test func tooCloseAtOneXSwitchesOnceSettled() {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 10)
        #expect(s.due(lens: .main, busy: false, now: 10.5) == nil)     // nothing armed
        s.tooCloseChanged(true, lens: .main)
        #expect(s.armed)
        #expect(s.due(lens: .main, busy: false, now: 12) == 0)
        s.begin()
        #expect(!s.armed)
        #expect(s.due(lens: .main, busy: false, now: 12) == nil)       // one switch per 「太近了」
        let landed = s.finished(lens: .ultraWide, now: 12.2)
        #expect(landed)
        #expect(s.isAutomatic && s.count == 1 && s.mainSince == nil)
    }

    /// Right after the camera opens (or the parent taps 1) a 「太近了」 waits for the settle time, then switches.
    @Test func noSwitchInTheFirstMomentAtOneX() throws {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 0)
        s.tooCloseChanged(true, lens: .main)
        let wait = try #require(s.due(lens: .main, busy: false, now: 0.85))
        #expect(abs(wait - (settle - 0.85)) < 1e-9)
        #expect(s.due(lens: .main, busy: false, now: settle) == 0)
        // the settle time counts from when 1× began, not from each call
        s.lensChanged(to: .main, now: 0.9)
        #expect(s.due(lens: .main, busy: false, now: settle) == 0)
    }

    /// A photo, a switch under way or a paused camera: the switch waits, then happens if it is still too close.
    @Test func busyCameraWaits() {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 0)
        s.tooCloseChanged(true, lens: .main)
        #expect(s.due(lens: .main, busy: true, now: 5) == nil)
        #expect(s.armed)                                          // still waiting
        #expect(s.due(lens: .main, busy: false, now: 5.3) == 0)  // the photo is done
        // the parent backed away while the photo was being taken: nothing to do
        s.tooCloseChanged(false, lens: .main)
        #expect(s.due(lens: .main, busy: false, now: 5.4) == nil)
    }

    /// A 「太近了」 from a frame before the switch to 0.5× arrives late: it must not arm anything.
    @Test func lateSignalAtUltraWideIsIgnored() {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .ultraWide, now: 0)
        s.tooCloseChanged(true, lens: .ultraWide)
        #expect(!s.armed)
        #expect(s.due(lens: .ultraWide, busy: false, now: 5) == nil)
        // no lens choice at all (iPad, single lens): never
        var none = CloseUpLensSwitch()
        none.lensChanged(to: nil, now: 0)
        none.tooCloseChanged(true, lens: nil)
        #expect(none.due(lens: nil, busy: false, now: 5) == nil)
    }

    /// A camera that refused 0.5× isn't asked again for the same 「太近了」 (Bibi says 「退後一點或點 .5」); a new one tries again.
    @Test func refusedSwitchIsNotRetriedInALoop() {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 0)
        s.tooCloseChanged(true, lens: .main)
        #expect(s.due(lens: .main, busy: false, now: 2) == 0)
        s.begin()
        let landed = s.finished(lens: .main, now: 2.2)
        #expect(!landed)
        #expect(!s.isAutomatic && s.count == 0)
        #expect(s.due(lens: .main, busy: false, now: 3) == nil)
        s.tooCloseChanged(false, lens: .main)
        s.tooCloseChanged(true, lens: .main)
        #expect(s.due(lens: .main, busy: false, now: 6) == 0)
    }

    /// At 0.5× (automatic) it stays; the parent's 1 goes back, and a new 「太近了」 there switches again after the settle.
    @Test func parentsTapOnOneAndThenTooCloseAgain() throws {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 0)
        s.tooCloseChanged(true, lens: .main)
        s.begin()
        s.finished(lens: .ultraWide, now: 1.2)
        // the signal goes away at 0.5× (not watched there): nothing switches back
        s.tooCloseChanged(false, lens: .ultraWide)
        #expect(s.due(lens: .ultraWide, busy: false, now: 30) == nil && s.isAutomatic)
        // the parent taps 1
        s.parentChose(.main, now: 40)
        #expect(!s.isAutomatic && s.mainSince == 40)
        s.tooCloseChanged(true, lens: .main)                       // still too close, seen afresh 0.8 s later
        let wait = try #require(s.due(lens: .main, busy: false, now: 40.85))
        #expect(wait > 0)
        #expect(s.due(lens: .main, busy: false, now: 40 + settle) == 0)
        s.begin()
        s.finished(lens: .ultraWide, now: 41.2)
        #expect(s.isAutomatic && s.count == 2)
        // the parent taps 0.5 themselves: their choice, not automatic
        s.parentChose(.main, now: 50)
        s.parentChose(.ultraWide, now: 51)
        #expect(!s.isAutomatic && s.mainSince == nil && !s.armed)
    }

    /// The camera and CameraModel as one loop, ~8 frames a second from t = 0 (the camera opens at 1×): the detector's
    /// 「太近了」, the switching signal (`switchesLens` and whether 0.5× focuses closer), the rules. Returns when it switched
    /// (nil: never), the lens at the end, and whether the hint 「太近了，退後一點或點 .5」 showed at some point.
    private func run(until end: Double, ultraWideHelps: Bool = true,
                     lensAt: (Double) -> (position: Float, adjusting: Bool))
        -> (switchedAt: Double?, lens: CameraLens, rules: CloseUpLensSwitch, hinted: Bool) {
        var detector = CloseFocusDetector()
        var rules = CloseUpLensSwitch()
        var lens: CameraLens = .main
        var tooClose = false, switches = false, hinted = false
        var switchedAt: Double?
        rules.lensChanged(to: .main, now: 0)
        var i = 0
        while Double(i) * 0.125 < end {
            let t = Double(i) * 0.125
            i += 1
            var signal = false, signalSwitches = false
            if lens == .main {
                let reading = lensAt(t)
                signal = detector.update(lensPosition: reading.position, adjusting: reading.adjusting, now: t)
                signalSwitches = signal && detector.switchesLens && ultraWideHelps
            } else {
                detector.reset()      // not watched at 0.5× (CameraController)
            }
            if signal != tooClose || signalSwitches != switches {
                tooClose = signal
                switches = signalSwitches
                rules.tooCloseChanged(signalSwitches, lens: lens)
            }
            if tooClose && lens == .main && !rules.armed { hinted = true }
            if rules.due(lens: lens, busy: false, now: t) == 0 {
                rules.begin()
                lens = .ultraWide
                rules.finished(lens: lens, now: t)
                switchedAt = t
                tooClose = false
                switches = false
            }
        }
        return (switchedAt, lens, rules, hinted)
    }

    /// The lens sits at its nearest focus from the start: 「太近了」 after the start-up second + 0.8 s → switch at once
    /// (the settle time is over by then). At 0.5× the camera doesn't watch the lens, so backing away later never
    /// switches back by itself.
    @Test func framesToSwitchAndNoBouncingBack() {
        let r = run(until: 6) { t in (position: t < 3 ? 0 : 0.4, adjusting: false) }
        let earliest = CloseFocusDetector.warmUp + CloseFocusDetector.pinnedFor
        #expect(r.switchedAt.map { $0 >= earliest && $0 < earliest + 0.3 } == true)
        #expect(r.lens == .ultraWide && r.rules.count == 1 && r.rules.isAutomatic)
        #expect(!r.hinted)
    }

    /// Too close a while after opening (no start-up second then): the switch comes 0.8 s after the lens hits its limit.
    @Test func tooCloseLaterSwitchesAfterPointEightSeconds() {
        let r = run(until: 8) { t in (position: t < 4 ? 0.4 : 0, adjusting: false) }
        #expect(r.switchedAt.map { $0 >= 4 + CloseFocusDetector.pinnedFor && $0 < 4 + CloseFocusDetector.pinnedFor + 0.3 } == true)
    }

    /// fix/v16-camera review: hunting with the lens well out (white on white, a dim room) only hints — the camera
    /// stays at 1× with its depth. Hunting near the limit switches.
    @Test func huntingFarOutHintsAndStaysAtOneX() {
        let far = run(until: 8) { _ in (position: 0.4, adjusting: true) }
        #expect(far.switchedAt == nil && far.lens == .main && far.hinted)
        let near = run(until: 8) { _ in (position: 0.1, adjusting: true) }
        let earliest = CloseFocusDetector.warmUp + CloseFocusDetector.huntingFor
        #expect(near.switchedAt.map { $0 >= earliest && $0 < earliest + 0.3 } == true)
    }

    /// fix/v16-camera review: where 0.5× doesn't focus closer (the fixed-focus ultra-wide of iPhone 11–15, not Pro),
    /// 1× too close only hints.
    @Test func noSwitchWhereTheUltraWideDoesNotFocusCloser() {
        let r = run(until: 6, ultraWideHelps: false) { _ in (position: 0, adjusting: false) }
        #expect(r.switchedAt == nil && r.lens == .main && r.hinted)
    }

    @Test func ultraWideMustFocusCloserThanTheMainLens() {
        // 13 Pro and later (ultra-wide macro ~2 cm), 16 / 16 Plus and later non-Pro (autofocus ultra-wide)
        #expect(CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: 20, ultraWideAutoFocus: true, mainMinMM: 200))
        // fixed-focus ultra-wide (iPhone 11–15, not Pro): never, whatever it reports
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: 20, ultraWideAutoFocus: false, mainMinMM: 200))
        // not closer, or unknown (-1, missing)
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: 200, ultraWideAutoFocus: true, mainMinMM: 200))
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: 250, ultraWideAutoFocus: true, mainMinMM: 150))
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: -1, ultraWideAutoFocus: true, mainMinMM: 200))
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: 20, ultraWideAutoFocus: true, mainMinMM: -1))
        #expect(!CloseUpLensSwitch.ultraWideFocusesCloser(ultraWideMinMM: nil, ultraWideAutoFocus: true, mainMinMM: 200))
    }

    /// fix/v16-camera review: back from a pause at 1×, the settle time starts again (an armed switch waits for it).
    @Test func pauseRestartsTheSettleTime() throws {
        var s = CloseUpLensSwitch()
        s.lensChanged(to: .main, now: 0)
        s.tooCloseChanged(true, lens: .main)
        #expect(s.due(lens: .main, busy: true, now: 5) == nil)     // paused
        s.restartSettle(now: 30)
        #expect(s.mainSince == 30)
        let wait = try #require(s.due(lens: .main, busy: false, now: 30.2))
        #expect(abs(wait - (settle - 0.2)) < 1e-9)
        #expect(s.due(lens: .main, busy: false, now: 30 + settle) == 0)
        // at 0.5× there is nothing to restart
        var u = CloseUpLensSwitch()
        u.lensChanged(to: .ultraWide, now: 0)
        u.restartSettle(now: 30)
        #expect(u.mainSince == nil)
    }

    /// fix/v16-camera review: a flashlight that a lens switch blinks off isn't taken for the system switching it off.
    /// CameraModel skips the device's reports during the switch and then calls `applied` with what the switch left;
    /// TorchState's settle time covers the hardware's lag after that.
    @Test func flashlightSurvivesALensSwitch() {
        var torch = TorchState()
        _ = torch.toggle(available: true, now: 0)
        torch.applied(true, now: 0.1)
        // the switch at 10 s put it back on (CameraController.switchLens)
        torch.applied(true, now: 10.3)
        let lagging = torch.deviceReported(active: false, available: true, now: 10.6)
        #expect(!lagging && torch.wanted)
        // a real system switch-off later still counts
        let off = torch.deviceReported(active: false, available: true, now: 12)
        #expect(off && !torch.wanted)
        // the system refused to light it again after the switch: shown off
        var refused = TorchState()
        _ = refused.toggle(available: true, now: 0)
        refused.applied(false, now: 10.3)
        #expect(!refused.wanted)
    }

    /// Ordinary focusing at 1× (a sheet at 30 cm, the lens moving now and then) never switches.
    @Test func ordinaryFocusingStaysAtOneX() {
        var detector = CloseFocusDetector()
        var rules = CloseUpLensSwitch()
        rules.lensChanged(to: .main, now: 0)
        var t = 0.0
        var tooClose = false
        while t < 10 {
            let on = detector.update(lensPosition: 0.35, adjusting: Int(t * 8) % 12 < 4, now: t)
            if on != tooClose {
                tooClose = on
                rules.tooCloseChanged(on, lens: .main)
            }
            #expect(rules.due(lens: .main, busy: false, now: t) == nil)
            t += 0.125
        }
    }

    @Test func captureLogSaysAutomaticUltraWide() throws {
        var r = CaptureRecord()
        r.date = Date(timeIntervalSinceReferenceDate: 4000)
        r.zoom = 1
        r.lens = CameraLens.ultraWide.rawValue
        #expect(!r.summary.contains("auto .5"))
        r.autoUltraWide = true
        #expect(r.summary.contains("zoom 1.0 (0.5×) auto .5"))
        let back = try JSONDecoder().decode(CaptureRecord.self, from: JSONEncoder().encode(r))
        #expect(back == r)
        // logs written before fix/v16-camera have no such key
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as? [String: Any])
        json.removeValue(forKey: "autoUltraWide")
        let old = try JSONDecoder().decode(CaptureRecord.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(old.autoUltraWide == nil && old.lens == CameraLens.ultraWide.rawValue)
    }

    /// A camera that isn't running: no lens change, no photo, no hints.
    @MainActor @Test func aCameraThatIsNotRunningDoesNothing() async {
        let model = CameraModel()
        model.setLens(.ultraWide)
        #expect(model.lens == nil && !model.isSwitchingLens && !model.isActive)
        #expect(!model.autoSwitchNotice && !model.showsTooCloseHint)
        let photo = await model.capture()
        #expect(photo == nil)
        #expect(!model.isCapturing)
    }
}
