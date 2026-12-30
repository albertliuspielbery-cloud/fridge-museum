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

    /// The whole chain as the camera runs it, ~8 frames a second: the lens sits at its nearest focus → 「太近了」 at 0.8 s →
    /// switch after the settle time. At 0.5× the camera doesn't watch the lens, so it never switches back by itself.
    @Test func framesToSwitchAndNoBouncingBack() {
        var detector = CloseFocusDetector()
        var rules = CloseUpLensSwitch()
        var lens: CameraLens = .main
        var tooClose = false
        var switchedAt: Double?
        rules.lensChanged(to: .main, now: 0)
        var t = 0.0
        while t < 6 {
            // nearest focus for the first 3 s (too close), then the parent backs away (lens at 0.4, settled)
            let position: Float = t < 3 ? 0 : 0.4
            let signal = lens == .main ? detector.update(lensPosition: position, adjusting: false, now: t) : false
            if lens != .main { detector.reset() }       // not watched at 0.5× (CameraController)
            if signal != tooClose {
                tooClose = signal
                rules.tooCloseChanged(signal, lens: lens)
            }
            if rules.due(lens: lens, busy: false, now: t) == 0 {
                rules.begin()
                lens = .ultraWide
                rules.finished(lens: lens, now: t)
                switchedAt = t
                tooClose = false
            }
            t += 0.125
        }
        let limit = settle
        #expect(switchedAt.map { $0 >= limit && $0 < limit + 0.3 } == true)
        #expect(lens == .ultraWide && rules.count == 1 && rules.isAutomatic)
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
        #expect(model.lens == nil && !model.isSwitchingLens)
        #expect(!model.autoSwitchNotice && !model.showsTooCloseHint)
        let photo = await model.capture()
        #expect(photo == nil)
        #expect(!model.isCapturing)
    }
}
