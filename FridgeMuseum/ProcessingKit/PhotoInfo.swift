import Foundation
import ImageIO

/// 1.5 (fix/kind-realdata): what the stored original says about how it was taken — read from the file itself, so it
/// works for every capture and import, old ones included, without a data-model field. Cheap (properties only, no
/// decode). Used by the depth field-of-view check (`KindClassifier.classify(…photo:)`) and the TestFlight diagnostics
/// card / export; nothing here changes a render.
struct PhotoInfo: Sendable, Equatable, Codable {
    /// "heic", "jpeg", "png", … (UTType of the file, short form).
    var fileType = ""
    var pixelWidth = 0
    var pixelHeight = 0
    /// EXIF orientation (1…8).
    var orientation = 1
    /// TIFF Make / Model, e.g. "Apple" / "iPhone 15 Pro".
    var make: String?
    var model: String?
    /// EXIF LensModel, e.g. "iPhone 15 Pro back triple camera 6.765mm f/1.78" — names the physical lens (constituent
    /// camera) that took the photo.
    var lensModel: String?
    /// EXIF FocalLength (mm, the physical lens).
    var focalLength: Double?
    /// EXIF FocalLenIn35mmFilm (35 mm-equivalent of the framing actually stored, digital zoom included).
    var focal35mm: Double?
    /// EXIF DigitalZoomRatio, when present.
    var digitalZoom: Double?
    /// Apple maker note 0x000C (undocumented, ExifTool calls it "FocusDistanceRange"): two numbers, sorted. Diagnostics
    /// only (the card's "makernote 0x0C" line). 12/9 real photos at 1× showed 1.00–1.62 / 2.16–2.19 / 1.34–2.45 while
    /// depth measured 0.20–0.22 m every time, so it is no focus distance in metres and nothing decides on it.
    var focusNear: Double?
    var focusFar: Double?
    /// The file carries an auxiliary depth / disparity image.
    var hasDepth = false
    /// "disparity" / "depth" (which auxiliary type).
    var depthAux: String?

    /// Focal length over the long side of the frame (f / long edge, both in pixels), from the 35 mm equivalent, which
    /// is defined on the 43.27 mm diagonal. nil without EXIF.
    var focalOverLongSide: Double? {
        guard let f = focal35mm, f > 0, pixelWidth > 0, pixelHeight > 0 else { return nil }
        let long = Double(max(pixelWidth, pixelHeight)), short = Double(min(pixelWidth, pixelHeight))
        return f * (1 + (short / long) * (short / long)).squareRoot() / 43.27
    }

    /// The maker note's 0x000C pair as a range, when present (diagnostics only; see `focusNear`).
    var focusRange: ClosedRange<Double>? {
        guard let n = focusNear, let f = focusFar else { return nil }
        return n...f
    }

    /// Diagnostics line, e.g. `lens "back triple camera 6.765mm f/1.78" · 24mm · zoom 2.00` (the maker note's 0x000C
    /// pair is printed by `KindScores.lines` as "makernote 0x0C", not here: it is no focus distance).
    var lensSummary: String {
        var parts: [String] = []
        if let lensModel {
            var name = lensModel
            if let model, name.hasPrefix(model) { name = String(name.dropFirst(model.count)).trimmingCharacters(in: .whitespaces) }
            parts.append("lens \"\(name)\"")
        } else if let focalLength {
            parts.append(String(format: "lens %.2fmm", focalLength))
        }
        if let focal35mm { parts.append(String(format: "%.0fmm", focal35mm)) }
        if let digitalZoom, digitalZoom > 0, abs(digitalZoom - 1) > 0.01 { parts.append(String(format: "zoom %.2f", digitalZoom)) }
        return parts.joined(separator: " · ")
    }

    static func read(from data: Data) -> PhotoInfo? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        var info = PhotoInfo()
        if let uti = CGImageSourceGetType(source) {
            let type = uti as String
            info.fileType = type.components(separatedBy: ".").last ?? type
        }
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [String: Any] else { return info }
        info.pixelWidth = (props[kCGImagePropertyPixelWidth as String] as? NSNumber)?.intValue ?? 0
        info.pixelHeight = (props[kCGImagePropertyPixelHeight as String] as? NSNumber)?.intValue ?? 0
        info.orientation = (props[kCGImagePropertyOrientation as String] as? NSNumber)?.intValue ?? 1
        if let tiff = props[kCGImagePropertyTIFFDictionary as String] as? [String: Any] {
            info.make = tiff[kCGImagePropertyTIFFMake as String] as? String
            info.model = tiff[kCGImagePropertyTIFFModel as String] as? String
        }
        if let exif = props[kCGImagePropertyExifDictionary as String] as? [String: Any] {
            info.lensModel = exif[kCGImagePropertyExifLensModel as String] as? String
            info.focalLength = positive(exif[kCGImagePropertyExifFocalLength as String])
            info.focal35mm = positive(exif[kCGImagePropertyExifFocalLenIn35mmFilm as String])
            info.digitalZoom = positive(exif[kCGImagePropertyExifDigitalZoomRatio as String])
        }
        if let apple = props[kCGImagePropertyMakerAppleDictionary as String] as? [String: Any],
           let range = focusRange(apple["12"]) {
            info.focusNear = range.lowerBound
            info.focusFar = range.upperBound
        }
        if CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDisparity) != nil {
            info.hasDepth = true
            info.depthAux = "disparity"
        } else if CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeDepth) != nil {
            info.hasDepth = true
            info.depthAux = "depth"
        }
        return info
    }

    private static func positive(_ v: Any?) -> Double? {
        guard let d = (v as? NSNumber)?.doubleValue, d.isFinite, d > 0 else { return nil }
        return d
    }

    /// Maker note 0x000C: two positive numbers (sorted). Anything else, or out-of-range values, is ignored.
    static func focusRange(_ raw: Any?) -> ClosedRange<Double>? {
        guard let values = raw as? [Any], values.count == 2,
              let x = (values[0] as? NSNumber)?.doubleValue, let y = (values[1] as? NSNumber)?.doubleValue,
              x.isFinite, y.isFinite else { return nil }
        let a = min(x, y), b = max(x, y)   // the order in the maker note isn't guaranteed
        guard a > 0.01, b < 100 else { return nil }
        return a...b
    }
}
