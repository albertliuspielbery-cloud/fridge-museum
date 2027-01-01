import Foundation
import SwiftUI
import UIKit

/// fix/kind-realdata (測試工具 only): 「匯出原始照片（含深度）」 on the editor's diagnostics card. Shares, through the
/// system share sheet, the original photo exactly as stored (the camera's HEIC/JPEG bytes, with the embedded depth map
/// and EXIF) and a small JSON with how it was taken and what the check said, so a test round can be re-run on real
/// data instead of guessed numbers. Files go to a temporary folder; nothing is uploaded by the app.
enum DiagnosticsExport {
    /// What the JSON holds.
    struct Payload: Encodable {
        var app: String
        var system: String
        var device: String
        var exportedAt: Date
        var artworkID: String
        var kindNow: String
        var originalBytes: Int
        var originalFile: String
        var photo: PhotoInfo?
        var capture: CaptureRecord?
        var verdict: String?
        var kind: String?
        var confidence: Double?
        var reason: String?
        var basis: String?
        var action: String?
        var scores: KindScores?
        var lines: [String]
        var paper: Paper?
    }

    struct Paper: Encodable {
        var method: String
        var isGuess: Bool
        var quad: Quad
        var area: Double
        var document: Quad?
        var detectorScore: Double?
        /// fix/paper-hand: refitted sides (0 top, 1 right, 2 bottom, 3 left) with Vision's outline before that, and is a
        /// side still on no edge.
        var refittedSides: [Int]?
        var beforeRefit: Quad?
        var isUnsure: Bool?
    }

    /// The files to share, written to `directory` (created when missing): `<name>-original.<ext>` (the stored bytes)
    /// and `<name>-capture.json`.
    static func write(original: Data, artworkID: UUID, kindNow: ArtworkKind, suggestion: KindSuggestion?,
                      capture: CaptureRecord?, detection: PaperDetection?, device: String, app: String,
                      system: String, now: Date = Date(), directory: URL) throws -> [URL] {
        let photo = PhotoInfo.read(from: original)
        let base = fileStem(artworkID: artworkID, date: now)
        let photoURL = directory.appendingPathComponent("\(base)-original.\(fileExtension(for: original, photo: photo))")
        let jsonURL = directory.appendingPathComponent("\(base)-capture.json")
        var payload = Payload(app: app, system: system, device: device, exportedAt: now, artworkID: artworkID.uuidString,
                              kindNow: kindNow.rawValue, originalBytes: original.count,
                              originalFile: photoURL.lastPathComponent, photo: photo, capture: capture,
                              lines: suggestion?.scores.lines ?? [])
        if let s = suggestion {
            payload.verdict = s.verdict
            payload.kind = s.kind?.rawValue
            payload.confidence = s.confidence
            payload.reason = s.reason
            payload.basis = s.basis.rawValue
            payload.action = actionName(s.action(current: kindNow))
            payload.scores = s.scores
        }
        if let d = detection {
            payload.paper = Paper(method: d.method.rawValue, isGuess: d.isGuess, quad: d.quad, area: d.quad.area,
                                  document: d.document, detectorScore: d.detectorScore,
                                  refittedSides: d.refittedSides.isEmpty ? nil : d.refittedSides,
                                  beforeRefit: d.beforeRefit, isUnsure: d.isGuess ? nil : d.isUnsure)
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "inf", negativeInfinity: "-inf",
                                                                      nan: "nan")
        let json = try encoder.encode(payload)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try original.write(to: photoURL, options: .atomic)
        try json.write(to: jsonURL, options: .atomic)
        return [photoURL, jsonURL]
    }

    /// "FridgeMuseum-20261209-143005-1a2b".
    static func fileStem(artworkID: UUID, date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyyMMdd-HHmmss"
        return "FridgeMuseum-\(f.string(from: date))-\(artworkID.uuidString.prefix(4).lowercased())"
    }

    /// The stored bytes' own type: HEIC from the camera, JPEG / PNG / … from imports.
    static func fileExtension(for data: Data, photo: PhotoInfo?) -> String {
        switch photo?.fileType ?? "" {
        case "heic", "heif", "heics": return "heic"
        case "jpeg": return "jpg"
        case "png": return "png"
        case "": break
        case let other: return other
        }
        if data.count >= 3, data[data.startIndex] == 0xFF, data[data.startIndex + 1] == 0xD8 { return "jpg" }
        if data.count >= 12, String(decoding: data[(data.startIndex + 4)..<(data.startIndex + 8)], as: UTF8.self) == "ftyp" {
            return "heic"
        }
        return "bin"
    }

    static func actionName(_ a: KindAction) -> String {
        switch a {
        case .keep: return "keep"
        case .switchTo(let k): return "switchTo \(k.rawValue)"
        case .suggest(let k): return "ask \(k.rawValue)"
        }
    }

    /// Hardware identifier, e.g. "iPhone16,1" (Simulator: the Mac's architecture).
    static var machine: String {
        var u = utsname()
        uname(&u)
        return withUnsafeBytes(of: &u.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }

    /// A fresh folder in the temporary directory for one export (older exports are removed first).
    static func freshDirectory() -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("DiagnosticsExport", isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        return root.appendingPathComponent(UUID().uuidString, isDirectory: true)
    }
}

/// The share sheet's files.
struct DiagnosticsExportFiles: Identifiable {
    let id = UUID()
    let urls: [URL]
}

/// UIActivityViewController for files (AirDrop, Files, Mail, …).
struct ActivityShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
