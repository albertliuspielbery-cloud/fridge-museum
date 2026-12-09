import AVFoundation
import CoreVideo
import Foundation
import ImageIO

/// 1.5: a depth (disparity) map carried inside the original photo — embedded by the camera (CameraController turns on
/// depth delivery where the device supports it at the current lens) or already in a library photo (Portrait photos).
/// It is read back with ImageIO from the stored original bytes, so there is no new data-model field, and every
/// re-render of the same original reads exactly the same values (non-destructive editing stays deterministic).
struct DepthMap: Sendable, Equatable {
    let width: Int
    let height: Int
    /// Disparity, row 0 = top of the UPRIGHT photo (EXIF orientation applied); bigger = closer. For the dual camera
    /// it is ≈ 1/metres with only `relative` accuracy (Apple): the relations between pixels hold, the absolute scale
    /// may not. 0 or non-finite = no reading (a hole).
    var disparity: [Float]
    /// AVDepthData.Accuracy.absolute (LiDAR / TrueDepth style); dual-camera stereo is relative.
    var isAbsolute: Bool = false
    /// Apple's hole-filled, edge-aware smoothed map (the default for photos).
    var isFiltered: Bool = true
    /// AVDepthData.Quality.low.
    var isLowQuality: Bool = false
    /// Size of the map as stored in the file (before `downsampled`), for the diagnostics line.
    var sourceWidth: Int = 0
    var sourceHeight: Int = 0
    /// How the file stored it ("disparity16", "depth32", …), for the diagnostics line.
    var storedType = ""
    /// fix/kind-realdata: the depth camera's focal length over the long side of its reference frame (from
    /// AVCameraCalibrationData, when the file has it). Compared with the photo's own (`PhotoInfo.focalOverLongSide`)
    /// to catch a map that does not share the photo's field of view (e.g. another constituent camera, or a crop).
    var focalOverLongSide: Double?

    init(width: Int, height: Int, disparity: [Float], isAbsolute: Bool = false, isFiltered: Bool = true,
         isLowQuality: Bool = false, sourceWidth: Int? = nil, sourceHeight: Int? = nil) {
        precondition(width > 0 && height > 0 && disparity.count == width * height)
        self.width = width
        self.height = height
        self.disparity = disparity
        self.isAbsolute = isAbsolute
        self.isFiltered = isFiltered
        self.isLowQuality = isLowQuality
        self.sourceWidth = sourceWidth ?? width
        self.sourceHeight = sourceHeight ?? height
    }

    @inline(__always)
    static func isValid(_ v: Float) -> Bool { v.isFinite && v > 0 }

    /// Share of pixels with a reading.
    var validFraction: Double {
        var n = 0
        for v in disparity where Self.isValid(v) { n += 1 }
        return Double(n) / Double(max(1, disparity.count))
    }

    /// Box-averaged copy with the long edge ≤ `maxEdge` (valid readings only; a cell where fewer than a third of the
    /// pixels have a reading becomes a hole). Returns self when it is already small enough.
    func downsampled(maxEdge: Int) -> DepthMap {
        let long = max(width, height)
        guard maxEdge > 0, long > maxEdge else { return self }
        let k = Int((Double(long) / Double(maxEdge)).rounded(.up))
        let w = max(1, (width + k - 1) / k), h = max(1, (height + k - 1) / k)
        var out = [Float](repeating: 0, count: w * h)
        disparity.withUnsafeBufferPointer { D in
            for oy in 0..<h {
                let y0 = oy * k, y1 = min(height, y0 + k)
                for ox in 0..<w {
                    let x0 = ox * k, x1 = min(width, x0 + k)
                    var sum: Float = 0, valid = 0, total = 0
                    for y in y0..<y1 {
                        let row = y * width
                        for x in x0..<x1 {
                            total += 1
                            let v = D[row + x]
                            if Self.isValid(v) { sum += v; valid += 1 }
                        }
                    }
                    if valid > 0 && valid * 3 >= total { out[oy * w + ox] = sum / Float(valid) }
                }
            }
        }
        var small = DepthMap(width: w, height: h, disparity: out, isAbsolute: isAbsolute, isFiltered: isFiltered,
                             isLowQuality: isLowQuality, sourceWidth: sourceWidth, sourceHeight: sourceHeight)
        small.storedType = storedType
        small.focalOverLongSide = focalOverLongSide
        return small
    }

    /// Readings sorted (valid only), for robust whole-map statistics.
    var sortedValidReadings: [Float] {
        var v: [Float] = []
        v.reserveCapacity(disparity.count)
        for d in disparity where Self.isValid(d) { v.append(d) }
        v.sort()
        return v
    }
}

/// Reads the depth (disparity) map embedded in an image file. Everything stays on the device.
enum DepthReader {
    /// Long edge kept after reading (the camera's maps are about 768 × 576; Portrait photos may be similar).
    static let maxEdge = 1024

    /// nil when the file has no depth / disparity, it cannot be decoded, or its aspect ratio does not match the
    /// photo's (e.g. an edited, cropped library photo whose map no longer lines up with the picture).
    static func read(from data: Data, maxEdge: Int = DepthReader.maxEdge) -> DepthMap? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var depth: AVDepthData?
        for type in [kCGImageAuxiliaryDataTypeDisparity, kCGImageAuxiliaryDataTypeDepth] {
            guard let info = CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, type) as? [AnyHashable: Any],
                  let d = try? AVDepthData(fromDictionaryRepresentation: info) else { continue }
            depth = d
            break
        }
        guard var d = depth else { return nil }
        let storedType = typeName(d.depthDataType)
        let focal = focalOverLongSide(d)
        let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any]
        var orientation = CGImagePropertyOrientation.up
        if let raw = props?[kCGImagePropertyOrientation as String] as? UInt32, let o = CGImagePropertyOrientation(rawValue: raw) {
            orientation = o
        }
        // The map is stored like the sensor's pixels; the photo's EXIF orientation turns both upright.
        if orientation != .up { d = d.applyingExifOrientation(orientation) }
        if d.depthDataType != kCVPixelFormatType_DisparityFloat32 {
            // Converting to a type AVFoundation doesn't list for this map raises an Objective-C exception (an odd
            // third-party depth photo): no depth then.
            guard d.availableDepthDataTypes.contains(kCVPixelFormatType_DisparityFloat32) else { return nil }
            d = d.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32)
        }
        guard var map = floats(d.depthDataMap) else { return nil }
        map.isAbsolute = d.depthDataAccuracy == .absolute
        map.isFiltered = d.isDepthDataFiltered
        map.isLowQuality = d.depthDataQuality == .low
        map.storedType = storedType
        map.focalOverLongSide = focal
        // The photo's upright aspect ratio must match the map's, or the map no longer describes this picture.
        if let pw = (props?[kCGImagePropertyPixelWidth as String] as? NSNumber)?.doubleValue,
           let ph = (props?[kCGImagePropertyPixelHeight as String] as? NSNumber)?.doubleValue, pw > 0, ph > 0 {
            let turned = [CGImagePropertyOrientation.left, .leftMirrored, .right, .rightMirrored].contains(orientation)
            let photoAspect = turned ? ph / pw : pw / ph
            let mapAspect = Double(map.width) / Double(map.height)
            guard abs(mapAspect / photoAspect - 1) < 0.03 else { return nil }
        }
        return map.downsampled(maxEdge: maxEdge)
    }

    /// fx / long side of the calibration's reference frame (square pixels: the same for any turn of the map).
    static func focalOverLongSide(_ d: AVDepthData) -> Double? {
        guard let cal = d.cameraCalibrationData else { return nil }
        let k = cal.intrinsicMatrix
        let fx = Double(k.columns.0.x), fy = Double(k.columns.1.y)
        let ref = cal.intrinsicMatrixReferenceDimensions
        let long = Double(max(ref.width, ref.height))
        guard fx > 0, fy > 0, long > 0 else { return nil }
        return (fx + fy) / 2 / long
    }

    static func typeName(_ t: OSType) -> String {
        switch t {
        case kCVPixelFormatType_DisparityFloat16: return "disparity16"
        case kCVPixelFormatType_DisparityFloat32: return "disparity32"
        case kCVPixelFormatType_DepthFloat16: return "depth16"
        case kCVPixelFormatType_DepthFloat32: return "depth32"
        default: return String(format: "0x%08x", t)
        }
    }

    /// A one-component Float32 pixel buffer as a DepthMap (row 0 = top).
    private static func floats(_ pb: CVPixelBuffer) -> DepthMap? {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        guard w > 0, h > 0, CVPixelBufferGetPixelFormatType(pb) == kCVPixelFormatType_DisparityFloat32,
              let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            let row = base.advanced(by: y * bpr).assumingMemoryBound(to: Float32.self)
            for x in 0..<w { out[y * w + x] = row[x] }
        }
        return DepthMap(width: w, height: h, disparity: out)
    }
}
