import Foundation

/// 1.5: what the camera frames on a phone's multi-lens camera (dual-wide / triple, whose zoom 1.0 is the ultra-wide).
enum CameraLens: String, Sendable, Equatable {
    /// The 0.5× ultra-wide view (zoom 1.0): iOS moves to the ultra-wide for close-ups (macro), and big sheets fit;
    /// usually no depth there. Where the camera goes by itself when 1× is too close (fix/v16-camera), or the parent's tap.
    case ultraWide
    /// The 1× main (wide) lens (the first switch-over zoom, 2.0 on current iPhones): where depth comes, and where the
    /// camera opens again since fix/v16-camera. With depth on iOS stays on the main lens, which can't focus as close.
    case main
}

/// The two zoom factors of `CameraLens` on one device.
struct LensZooms: Sendable, Equatable {
    var ultraWide: Double
    var main: Double

    func zoom(for lens: CameraLens) -> Double { lens == .main ? main : ultraWide }
}

/// 1.5: whether the camera may deliver depth with each photo, and where it starts. Pure (unit-tested);
/// CameraController feeds it what the device reports.
///
/// Phones whose camera is a dual-wide or triple virtual device and deliver depth at 1× (Apple's depth on these comes
/// from the main lens paired with the ultra-wide, only at fixed zoom factors) offer 0.5× / 1× in the camera. They open
/// at 1× (depth: the flat-vs-craft check is right almost every time with it, and has to ask from photo cues without it).
/// History: fix/camera-1x (12/8) opened at 1×; fix/kind-realdata (12/9) went back to 0.5× because at 1× with depth on
/// iOS keeps the main lens for close-ups, which can't focus that close. fix/v16-camera opens at 1× again and moves to
/// 0.5× by itself when the lens is stuck at its nearest focus (`CloseFocusDetector` → `CloseUpLensSwitch`). iPads,
/// single-lens phones and devices without depth at 1× keep the camera's own view (zoom 1.0) and no choice, exactly as
/// in 1.4.
enum DepthCapturePolicy {
    enum Reason: String, Sendable, Equatable {
        case enabled
        /// AVCapturePhotoOutput.isDepthDataDeliverySupported is false (single-lens phones such as SE / 16e, most iPads).
        case outputUnsupported
        /// The active format has no depth formats.
        case noDepthFormats
        /// A multi-lens (virtual) device delivers depth only at some zoom factors; the current one (0.5×) is not among them.
        case zoomOutsideDepthRange
    }

    static func decide(outputSupported: Bool, hasDepthFormats: Bool, isVirtual: Bool,
                       zoomRanges: [ClosedRange<Double>], zoom: Double) -> Reason {
        guard outputSupported else { return .outputUnsupported }
        guard hasDepthFormats else { return .noDepthFormats }
        guard zoomAllowsDepth(zoom, ranges: zoomRanges, isVirtual: isVirtual) else { return .zoomOutsideDepthRange }
        return .enabled
    }

    /// The zoom factor is inside one of the depth ranges (`supportedVideoZoomRangesForDepthDataDelivery`). A virtual
    /// device that lists none gets no depth (conservative); a single physical lens has no such limit.
    static func zoomAllowsDepth(_ zoom: Double, ranges: [ClosedRange<Double>], isVirtual: Bool) -> Bool {
        if ranges.isEmpty { return !isVirtual }
        return ranges.contains { zoom >= $0.lowerBound - 0.001 && zoom <= $0.upperBound + 0.001 }
    }

    /// 0.5× and 1× on a virtual device whose zoom 1.0 is the ultra-wide (`ultraWideBase`: dual-wide, triple): 1.0 and
    /// the first switch-over factor. nil for a single lens, a wide + telephoto pair (its 1.0 is already the main
    /// lens), or factors outside what the device allows right now.
    static func lensZooms(ultraWideBase: Bool, switchOver: [Double], minZoom: Double, maxZoom: Double) -> LensZooms? {
        guard ultraWideBase, let main = switchOver.first, main > 1 else { return nil }
        let ultraWide = defaultZoom
        guard ultraWide >= minZoom - 0.001, main <= maxZoom + 0.001 else { return nil }
        return LensZooms(ultraWide: ultraWide, main: main)
    }

    /// The 0.5× / 1× choice is offered on a phone whose camera has both framings and delivers depth at 1×; nil
    /// elsewhere (iPads and every other device keep their old view and get no choice).
    static func lensChoice(isPhone: Bool, zooms: LensZooms?, outputSupported: Bool, hasDepthFormats: Bool,
                           zoomRanges: [ClosedRange<Double>]) -> LensZooms? {
        guard isPhone, let zooms else { return nil }
        let depthAtMain = decide(outputSupported: outputSupported, hasDepthFormats: hasDepthFormats, isVirtual: true,
                                 zoomRanges: zoomRanges, zoom: zooms.main) == .enabled
        return depthAtMain ? zooms : nil
    }

    /// Where the camera opens when there is a choice: 1× (depth; fix/v16-camera), unless the TestFlight 0.5× test is on.
    static func startLens(testsUltraWide: Bool) -> CameraLens {
        testsUltraWide ? .ultraWide : .main
    }

    /// The camera's own zoom factor: on a multi-lens device 1.0 is the 0.5× ultra-wide view.
    static let defaultZoom = 1.0

    /// Without a lens choice (iPad, single lens): the zoom to put back when an earlier camera session left the shared
    /// device elsewhere (AVCaptureDevice keeps its zoom from one session to the next); nil when it is already the default.
    static func zoomToRestore(current: Double) -> Double? {
        abs(current - defaultZoom) > 0.001 ? defaultZoom : nil
    }
}

/// What the camera did about depth this session (for the diagnostics line in the camera).
struct CameraDepthStatus: Sendable, Equatable {
    /// AVCaptureDevice.DeviceType raw value, e.g. "AVCaptureDeviceTypeBuiltInTripleCamera".
    var device = ""
    var outputSupported = false
    var hasDepthFormats = false
    var zoom = 1.0
    var zoomRanges: [ClosedRange<Double>] = []
    var reason: DepthCapturePolicy.Reason = .outputUnsupported
    /// Depth delivery is on (photos carry a depth map).
    var enabled = false
    /// The current framing when the camera offers 0.5× / 1×; nil = no choice (iPad, single lens, no depth at 1×).
    var lens: CameraLens?
    /// fix/v16-camera: the camera is at 0.5× because it moved there by itself (1× was too close), not by a tap.
    var autoUltraWide = false
    /// How long the last 0.5× / 1× switch took on the camera's queue (ms; nil before the first one): the preview may
    /// hold still for about this long.
    var lastSwitchMS: Int?
    /// The TestFlight 0.5× test made this session start at 0.5×.
    var ultraWideTest = false
    /// fix/v16-camera: the constituents' minimum focus distances (mm; -1 unknown) and whether 1× too close may move
    /// the camera to 0.5× (`CloseUpLensSwitch.ultraWideFocusesCloser`).
    var ultraWideMinFocusMM: Int?
    var mainMinFocusMM: Int?
    var autoSwitchHelps = false
    /// The virtual device's constituent switching (auto / restricted / locked / unsupported), as reported with depth on
    /// or off: shows whether iOS may still move to the ultra-wide for close-ups.
    var switching = ""
    /// Whether the last photo of this session carried a depth map (nil before the first photo).
    var lastPhotoDepth: Bool?
    /// The constituent camera that took the last photo (AVCapturePhoto.sourceDeviceType), e.g. "UltraWideCamera".
    var lastPhotoLens: String?

    /// The camera's diagnostics overlay (owner's test tool; not localized). `activeLens`: the constituent camera iOS is
    /// using right now, e.g. "WideAngleCamera" or "UltraWideCamera" (macro).
    func summary(activeLens: String? = nil) -> String {
        let name = Self.shortName(device)
        let ranges = zoomRanges.isEmpty ? "-" : zoomRanges.map { String(format: "%.1f–%.1f", $0.lowerBound, $0.upperBound) }
            .joined(separator: ",")
        let state = enabled ? "ON" : "off (\(reason.rawValue))"
        var framing = String(format: "zoom %.1f", zoom)
        if let lens { framing += lens == .main ? " = 1×" : " = 0.5×" }
        if autoUltraWide && lens == .ultraWide { framing += " (auto)" }
        if ultraWideTest { framing += " (0.5× test)" }
        var line = "depth \(state) · \(name) · \(framing) · ranges \(ranges)"
        if !switching.isEmpty { line += " · switch \(switching)" }
        if let lastSwitchMS { line += " · lens change \(lastSwitchMS)ms" }
        if lens != nil {
            if let uw = ultraWideMinFocusMM, let main = mainMinFocusMM { line += " · minFocus .5 \(uw)mm / 1× \(main)mm" }
            if !autoSwitchHelps { line += " · auto .5 off" }
        }
        if let activeLens { line += " · now \(Self.shortName(activeLens))" }
        if let lastPhotoDepth {
            line += " · last photo \(lastPhotoDepth ? "WITH" : "NO") depth"
            if let lastPhotoLens { line += " by \(Self.shortName(lastPhotoLens))" }
        }
        return line
    }
}

extension CameraDepthStatus {
    /// "AVCaptureDeviceTypeBuiltInUltraWideCamera" → "UltraWideCamera".
    static func shortName(_ deviceType: String) -> String {
        deviceType.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: "")
    }
}

/// fix/kind-realdata: at 1× with depth on, iOS keeps the main lens for close-ups, and a subject nearer than its
/// minimum focus distance stays blurry. Seen from the lens: it sits at its nearest position (lensPosition ≈ 0; Apple:
/// 0 = the shortest distance it can focus), or the autofocus keeps hunting. Since fix/v16-camera that can move the
/// camera to 0.5× by itself (`switchesLens`, `CloseUpLensSwitch`); 「太近了，退後一點或點 .5」 is left for when it doesn't.
/// Pure (unit-tested); CameraController feeds it from the analysed frames (~8 per second) while the camera shows 1×,
/// and starts it afresh on every lens change.
///
/// fix/v16-camera review: nothing counts in the first `warmUp` seconds after a (re)start (the camera just opened, the
/// parent just tapped 1: a focus that hasn't started yet), and frames more than `maxGap` apart mean the camera was
/// paused (background, a call, the lock screen) — it starts afresh then, so timers from before the pause can't make
/// the first frame back look like seconds of hunting.
struct CloseFocusDetector: Sendable, Equatable {
    /// lensPosition at or under this: the lens is at its nearest focus.
    static let nearLimit: Float = 0.03
    /// …for this long (seconds) → too close.
    static let pinnedFor = 0.8
    /// Focus adjusting without a break for this long → too close (hunting).
    static let huntingFor = 2.5
    /// Clear again after this long clearly off the limit (by `clearMargin`) and settled.
    static let clearFor = 0.6
    static let clearMargin: Float = 0.1
    /// fix/v16-camera: seconds after a (re)start before anything accumulates — the same second as
    /// `CloseUpLensSwitch.settle`.
    static let warmUp = CloseUpLensSwitch.settle
    /// Frames further apart than this (seconds; they come every ~0.12 s): the camera was paused — start afresh.
    static let maxGap = 0.5
    /// fix/v16-camera: hunting moves the camera to 0.5× only when the lens sat this near or nearer on average while it
    /// hunted. Further out it is more likely a plain or dim scene at a normal distance (white paper on a white table):
    /// then only the hint, so depth isn't thrown away. 0.2 ≈ the near end of where a whole A4 sheet fits at 1×
    /// (25–30 cm), if lensPosition runs roughly with dioptres from a ~20 cm minimum (Apple doesn't document the scale;
    /// the one real 1× close-up in the capture logs had 0.12 and was sharp).
    static let huntNearLimit: Float = 0.2

    private(set) var tooClose = false
    /// The current 「太近了」 may move the camera to 0.5×: the lens sat at its nearest focus, or hunted near it. Once true
    /// it stays true until `tooClose` clears (no flapping); hunting further out alone leaves it false (hint only).
    private(set) var switchesLens = false
    private var startedAt: Double?
    private var lastUpdate: Double?
    private var nearSince: Double?
    private var adjustingSince: Double?
    private var adjustingSum = 0.0
    private var adjustingCount = 0
    private var clearSince: Double?

    mutating func reset() { self = CloseFocusDetector() }

    /// `now` in seconds (any monotonic clock). Returns `tooClose`.
    @discardableResult
    mutating func update(lensPosition: Float, adjusting: Bool, now: Double) -> Bool {
        if let last = lastUpdate, now - last > Self.maxGap || now < last { reset() }
        lastUpdate = now
        let start = startedAt ?? now
        startedAt = start
        guard now - start >= Self.warmUp else { return tooClose }    // false: nothing has accumulated since the start
        if lensPosition <= Self.nearLimit {
            if nearSince == nil { nearSince = now }
        } else {
            nearSince = nil
        }
        if adjusting {
            if adjustingSince == nil {
                adjustingSince = now
                adjustingSum = 0
                adjustingCount = 0
            }
            adjustingSum += Double(lensPosition)
            adjustingCount += 1
        } else {
            adjustingSince = nil
            adjustingSum = 0
            adjustingCount = 0
        }
        let pinned = nearSince.map { now - $0 >= Self.pinnedFor } ?? false
        let hunting = adjustingSince.map { now - $0 >= Self.huntingFor } ?? false
        let huntingNear = hunting && adjustingCount > 0
            && adjustingSum / Double(adjustingCount) <= Double(Self.huntNearLimit)
        if !tooClose {
            if pinned || hunting {
                tooClose = true
                clearSince = nil
            }
        } else {
            if lensPosition > Self.nearLimit + Self.clearMargin && !adjusting {
                if clearSince == nil { clearSince = now }
            } else {
                clearSince = nil
            }
            if let since = clearSince, now - since >= Self.clearFor {
                tooClose = false
                clearSince = nil
            }
        }
        if !tooClose {
            switchesLens = false
        } else if pinned || huntingNear {
            switchesLens = true
        }
        return tooClose
    }
}

/// fix/v16-camera: phones with an ultra-wide open at 1× (depth) and move to 0.5× by themselves when the main lens can't
/// focus that close (`CloseFocusDetector`'s 「太近了」), so a close-up is sharp without the parent doing anything. Pure
/// rules (unit-tested); CameraModel feeds it the signal, the lens and what is busy, and does the switch.
///
/// - One automatic switch per 「太近了」: armed when the signal comes on at 1×, spent when the switch starts. A camera that
///   refuses 0.5× isn't asked again and again; Bibi says 「太近了，退後一點或點 .5」 then.
/// - Never while a photo is being taken, a lens switch is under way or the system has paused the camera: it waits and
///   happens right after, if it is still too close (a 「太近了」 that went away meanwhile disarms it).
/// - Not in the first `settle` seconds at 1× (the camera just opened, the parent just tapped 1, or the camera came back
///   from a pause), so a focus that hasn't started yet doesn't move the camera. `CloseFocusDetector` doesn't even start
///   counting before then (`warmUp`); this is the backstop.
/// - Only a signal that says the lens is really near (its nearest focus, or hunting near it — `switchesLens`) arms it,
///   and only where the ultra-wide focuses closer than the main lens (`ultraWideFocusesCloser`). Otherwise Bibi only
///   says 「太近了，退後一點或點 .5」.
/// - Once at 0.5× it stays there for this camera visit: no switching back by itself. The parent's tap on 1 goes back
///   to 1×; a new 「太近了」 there switches again.
struct CloseUpLensSwitch: Sendable, Equatable {
    /// Seconds at 1× before an automatic switch may happen.
    static let settle = 1.0
    /// How long Bibi says 「太近了，已切到 .5」 after the switch (seconds).
    static let noticeSeconds = 3.0

    /// A 「太近了」 at 1× is waiting for its switch.
    private(set) var armed = false
    /// Since when the camera shows 1× (nil: it doesn't).
    private(set) var mainSince: Double?
    /// The camera is at 0.5× because it went there by itself (until the parent taps a lens).
    private(set) var isAutomatic = false
    /// Automatic switches this camera visit.
    private(set) var count = 0

    /// What the camera shows now (the start, the parent's tap, a finished switch). `now` in seconds, any monotonic clock.
    mutating func lensChanged(to lens: CameraLens?, now: Double) {
        if lens == .main {
            if mainSince == nil { mainSince = now }
        } else {
            mainSince = nil
            armed = false
        }
    }

    /// The 「太近了」 signal changed. Only a signal that comes on while the camera shows 1× arms a switch (a late one from
    /// before a switch to 0.5× doesn't); a signal that goes off disarms it.
    mutating func tooCloseChanged(_ on: Bool, lens: CameraLens?) {
        armed = on && lens == .main
    }

    /// Seconds until the armed switch may happen (0 = now); nil = none due (not armed, not at 1×, or something busy —
    /// ask again when that ends).
    func due(lens: CameraLens?, busy: Bool, now: Double) -> Double? {
        guard armed, lens == .main, !busy, let since = mainSince else { return nil }
        return max(0, Self.settle - (now - since))
    }

    /// The automatic switch starts: the 「太近了」 that armed it is spent.
    mutating func begin() {
        armed = false
    }

    /// The automatic switch finished; `lens` is what the camera shows now. True when it landed at 0.5× (Bibi says so).
    @discardableResult
    mutating func finished(lens: CameraLens?, now: Double) -> Bool {
        lensChanged(to: lens, now: now)
        guard lens == .ultraWide else { return false }
        isAutomatic = true
        count += 1
        return true
    }

    /// The parent tapped a lens: their choice from now on (1× starts its settle time afresh).
    mutating func parentChose(_ lens: CameraLens, now: Double) {
        isAutomatic = false
        armed = false
        mainSince = nil
        lensChanged(to: lens, now: now)
    }

    /// The camera came back from a pause (background, a call, the lock screen): at 1× the settle time starts afresh.
    mutating func restartSettle(now: Double) {
        if mainSince != nil { mainSince = now }
    }

    /// Whether moving to 0.5× helps a close-up at all: the ultra-wide must focus (the ultra-wide of iPhone 11–15, not
    /// Pro, is fixed-focus) and closer than the main lens (`minimumFocusDistance`, mm; ≤ 0 = unknown → no).
    static func ultraWideFocusesCloser(ultraWideMinMM: Int?, ultraWideAutoFocus: Bool, mainMinMM: Int?) -> Bool {
        guard ultraWideAutoFocus, let uw = ultraWideMinMM, let main = mainMinMM, uw > 0, main > 0 else { return false }
        return uw < main
    }
}

/// fix/kind-realdata (測試工具): how one photo was taken, from the camera itself — kept per artwork in the TestFlight
/// capture log (`CaptureLog`), shown on the editor's diagnostics card and in its export. The constituent camera that
/// really took the photo (`sourceDevice`) answers "did 1× quietly become the ultra-wide (macro)?".
struct CaptureRecord: Sendable, Equatable, Codable {
    var date = Date()
    /// The virtual device, e.g. "AVCaptureDeviceTypeBuiltInTripleCamera".
    var virtualDevice = ""
    /// AVCapturePhoto.sourceDeviceType: the constituent camera that took the photo.
    var sourceDevice: String?
    /// The active primary constituent when the shutter was pressed.
    var constituentAtShutter: String?
    var switching = ""
    var zoom = 1.0
    /// "ultraWide" / "main" when the camera offers 0.5× / 1×.
    var lens: String?
    var depthRequested = false
    var depthInPhoto = false
    var depthType: String?
    var depthSize: String?
    var depthAccuracy: String?
    var depthQuality: String?
    var depthFiltered: Bool?
    /// The depth camera's focal length over its frame's long side (`DepthReader.focalOverLongSide`).
    var depthFocal: Double?
    /// The constituent's lens position (0 = nearest focus … 1), focus mode, whether it was still focusing, and its
    /// minimum focus distance (mm; -1 unknown).
    var lensPosition: Double?
    var focusMode: String?
    var adjustingFocus: Bool?
    var minimumFocusDistanceMM: Int?
    /// fix/tap-focus: the parent tapped the preview to focus (nil: the camera's own focus; optional so older logs decode).
    var tapFocus: Bool?
    /// fix/v16-camera: taken at 0.5× after the camera moved there by itself (1× was too close); nil otherwise (optional
    /// so older logs decode).
    var autoUltraWide: Bool?
    var iso: Double?
    var exposureSeconds: Double?
    var torchOn = false
    var tooCloseHint = false
    var photoSize: String?

    /// One line for the diagnostics card.
    var summary: String {
        var parts: [String] = []
        let by = sourceDevice.map(CameraDepthStatus.shortName) ?? "?"
        parts.append("shot by \(by)")
        var z = String(format: "zoom %.1f", zoom)
        if let lens { z += lens == CameraLens.main.rawValue ? " (1×)" : " (0.5×)" }
        if autoUltraWide == true { z += " auto .5 (too close at 1×)" }
        parts.append(z)
        parts.append("depth \(depthRequested ? "on" : "off")→\(depthInPhoto ? "WITH" : "NO")")
        if let lensPosition { parts.append(String(format: "lensPos %.2f", lensPosition)) }
        if let minimumFocusDistanceMM, minimumFocusDistanceMM > 0 { parts.append("minFocus \(minimumFocusDistanceMM)mm") }
        if tapFocus == true { parts.append("tap focus") }
        if tooCloseHint { parts.append("TOO CLOSE") }
        return parts.joined(separator: " · ")
    }
}
