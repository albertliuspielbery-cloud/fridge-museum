import Foundation

/// 1.5: what the camera frames on a phone's multi-lens camera (dual-wide / triple, whose zoom 1.0 is the ultra-wide).
enum CameraLens: String, Sendable, Equatable {
    /// The 0.5× ultra-wide view (zoom 1.0): big sheets fit from closer up; no depth there.
    case ultraWide
    /// The 1× main (wide) lens (the first switch-over zoom, 2.0 on current iPhones): the default, where depth comes.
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
/// Phones whose camera is a dual-wide or triple virtual device open on the 1× main lens when the device delivers depth
/// there (Apple's depth on these comes from the main lens paired with the ultra-wide, only at fixed zoom factors), and
/// offer 0.5× / 1× in the camera; 0.5× turns depth off. The virtual device stays, so iOS still switches to the
/// ultra-wide by itself for close focus (macro). Whether a photo still carries depth then is iOS's call; when it doesn't,
/// the editor's check simply falls back to the photo's own cues (it only asks, never switches). iPads, single-lens
/// phones and devices without depth at 1× keep the camera's own view (zoom 1.0) exactly as in 1.4.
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

    /// Where the camera opens when there is a choice: 1×, unless the TestFlight 0.5× test is on.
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
    /// The TestFlight 0.5× test made this session start at 0.5×.
    var ultraWideTest = false
    /// The virtual device's constituent switching (auto / restricted / locked / unsupported), as reported with depth on
    /// or off: shows whether iOS may still move to the ultra-wide for close-ups.
    var switching = ""
    /// Whether the last photo of this session carried a depth map (nil before the first photo).
    var lastPhotoDepth: Bool?

    /// The camera's diagnostics overlay (owner's test tool; not localized). `activeLens`: the constituent camera iOS is
    /// using right now, e.g. "WideAngleCamera" or "UltraWideCamera" (macro).
    func summary(activeLens: String? = nil) -> String {
        let name = device.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: "")
        let ranges = zoomRanges.isEmpty ? "-" : zoomRanges.map { String(format: "%.1f–%.1f", $0.lowerBound, $0.upperBound) }
            .joined(separator: ",")
        let state = enabled ? "ON" : "off (\(reason.rawValue))"
        var framing = String(format: "zoom %.1f", zoom)
        if let lens { framing += lens == .main ? " = 1×" : " = 0.5×" }
        if ultraWideTest { framing += " (0.5× test)" }
        var line = "depth \(state) · \(name) · \(framing) · ranges \(ranges)"
        if !switching.isEmpty { line += " · switch \(switching)" }
        if let activeLens { line += " · now \(activeLens.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: ""))" }
        if let lastPhotoDepth { line += " · last photo \(lastPhotoDepth ? "WITH" : "NO") depth" }
        return line
    }
}
