import Foundation
import CoreGraphics
import CoreVideo
import ImageIO
import Vision

/// Vision wrappers.
///
/// The default build uses the classic, synchronous VN* API (iOS 15/17+, well-known signatures) because it
/// is easy to keep inside the ImageProcessor actor and the camera's video queue without sending
/// non-Sendable CGImage / CVPixelBuffer values across concurrency domains under Swift 6.
///
/// The new Swift Vision API (iOS 18: `DetectDocumentSegmentationRequest`) is wired in behind the
/// compilation condition `FM_SWIFT_VISION` (off by default; see project.yml). It takes `Data`, which is
/// Sendable. Its exact signatures were not verified on a Mac — turn it on only after a green CI build.
enum VisionPaths {
    /// Paper corners in an upright CGImage, normalized with TOP-LEFT origin. nil if nothing plausible.
    static func detectDocument(cgImage: CGImage) -> Quad? {
        let request = VNDetectDocumentSegmentationRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        guard let obs = request.results?.first, obs.confidence >= 0.5 else { return nil }
        return quad(fromVision: [obs.topLeft, obs.topRight, obs.bottomRight, obs.bottomLeft])
    }

    /// 1.2.2: Vision's document outline (confidence ≥ 0.3) and up to four sheet-like rectangles, from one pass over
    /// an upright (small) CGImage. Empty when Vision is unavailable (e.g. some Simulators) or sees nothing; the caller
    /// scores these with the prototype detector's candidate (`PaperCandidateScoring`). `edgeSupport` is not set here.
    static func paperCandidates(cgImage: CGImage) -> [PaperCandidate] {
        let document = VNDetectDocumentSegmentationRequest()
        let rectangles = sheetRectanglesRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do { try handler.perform([document, rectangles]) } catch {
            // One request failing (unsupported here) must not cost the other: try them one by one.
            try? VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:]).perform([document])
            try? VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:]).perform([rectangles])
        }
        var out: [PaperCandidate] = []
        if let obs = document.results?.first, Double(obs.confidence) >= 0.3,
           let q = quad(fromVision: [obs.topLeft, obs.topRight, obs.bottomRight, obs.bottomLeft]) {
            out.append(PaperCandidate(quad: q, source: .document, confidence: Double(obs.confidence)))
        }
        for obs in rectangles.results ?? [] {
            guard let q = quad(fromVision: [obs.topLeft, obs.topRight, obs.bottomRight, obs.bottomLeft]) else { continue }
            out.append(PaperCandidate(quad: q, source: .rectangles, confidence: Double(obs.confidence)))
        }
        return out
    }

    /// Rectangle detector tuned for a sheet seen from above or a little slanted: short/long side 0.45…1 (A4 is 0.71;
    /// perspective squeezes it), corners within 25° of square, at least 20 % of the frame.
    static func sheetRectanglesRequest() -> VNDetectRectanglesRequest {
        let r = VNDetectRectanglesRequest()
        r.minimumAspectRatio = 0.45
        r.maximumAspectRatio = 1.0
        r.quadratureTolerance = 25
        r.minimumSize = 0.2
        r.minimumConfidence = 0.4
        r.maximumObservations = 4
        return r
    }

    /// Vision points are normalized with LOWER-left origin; flip and order them.
    static func quad(fromVision pts: [CGPoint]) -> Quad? {
        CornerOrdering.order(pts.map { NormPoint(x: Double($0.x), y: 1 - Double($0.y)) })
    }

    /// Subject-lifting mask (0...255, row 0 = top) at width×height, from VNGenerateForegroundInstanceMaskRequest.
    /// Returns nil when Vision finds no foreground instance or the request is unsupported (e.g. Simulator).
    static func foregroundMask(cgImage: CGImage, width: Int, height: Int) -> [UInt8]? {
        foregroundInstances(cgImage: cgImage, width: width, height: height)?.alpha
    }

    /// Soft mask of all foreground instances at width×height plus Vision's low-resolution instance label image
    /// (0 = background, 1...n = instance), so each instance can become a separately removable part.
    static func foregroundInstances(cgImage: CGImage, width: Int, height: Int) -> ForegroundInstances? {
        let request = VNGenerateForegroundInstanceMaskRequest()
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        do { try handler.perform([request]) } catch { return nil }
        guard let obs = request.results?.first, !obs.allInstances.isEmpty else { return nil }
        guard let buffer = try? obs.generateScaledMaskForImage(forInstances: obs.allInstances, from: handler),
              let alpha = PixelBufferReader.grayscale(buffer, width: width, height: height) else { return nil }
        let labelBuffer = obs.instanceMask
        let lw = CVPixelBufferGetWidth(labelBuffer), lh = CVPixelBufferGetHeight(labelBuffer)
        let labels = PixelBufferReader.grayscale(labelBuffer, width: lw, height: lh, rawFloat: true)
        return ForegroundInstances(alpha: alpha, labels: labels ?? [], labelWidth: labels == nil ? 0 : lw,
                                   labelHeight: labels == nil ? 0 : lh, instanceCount: obs.allInstances.count)
    }

    /// fix/kind-labels: Vision's image classifier (1 303 labels) on an upright CGImage. The revision is pinned: the names
    /// and thresholds of `KindLabels` were chosen on it, a newer default could score differently. nil = no labels, and the
    /// check goes on without them: the request failed, a later iOS dropped that revision, or the Simulator (it makes its
    /// labels up).
    static func imageLabels(cgImage: CGImage) -> KindLabels? {
        #if targetEnvironment(simulator)
        return nil
        #else
        guard VNClassifyImageRequest.supportedRevisions.contains(VNClassifyImageRequestRevision2) else { return nil }
        let request = VNClassifyImageRequest()
        request.revision = VNClassifyImageRequestRevision2
        let handler = VNImageRequestHandler(cgImage: cgImage, orientation: .up, options: [:])
        let start = Date()
        do { try handler.perform([request]) } catch { return nil }
        guard let results = request.results, !results.isEmpty else { return nil }
        return KindLabels(Dictionary(results.map { ($0.identifier, Double($0.confidence)) }, uniquingKeysWith: max),
                          milliseconds: Date().timeIntervalSince(start) * 1000)
        #endif
    }
}

struct ForegroundInstances: Sendable {
    var alpha: [UInt8]
    var labels: [UInt8]
    var labelWidth: Int
    var labelHeight: Int
    var instanceCount: Int
}

enum PixelBufferReader {
    /// Reads a one-component (Float32 or UInt8) pixel buffer into 8-bit values, nearest-sampled to width×height.
    /// `rawFloat`: Float32 values are label numbers, copied as-is instead of scaled from 0...1.
    static func grayscale(_ pb: CVPixelBuffer, width: Int, height: Int, rawFloat: Bool = false) -> [UInt8]? {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return nil }
        let bw = CVPixelBufferGetWidth(pb), bh = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        let format = CVPixelBufferGetPixelFormatType(pb)
        guard bw > 0, bh > 0, width > 0, height > 0 else { return nil }
        var out = [UInt8](repeating: 0, count: width * height)
        let isFloat = format == kCVPixelFormatType_OneComponent32Float
        let isByte = format == kCVPixelFormatType_OneComponent8
        guard isFloat || isByte else { return nil }
        for y in 0..<height {
            let sy = min(bh - 1, y * bh / height)
            let row = base.advanced(by: sy * bpr)
            for x in 0..<width {
                let sx = min(bw - 1, x * bw / width)
                if isFloat {
                    let v = row.assumingMemoryBound(to: Float32.self)[sx]
                    out[y * width + x] = UInt8(((rawFloat ? v : v * 255).rounded()).clamped(0, 255))
                } else {
                    out[y * width + x] = row.assumingMemoryBound(to: UInt8.self)[sx]
                }
            }
        }
        return out
    }
}

enum ImageMetadata {
    /// EXIF orientation of encoded image data (defaults to .up).
    static func orientation(of data: Data) -> CGImagePropertyOrientation {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any],
              let raw = props[kCGImagePropertyOrientation as String] as? UInt32,
              let o = CGImagePropertyOrientation(rawValue: raw) else { return .up }
        return o
    }

    /// EXIF FocalLenIn35mmFilm (35 mm-equivalent focal length in mm), if present.
    static func focalLength35mm(of data: Data) -> Double? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any],
              let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let f = exif[kCGImagePropertyExifFocalLenIn35mmFilm as String] as? NSNumber else { return nil }
        let v = f.doubleValue
        return v > 0 ? v : nil
    }

    /// Upright (EXIF orientation applied) decode with the long edge capped at `maxPixelSize`, without decoding the
    /// full-resolution bitmap first (ImageIO subsamples), so 48 MP photos stay cheap.
    static func uprightThumbnail(of data: Data, maxPixelSize: Int) -> CGImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(src, 0, options as CFDictionary)
    }

    /// EXIF DateTimeOriginal, if present (used when importing from the photo library).
    static func captureDate(of data: Data) -> Date? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any],
              let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any],
              let s = exif[kCGImagePropertyExifDateTimeOriginal as String] as? String else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        return f.date(from: s)
    }
}

#if FM_SWIFT_VISION
/// New Swift Vision API path (iOS 18). Unverified signatures — enable with the FM_SWIFT_VISION flag.
/// Expected: `ImageProcessingRequest.perform(on: Data, orientation:) async throws -> Result`,
/// `DetectDocumentSegmentationRequest.Result == DetectedDocumentObservation?`,
/// corners are `NormalizedPoint` (lower-left origin) with `.x` / `.y`.
enum SwiftVisionPaths {
    static func detectDocument(in data: Data) async -> Quad? {
        let request = DetectDocumentSegmentationRequest()
        let orientation = ImageMetadata.orientation(of: data)
        do {
            let observation: DetectedDocumentObservation? = try await request.perform(on: data, orientation: orientation)
            guard let o = observation else { return nil }
            let pts = [o.topLeft, o.topRight, o.bottomRight, o.bottomLeft].map { CGPoint(x: $0.x, y: $0.y) }
            return VisionPaths.quad(fromVision: pts)
        } catch {
            return nil
        }
    }
}
#endif
