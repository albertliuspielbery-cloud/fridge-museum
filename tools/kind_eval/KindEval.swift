import CoreGraphics
import CoreML
import CoreText
import Foundation
import ImageIO
import Vision

// kind_eval: the app's own flat-vs-craft check without depth (ProcessingKit, compiled as it is), run on public photos on
// a Mac (GitHub runner). Prints numbers only; never ships in the app. Build and usage: tools/kind_eval/build.sh,
// .github/workflows/kind-eval.yml, HANDOFF.md 第 4 節.
//
//   kind-eval info                     what Vision can do on this machine, and the classifier's label names
//   kind-eval probe <image>...         each Vision request the check needs: works? how long?
//   kind-eval run <list.tsv>           one JSON line per photo ("R|…"); the list has "id <tab> path" lines

/// ProcessingKit's only dependency on the app (the upright check's reading language; not used here).
enum AppLanguage { static let isJapanese = false }

@main
enum KindEval {
    static func main() async {
        setvbuf(stdout, nil, _IOLBF, 0)
        let args = Array(CommandLine.arguments.dropFirst())
        switch args.first ?? "" {
        case "info": info()
        case "probe": probe(Array(args.dropFirst()))
        case "run" where args.count == 2: await run(list: args[1])
        default: print("usage: kind-eval info | probe <image>... | run <list.tsv>")
        }
    }

    // MARK: - run

    /// What the app's pieces say about one photo (everything the no-depth rules can use, plus the classifier's labels).
    struct Row: Encodable {
        var id: String
        /// The upright 640 px copy.
        var size: [Int]
        /// "vision" / "detector" / "foreground" / "guess" (`PaperDetection`), the outline's share of the photo, the
        /// brightness detector's score, the outline and Vision's own document outline (x, y × 4, top-left origin).
        var paper: String
        var area: Double
        var det: Double?
        var quad: [Double]?
        var doc: [Double]?
        /// Vision's foreground on a 640 px copy, measured for every photo (the app only measures it where it can matter).
        var fg: ForegroundCues?
        /// The mask's bounding box (x0, y0, x1, y1) and each Vision instance's share of the mask, biggest first.
        var box: [Double]?
        var parts: [Double]?
        /// The app's answer for a 畫作 / 勞作 capture: "keep" or "ask", and the reason — and the same rules without labels.
        var flat: String
        var craft: String
        var flatNoLabels: String
        var craftNoLabels: String
        /// The file brought a depth map (a Portrait photo): its answers above are depth's, not the cues'.
        var depth: Bool?
        /// Vision's labels as the app reads them (`ImageProcessor.imageLabels`: the whole photo, 640 px), and for the
        /// foreground's box cut out of that copy (not used by the app).
        var whole: [String: Double]
        var crop: [String: Double]?
        /// Vision's feature print of the whole photo (768 numbers as signed bytes, base64): only to see what another
        /// method could do, the app doesn't use it.
        var fp: String?
        /// Milliseconds: the app's check (flat), the foreground, one classification.
        var ms: [Double]
    }

    static func run(list: String) async {
        guard let text = try? String(contentsOfFile: list, encoding: .utf8) else {
            print("#no list \(list)")
            return
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let processor = ImageProcessor()
        var done = 0, failed = 0
        let start = Date()
        for line in text.split(separator: "\n") {
            let f = line.split(separator: "\t").map(String.init)
            guard f.count >= 2, let data = FileManager.default.contents(atPath: f[1]),
                  let row = await judge(id: f[0], data: data, processor: processor),
                  let json = try? encoder.encode(row) else {
                print("X|\(f.first ?? "?")|unreadable")
                failed += 1
                continue
            }
            print("R|" + String(decoding: json, as: UTF8.self))
            done += 1
        }
        print("#done \(done) failed \(failed) in \(Int(Date().timeIntervalSince(start))) s")
    }

    static func judge(id: String, data: Data, processor: ImageProcessor) async -> Row? {
        let key = UUID()
        let t0 = Date()
        let flat = await processor.suggestKind(id: key, originalData: data, current: .flat, imageCues: true)
        let t1 = Date()
        let craft = await processor.suggestKind(id: key, originalData: data, current: .craft, imageCues: true)
        guard let paper = await processor.cachedDetection(id: key),
              let small = try? await processor.sourcePreview(id: key, originalData: data, maxEdge: 640) else { return nil }
        let whole = await processor.imageLabels(id: key, originalData: data)
        let hasDepth = await processor.hasDepth(id: key, originalData: data)
        let t2 = Date()
        let fg = VisionPaths.foregroundInstances(cgImage: small.cgImage, width: small.width, height: small.height)
        let t3 = Date()
        _ = VisionPaths.imageLabels(cgImage: small.cgImage)
        let t4 = Date()
        let features = featurePrint(small.cgImage)
        let cues = fg.flatMap {
            ForegroundCues.measure(alpha: $0.alpha, width: small.width, height: small.height, instances: $0.instanceCount,
                                   quad: paper.isGuess ? nil : paper.quad, document: paper.document)
        }
        // the app measures the foreground only where it can matter (`ImageProcessor.foregroundCues`)
        let old = [(ArtworkKind.flat, paper.isGuess || paper.method == .detector), (.craft, !paper.isGuess)].map {
            answer(KindClassifier.imageCues(current: $0.0, paper: paper, foreground: $0.1 ? cues : nil), $0.0)
        }
        var row = Row(id: id, size: [small.width, small.height], paper: paper.isGuess ? "guess" : paper.method.rawValue,
                      area: round4(paper.isGuess ? 0 : paper.quad.area), det: paper.detectorScore.map(round4),
                      quad: paper.isGuess ? nil : corners(paper.quad), doc: paper.document.map(corners),
                      flat: answer(flat, .flat), craft: answer(craft, .craft), flatNoLabels: old[0], craftNoLabels: old[1],
                      depth: hasDepth ? true : nil, whole: rounded(whole), fp: features,
                      ms: [t1.timeIntervalSince(t0), t3.timeIntervalSince(t2), t4.timeIntervalSince(t3)].map { ($0 * 1000).rounded() })
        if let fg {
            row.fg = cues.map(rounded)
            row.parts = shares(fg)
            if let b = bounds(fg.alpha, small.width, small.height) {
                row.box = b.map(round4)
                row.crop = cut(small.cgImage, b).map { rounded(VisionPaths.imageLabels(cgImage: $0)) }
            }
        }
        await processor.evict(id: key)
        return row
    }

    static func answer(_ s: KindSuggestion, _ current: ArtworkKind) -> String {
        let what: String
        switch s.action(current: current) {
        case .keep: what = "keep"
        case .suggest: what = "ask"
        case .switchTo: what = "switch"
        }
        return "\(what) \(s.reason)"
    }

    static func rounded(_ l: KindLabels?) -> [String: Double] { (l?.scores ?? [:]).mapValues(round4) }

    static func featurePrint(_ cg: CGImage) -> String? {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = VNGenerateImageFeaturePrintRequestRevision2
        guard (try? VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:]).perform([request])) != nil,
              let o = request.results?.first, o.elementType == .float else { return nil }
        let v = o.data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
        let top = v.map(abs).max() ?? 0
        guard top > 0 else { return nil }
        return Data(v.map { UInt8(bitPattern: Int8(($0 / top * 127).rounded())) }).base64EncodedString()
    }

    /// The mask's box with a margin of 12 % of its longer side, cut out of the photo; nil when that is (nearly) all of it.
    static func cut(_ cg: CGImage, _ b: [Double]) -> CGImage? {
        let W = Double(cg.width), H = Double(cg.height)
        let margin = 0.12 * max((b[2] - b[0]) * W, (b[3] - b[1]) * H)
        let x0 = max(0, b[0] * W - margin), y0 = max(0, b[1] * H - margin)
        let x1 = min(W, b[2] * W + margin), y1 = min(H, b[3] * H + margin)
        guard (x1 - x0) * (y1 - y0) < 0.9 * W * H else { return nil }
        return cg.cropping(to: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0).integral)
    }

    static func bounds(_ alpha: [UInt8], _ w: Int, _ h: Int) -> [Double]? {
        var x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h { for x in 0..<w where alpha[y * w + x] > 128 {
            x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
        } }
        guard x1 >= x0 else { return nil }
        return [Double(x0) / Double(w), Double(y0) / Double(h), Double(x1 + 1) / Double(w), Double(y1 + 1) / Double(h)]
    }

    static func shares(_ fg: ForegroundInstances) -> [Double]? {
        guard !fg.labels.isEmpty else { return nil }
        var n = [Int](repeating: 0, count: 256)
        for v in fg.labels where v != 0 { n[Int(v)] += 1 }
        let all = n.reduce(0, +)
        guard all > 0 else { return nil }
        return n.filter { $0 > 0 }.sorted(by: >).map { round4(Double($0) / Double(all)) }
    }

    static func corners(_ q: Quad) -> [Double] { q.points.flatMap { [round4($0.x), round4($0.y)] } }
    static func round4(_ v: Double) -> Double { (v * 10000).rounded() / 10000 }

    static func rounded(_ f: ForegroundCues) -> ForegroundCues {
        var r = f
        r.area = round4(f.area); r.fill = round4(f.fill)
        r.iouWithQuad = f.iouWithQuad.map(round4); r.centralShare = f.centralShare.map(round4)
        r.iouWithDocument = f.iouWithDocument.map(round4)
        r.quadFit = f.quadFit.map(round4); r.quadAspect = f.quadAspect.map(round4)
        return r
    }

    // MARK: - info / probe

    static func info() {
        print("#os \(ProcessInfo.processInfo.operatingSystemVersionString)")
        print("#compute \(MLComputeDevice.allComputeDevices.map { "\($0)" })")
        let classify = VNClassifyImageRequest()
        print("#classify revisions \(VNClassifyImageRequest.supportedRevisions.map { $0 }) current \(classify.revision) default \(VNClassifyImageRequest.defaultRevision)")
        classify.revision = VNClassifyImageRequestRevision2
        let names = (try? classify.supportedIdentifiers()) ?? []
        print("L|2|" + names.joined(separator: ","))
        for (name, request) in requests() {
            let stages = (try? request.supportedComputeStageDevices) ?? [:]
            print("#stages \(name) rev \(request.revision): \(stages.map { "\($0.key.rawValue): \($0.value)" })")
        }
    }

    static func requests() -> [(String, VNImageBasedRequest)] {
        [("classify", VNClassifyImageRequest()), ("document", VNDetectDocumentSegmentationRequest()),
         ("rectangles", VisionPaths.sheetRectanglesRequest()), ("foreground", VNGenerateForegroundInstanceMaskRequest())]
    }

    static func probe(_ paths: [String]) {
        for path in paths {
            guard let data = FileManager.default.contents(atPath: path),
                  let cg = ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 640) else {
                print("P|\(path)|unreadable")
                continue
            }
            let name = URL(fileURLWithPath: path).lastPathComponent
            for (kind, request) in requests() {
                let start = Date()
                let handler = VNImageRequestHandler(cgImage: cg, orientation: .up, options: [:])
                do {
                    try handler.perform([request])
                    let ms = Date().timeIntervalSince(start) * 1000
                    print("P|\(name)|\(kind)|ok|\(String(format: "%.0f", ms)) ms|\(summary(request, handler))")
                } catch {
                    print("P|\(name)|\(kind)|FAILED|\(error)")
                }
            }
        }
    }

    static func summary(_ request: VNRequest, _ handler: VNImageRequestHandler) -> String {
        if let r = request as? VNClassifyImageRequest {
            let top = (r.results ?? []).sorted { $0.confidence > $1.confidence }.prefix(8)
            return "\(r.results?.count ?? 0) labels: " + top.map { "\($0.identifier) \(String(format: "%.2f", $0.confidence))" }.joined(separator: ", ")
        }
        if let r = request as? VNDetectDocumentSegmentationRequest {
            return (r.results ?? []).map { "conf \(String(format: "%.2f", $0.confidence))" }.joined(separator: "; ")
        }
        if let r = request as? VNDetectRectanglesRequest { return "\(r.results?.count ?? 0) rectangles" }
        if let r = request as? VNGenerateForegroundInstanceMaskRequest {
            guard let o = r.results?.first else { return "no foreground" }
            let mask = try? o.generateScaledMaskForImage(forInstances: o.allInstances, from: handler)
            return "\(o.allInstances.count) instances, mask \(mask == nil ? "FAILED" : "ok")"
        }
        return ""
    }
}
