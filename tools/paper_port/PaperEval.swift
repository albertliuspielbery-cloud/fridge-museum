import CoreGraphics
import Foundation
import ImageIO

// paper_eval: the app's own paper detection (ProcessingKit, compiled as it is) on the synthetic photos of
// tools/paper_port/scenes.py, on a Mac (GitHub runner) where Vision works. Prints numbers only; never ships in the app.
// Build and usage: tools/paper_port/build.sh, .github/workflows/paper-eval.yml.
//
//   paper-eval vision <folder>     one JSON line per image ("V|…"): Vision's raw outlines (document, rectangles), the
//                                  foreground sheet and what the app makes of them (`detectPaper`)

/// ProcessingKit's only dependency on the app (the upright check's reading language; not used here).
enum AppLanguage { static let isJapanese = false }

@main
enum PaperEval {
    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let args = Array(CommandLine.arguments.dropFirst())
        guard args.count == 2, args[0] == "vision" else {
            print("usage: paper-eval vision <folder of images>")
            return
        }
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: args[1])) ?? [])
            .filter { $0.hasSuffix(".jpg") || $0.hasSuffix(".png") }.sorted()
        let start = Date()
        for name in names { await vision(path: args[1] + "/" + name, id: String(name.prefix { $0 != "." })) }
        print("#done \(names.count) in \(Int(Date().timeIntervalSince(start))) s")
    }

    struct Outline: Encodable {
        var q: [Double]
        var c: Double
    }

    struct Row: Encodable {
        var id: String
        var size: [Int]
        /// Vision's document outline and rectangles, raw (x, y × 4: TL, TR, BR, BL; top-left origin) + confidence.
        var doc: Outline?
        var rects: [Outline]
        /// The main piece of Vision's foreground mask on a 640 px copy as a quadrilateral; c = how well it fills it.
        var fg: Outline?
        /// The app's outline (nil: whole photo), its source, and the milliseconds it took (Vision included).
        var app: [Double]?
        var method: String
        var ms: Double
    }

    static func vision(path: String, id: String) async {
        guard let data = FileManager.default.contents(atPath: path),
              let image = ImageMetadata.uprightThumbnail(of: data, maxPixelSize: ImageProcessor.previewMaxEdge),
              let small = ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 640) else {
            print("X|\(id)|unreadable")
            return
        }
        let found = VisionPaths.paperCandidates(cgImage: image)
        let mask = VisionPaths.foregroundMask(cgImage: small, width: small.width, height: small.height)
        let sheet = mask.flatMap { PaperDetector.maskSheet($0, width: small.width, height: small.height) }
        let processor = ImageProcessor()
        let t = Date()
        let app = await processor.detectPaper(id: UUID(), originalData: data)
        let ms = Date().timeIntervalSince(t) * 1000
        let row = Row(id: id, size: [image.width, image.height],
                      doc: found.first { $0.source == .document }.map { Outline(q: corners($0.quad), c: round4($0.confidence)) },
                      rects: found.filter { $0.source == .rectangles }.map { Outline(q: corners($0.quad), c: round4($0.confidence)) },
                      fg: sheet.map { Outline(q: corners($0.quad), c: round4($0.fit)) },
                      app: app.isGuess ? nil : corners(app.quad), method: app.isGuess ? "none" : app.method.rawValue,
                      ms: ms.rounded())
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let json = try? encoder.encode(row) { print("V|" + String(decoding: json, as: UTF8.self)) }
    }

    static func corners(_ q: Quad) -> [Double] { q.points.flatMap { [round4($0.x), round4($0.y)] } }
    static func round4(_ x: Double) -> Double { (x * 10000).rounded() / 10000 }
}
