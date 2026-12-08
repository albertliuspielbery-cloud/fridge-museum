import Foundation

/// 1.5: whether the camera may deliver depth with each photo. Pure (unit-tested); CameraController feeds it what the
/// device reports. The rule: depth only where turning it on changes nothing else the parent would notice.
enum DepthCapturePolicy {
    enum Reason: String, Sendable, Equatable {
        case enabled
        /// AVCapturePhotoOutput.isDepthDataDeliverySupported is false (single-lens phones such as SE / 16e, most iPads).
        case outputUnsupported
        /// The active format has no depth formats.
        case noDepthFormats
        /// A multi-lens (virtual) device delivers depth only at some zoom factors; the camera's current one is not
        /// among them. We never change the zoom for depth (that would change what the camera shows).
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

    /// Diagnostics only (「相機用 1 倍主鏡頭」): the zoom factor that puts a multi-lens device on its main lens — the
    /// first switch-over factor (the ultra-wide is 1.0 on these devices) — when depth works there; nil otherwise.
    static func mainLensZoom(switchOver: [Double], ranges: [ClosedRange<Double>]) -> Double? {
        guard let main = switchOver.first, main > 1 else { return nil }
        return zoomAllowsDepth(main, ranges: ranges, isVirtual: true) ? main : nil
    }

    /// The camera's own zoom factor, which the app otherwise never changes: on a multi-lens device 1.0 is the 0.5×
    /// ultra-wide view.
    static let defaultZoom = 1.0

    /// Without the 1× test: the zoom to put back when an earlier test in this launch left the device elsewhere (the
    /// shared AVCaptureDevice keeps its zoom from one camera session to the next); nil when it is already the default.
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
    /// The diagnostics main-lens switch moved the zoom.
    var mainLensTest = false

    /// One line for the camera's diagnostics overlay.
    var summary: String {
        let name = device.replacingOccurrences(of: "AVCaptureDeviceTypeBuiltIn", with: "")
        let ranges = zoomRanges.isEmpty ? "-" : zoomRanges.map { String(format: "%.1f–%.1f", $0.lowerBound, $0.upperBound) }
            .joined(separator: ",")
        let state = enabled ? "ON" : "off (\(reason.rawValue))"
        return "depth \(state) · \(name) · zoom \(String(format: "%.1f", zoom))\(mainLensTest ? " (1× test)" : "") · ranges \(ranges)"
    }
}
