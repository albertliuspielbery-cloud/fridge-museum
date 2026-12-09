import CoreGraphics
import Foundation
import ImageIO
import Testing
@testable import FridgeMuseum

/// fix/kind-realdata: the owner's TestFlight 1.5.0 round (camera at 1×). Two takeaway cups standing on a table got
/// "unsure", no question, and a diagnostics card with relief 0.0 % at every percentile. Those zeros were never measured:
/// the brightness detector's "paper" outline sat on the cup, the table was fitted on the ring around it — mostly the wall
/// behind (the card's "~1.01m") — rejected (ring 12 % / 28 % < 45 %), and the check stopped before the relief numbers.
/// The scenes below were also run through a line-by-line port of the old and new algorithms before writing these
/// expectations (the old check gives noPlane with the plane at ≈ 1 m on the first one).
enum CupScene {
    /// A table tilted toward the camera (0.46 m at y = 0.3 … 0.31 m at the bottom) and a wall at 1 m above y = 0.3.
    static func table(_ x: Double, _ y: Double) -> Double { y < 0.3 ? 1.0 : 1 / 0.4 + 1.5 * (y - 0.5) }

    /// The cup's side facing the camera, about `z` metres away and curving back toward its edges.
    static func cup(_ x0: Double, _ x1: Double, _ y0: Double, _ y1: Double, _ z: Double) -> (Double, Double) -> Double {
        { x, y in
            guard x >= x0, x <= x1, y >= y0, y <= y1 else { return 0 }
            let u = (x - (x0 + x1) / 2) / ((x1 - x0) / 2)
            return 1 / CupScene.table(x, y) - (z + 0.03 * u * u)
        }
    }

    /// Portrait like the camera's maps (576 × 768 → 120 × 160 here).
    static var map: DepthMap {
        SyntheticDepth.map(columns: 120, rows: 160, table: { x, y in CupScene.table(x, y) },
                           height: cup(0.36, 0.64, 0.22, 0.78, 0.28))
    }
}

struct KindRealDepthTests {
    typealias S = SyntheticDepth

    /// The regression: an object inside / overlapping the (false) outline is measured — relief well above 0 — with
    /// the table found under it (0.40 m, not the wall at 1 m), and it is a craft.
    @Test func objectUnderAFalseOutlineIsMeasured() {
        let outline = S.quad(0.32, 0.15, 0.75, 0.55)
        for trusted in [false, true] {
            let s = KindClassifier.classify(depth: CupScene.map, paperQuad: outline, outlineTrusted: trusted)
            #expect(s.kind == .craft && s.reason == "tall" && s.basis == .depth)
            #expect(s.scores.measured && s.scores.planeAccepted)
            #expect(s.scores.p98 > 0.1 && s.scores.p90 > 0)
            #expect(s.scores.distance.map { abs($0 - 0.4) < 0.02 } == true)   // the table, not the wall
            #expect(s.scores.background > 0.1)                              // the wall inside the outline was dropped
            #expect(s.scores.lines.contains { $0.hasPrefix("relief p50") })
            #expect(!s.scores.lines.contains("relief not measured"))
        }
    }

    /// An outline almost all on the wall: its ring can't give a table → the middle of the photo is judged instead, and
    /// that only asks.
    @Test func rejectedOutlineFallsBackToTheMiddleAndOnlyAsks() {
        let s = KindClassifier.classify(depth: CupScene.map, paperQuad: S.quad(0.1, 0.02, 0.9, 0.32), outlineTrusted: false)
        #expect(s.kind == .craft && s.scores.region == "center")
        #expect(s.scores.fallback.hasPrefix("noPlane"))
        #expect(s.confidence <= KindClassifier.uncertainCap)
        #expect(s.action(current: .flat) == .suggest(.craft))
        #expect(s.action(current: .craft) == .keep)
        #expect(s.scores.lines.contains { $0.hasPrefix("outline rejected") })
    }

    /// An outline on the cup's smooth side can look like a bent sheet; with the cup standing tall in the middle of the
    /// photo that is no flat verdict (never a switch or a question toward 畫作).
    @Test func outlineOnAnObjectNeverSaysFlat() {
        for trusted in [false, true] {
            let s = KindClassifier.classify(depth: CupScene.map, paperQuad: S.quad(0.3, 0.12, 0.7, 0.5), outlineTrusted: trusted)
            #expect(s.kind != .flat)
            #expect(s.action(current: .craft) == .keep)
        }
    }

    /// Numbers that were not measured are not printed as zeros.
    @Test func unmeasuredReliefIsNotPrintedAsZero() {
        var rng = DeterministicRandom(seed: 9)
        let chaos = DepthMap(width: 120, height: 160, disparity: (0..<(120 * 160)).map { _ in Float(1 + 3 * rng.nextUnit()) })
        let s = KindClassifier.classify(depth: chaos, paperQuad: S.quad(0.2, 0.2, 0.8, 0.8))
        #expect(s.kind == nil && !s.scores.measured && !s.scores.planeAccepted)
        #expect(s.scores.lines.contains("relief not measured"))
        #expect(!s.scores.lines.contains { $0.hasPrefix("relief p50") })
        #expect(s.action(current: .flat) == .keep && s.action(current: .craft) == .keep)
    }

    /// A map that is one value everywhere is degenerate: no verdict (a level table still shows its noise).
    @Test func constantMapIsNotTrusted() {
        let flat = DepthMap(width: 120, height: 160, disparity: [Float](repeating: 2.5, count: 120 * 160))
        let s = KindClassifier.classify(depth: flat, paperQuad: nil)
        #expect(s.kind == nil && s.reason == "flatMap")
        #expect(KindClassifier.classify(depth: S.map(), paperQuad: nil).reason == "level")
        #expect(KindClassifier.classify(depth: S.map(), paperQuad: nil).scores.mapSpread > KindClassifier.minMapSpread)
    }

    /// Shot low over a table (0.24 m at the bottom of the photo, 0.8 m at its far edge) with a wall at 1.2 m above
    /// it: the wall stands "above" the table's plane near its horizon and used to read as a tall object coming in from
    /// the photo's edge ("edgeObject", no opinion; the old port says so). It is background now.
    @Test func wallBehindTheTableIsBackground() {
        let lowAngle = S.map(columns: 120, rows: 160, table: { _, y in y < 0.25 ? 1 / 1.2 : 1 / 0.45 + 4 * (y - 0.5) })
        let s = KindClassifier.classify(depth: lowAngle, paperQuad: nil)
        #expect(s.kind == .flat && s.reason == "level")
        #expect(s.scores.background > 0.1 && s.scores.highAtEdge == 0)
        let withCup = KindClassifier.classify(depth: CupScene.map, paperQuad: nil)
        #expect(withCup.kind == .craft)
    }

    /// A map from another field of view (another constituent camera, a crop): judged on the middle of the photo only,
    /// and only asks. Same field of view: as before.
    @Test func depthFromAnotherFieldOfViewOnlyAsks() {
        var bump = S.map(height: S.dome(0.5, 0.5, 0.15, 0.04))
        let photo = PhotoInfo(pixelWidth: 4032, pixelHeight: 3024, focal35mm: 24)   // f / long side ≈ 0.693
        bump.focalOverLongSide = 0.35
        let other = KindClassifier.classify(depth: bump, paperQuad: S.sheet, photo: photo)
        #expect(other.kind == .craft && other.confidence <= KindClassifier.uncertainCap)
        #expect(other.scores.fovRatio.map { abs($0 - 0.505) < 0.01 } == true)
        #expect(other.scores.region == "center" && other.scores.fallback.hasPrefix("fov"))
        #expect(other.action(current: .flat) == .suggest(.craft))
        bump.focalOverLongSide = 0.69
        let same = KindClassifier.classify(depth: bump, paperQuad: nil, photo: photo)
        #expect(same.action(current: .flat) == .switchTo(.craft))
    }

    /// The photo's focus range (Apple maker note) far from the depth distance: only ask. Close to it: as before.
    @Test func depthFarFromTheFocusDistanceOnlyAsks() {
        let bump = S.map(height: S.dome(0.5, 0.5, 0.15, 0.04))   // table at 0.35 m
        let far = KindClassifier.classify(depth: bump, paperQuad: nil, photo: PhotoInfo(focusNear: 1.5, focusFar: 2.0))
        #expect(far.scores.distanceCheck == "mismatch" && far.confidence <= KindClassifier.uncertainCap)
        #expect(far.action(current: .flat) == .suggest(.craft))
        let near = KindClassifier.classify(depth: bump, paperQuad: nil, photo: PhotoInfo(focusNear: 0.3, focusFar: 0.36))
        #expect(near.scores.distanceCheck == "ok" && near.action(current: .flat) == .switchTo(.craft))
    }
}

struct KindRealCueTests {
    /// Both cups, with the numbers from the owner's diagnostics cards (no usable depth): asked, never switched.
    /// 1: outline 23.2 % (det 0.82) on the cup's bright side; fg 16.9 %, fill 0.67, IoU 0.48, mid 0.53.
    /// 2: outline 39.9 % (det 0.55) mostly beside the cup; fg 13.3 %, fill 0.71, IoU 0.10, mid 0.20 — just under the
    ///    old "outline ≥ 3 × the object" rule (39.9 % vs 3 × 13.3 %), which is why nothing was asked.
    @Test func takeawayCupsAreAskedWithoutUsableDepth() {
        var onCup = PaperDetection(quad: SyntheticDepth.quad(0.3, 0.3, 0.7, 0.88), isGuess: false, method: .detector)
        onCup.detectorScore = 0.82
        let cup1 = ForegroundCues(area: 0.169, fill: 0.67, touchedSides: 0, instances: 1, iouWithQuad: 0.48,
                                  centralShare: 0.53)
        var beside = PaperDetection(quad: SyntheticDepth.quad(0.2, 0.25, 0.77, 0.95), isGuess: false, method: .detector)
        beside.detectorScore = 0.55
        let cup2 = ForegroundCues(area: 0.133, fill: 0.71, touchedSides: 0, instances: 1, iouWithQuad: 0.10,
                                  centralShare: 0.20)
        #expect(abs(onCup.quad.area - 0.232) < 1e-9 && abs(beside.quad.area - 0.399) < 1e-9)
        for (paper, cup) in [(onCup, cup1), (beside, cup2)] {
            #expect(KindClassifier.looksLikeObjectAcrossOutline(paper: paper, foreground: cup))
            let s = KindClassifier.imageCues(current: .flat, paper: paper, foreground: cup)
            #expect(s.kind == .craft && s.basis == .imageCues && s.confidence < KindSuggestion.switchConfidence)
            #expect(s.action(current: .flat) == .suggest(.craft))
            #expect(KindClassifier.imageCues(current: .craft, paper: paper, foreground: cup).kind == nil)
        }
        let o1 = cup1.overlap(quadArea: 0.232), o2 = cup2.overlap(quadArea: 0.399)
        #expect(o1.map { abs($0.outside - 0.23) < 0.01 && abs($0.uncovered - 0.44) < 0.01 } == true)
        #expect(o2.map { abs($0.outside - 0.64) < 0.01 && abs($0.uncovered - 0.88) < 0.01 } == true)
    }

    /// Drawings stay unasked by the new rule: a panel on a busy sticker-book cover inside the book Vision's foreground
    /// covers, a clean sheet whose mask is the outline (also turned in the frame), a figure drawn inside its sheet near
    /// the border, the cup's numbers on Vision's own document outline, and anything in pieces, at the photo's side, in
    /// the outline's middle or matched by a Vision document outline.
    @Test func drawingsAreNotAskedByTheAcrossOutlineRule() {
        func detector(_ q: Quad) -> PaperDetection { PaperDetection(quad: q, isGuess: false, method: .detector) }
        let panel = detector(SyntheticDepth.quad(0.3, 0.3, 0.75, 0.7))     // 18 %
        let book = ForegroundCues(area: 0.35, fill: 0.7, touchedSides: 0, instances: 1, iouWithQuad: 0.51,
                                  centralShare: 0.45)
        let sheet = detector(SyntheticDepth.quad(0.2, 0.2, 0.8, 0.7))     // 30 %
        let wholeSheet = ForegroundCues(area: 0.29, fill: 0.93, touchedSides: 0, instances: 1, iouWithQuad: 0.9,
                                        centralShare: 0.56)
        var turnedSheet = wholeSheet
        turnedSheet.fill = 0.55
        turnedSheet.iouWithQuad = 0.85
        for (p, f) in [(panel, book), (sheet, wholeSheet), (sheet, turnedSheet)] {
            #expect(!KindClassifier.looksLikeObjectAcrossOutline(paper: p, foreground: f))
            #expect(KindClassifier.imageCues(current: .flat, paper: p, foreground: f).kind == nil)
        }
        let figure = ForegroundCues(area: 0.06, fill: 0.5, touchedSides: 0, instances: 1, iouWithQuad: 0.2,
                                    centralShare: 0.6)
        #expect(!KindClassifier.looksLikeObjectAcrossOutline(paper: sheet, foreground: figure))

        let onCup = SyntheticDepth.quad(0.3, 0.3, 0.7, 0.88)
        let cup = ForegroundCues(area: 0.169, fill: 0.67, touchedSides: 0, instances: 1, iouWithQuad: 0.48,
                                 centralShare: 0.53)
        let vision = PaperDetection(quad: onCup, isGuess: false, method: .vision)
        #expect(!KindClassifier.looksLikeObjectAcrossOutline(paper: vision, foreground: cup))
        var pieces = cup
        pieces.instances = 2
        var atSide = cup
        atSide.touchedSides = 1
        var inMiddle = cup
        inMiddle.centralShare = 0.95
        var boxy = cup
        boxy.fill = 0.85
        var sheetDoc = cup
        sheetDoc.iouWithDocument = 0.8
        for f in [pieces, atSide, inMiddle, boxy, sheetDoc] {
            #expect(!KindClassifier.looksLikeObjectAcrossOutline(paper: detector(onCup), foreground: f))
        }
    }

    /// The same, measured from masks as the processor does: a cup whose bright side the outline half covers is asked
    /// about; a figure drawn in the middle of a sheet the detector found is not.
    @Test func measuredCupAcrossAnOutline() throws {
        let W = 300, H = 400
        func cupMask(top: Double = 0.3, bottom: Double = 0.78, wTop: Double = 0.32, wBottom: Double = 0.16,
                     lid: Double = 0.05) -> [UInt8] {
            var a = [UInt8](repeating: 0, count: W * H)
            for y in 0..<H {
                let fy = (Double(y) + 0.5) / Double(H)
                for x in 0..<W {
                    let fx = (Double(x) + 0.5) / Double(W)
                    var inside = false
                    if fy >= top && fy <= bottom {
                        let t = (fy - top) / (bottom - top)
                        inside = abs(fx - 0.5) <= (wTop + (wBottom - wTop) * t) / 2
                    }
                    let dx = (fx - 0.5) / (wTop / 2 + 0.01), dy = (fy - top) / lid
                    if dx * dx + dy * dy <= 1 { inside = true }
                    if inside { a[y * W + x] = 255 }
                }
            }
            return a
        }
        let outline = SyntheticDepth.quad(0.45, 0.4, 0.85, 0.92)
        let paper = PaperDetection(quad: outline, isGuess: false, method: .detector)
        let cup = try #require(ForegroundCues.measure(alpha: cupMask(), width: W, height: H, instances: 1, quad: outline))
        #expect(abs(cup.fill - 0.72) < 0.03 && cup.touchedSides == 0 && abs(cup.area - 0.13) < 0.01)
        let o = try #require(cup.overlap(quadArea: outline.area))
        #expect(o.outside > 0.4 && o.uncovered > 0.6)
        #expect(KindClassifier.imageCues(current: .flat, paper: paper, foreground: cup).reason == "objectAcrossOutline")

        let sheetQuad = SyntheticDepth.quad(0.2, 0.2, 0.8, 0.8)
        let sheet = PaperDetection(quad: sheetQuad, isGuess: false, method: .detector)
        let figure = try #require(ForegroundCues.measure(alpha: cupMask(top: 0.35, bottom: 0.65, wTop: 0.2, wBottom: 0.1, lid: 0.03),
                                                         width: W, height: H, instances: 1, quad: sheetQuad))
        #expect((figure.centralShare ?? 0) > 0.99)
        #expect(KindClassifier.imageCues(current: .flat, paper: sheet, foreground: figure).kind == nil)
    }

    /// Depth that is there but gives no (usable) signal still lets the photo's cues ask; depth that is sure of itself
    /// is kept.
    @Test func depthWithoutASignalStillLetsThePhotoAsk() {
        var depthScores = KindScores()
        depthScores.hasDepth = true
        let noPlane = KindSuggestion.unsure("noPlane", basis: .depth, scores: depthScores)
        let ask = KindSuggestion(kind: .craft, confidence: 0.6, basis: .imageCues, reason: "objectAcrossOutline",
                                 scores: depthScores)
        #expect(KindClassifier.needsImageCues(noPlane))
        let r = KindClassifier.combine(depth: noPlane, cues: ask)
        #expect(r.action(current: .flat) == .suggest(.craft))
        #expect(r.scores.depthVerdict == "unsure (noPlane)")
        #expect(r.scores.lines.contains { $0.hasPrefix("depth said unsure (noPlane)") })
        // a flat verdict made on the middle of the photo after the outline was rejected: the cues still get to ask
        var fallback = depthScores
        fallback.fallback = "noPlane ring 28.2%"
        let weakFlat = KindSuggestion(kind: .flat, confidence: 0.6, basis: .depth, reason: "lowRelief", scores: fallback)
        #expect(KindClassifier.combine(depth: weakFlat, cues: ask).kind == .craft)
        // …and so do other flat verdicts depth isn't sure of (curled edges: the object at the outline's border)
        let curled = KindSuggestion(kind: .flat, confidence: 0.65, basis: .depth, reason: "curledEdges", scores: depthScores)
        #expect(KindClassifier.needsImageCues(curled))
        #expect(KindClassifier.combine(depth: curled, cues: ask).action(current: .flat) == .suggest(.craft))
        // on a 勞作 capture the cues have nothing to add: depth's question stays
        let none0 = KindSuggestion.unsure("noCue", basis: .imageCues, scores: depthScores)
        #expect(KindClassifier.combine(depth: curled, cues: none0) == curled)
        // depth sure of itself: kept
        let level = KindSuggestion(kind: .flat, confidence: 0.9, basis: .depth, reason: "level", scores: depthScores)
        #expect(!KindClassifier.needsImageCues(level))
        #expect(KindClassifier.combine(depth: level, cues: ask) == level)
        let tall = KindSuggestion(kind: .craft, confidence: 0.92, basis: .depth, reason: "tall", scores: depthScores)
        #expect(KindClassifier.combine(depth: tall, cues: ask) == tall)
        // neither has an opinion: the cues' answer, with depth's reason kept for the card
        let none = KindSuggestion.unsure("noCue", basis: .imageCues, scores: depthScores)
        let r2 = KindClassifier.combine(depth: noPlane, cues: none)
        #expect(r2.kind == nil && r2.basis == .imageCues && r2.scores.depthVerdict == "unsure (noPlane)")
    }
}

struct CloseFocusDetectorTests {
    @Test func lensStuckAtItsNearestFocusIsTooClose() {
        var d = CloseFocusDetector()
        do { let r = d.update(lensPosition: 0, adjusting: true, now: 0); #expect(!r) }
        do { let r = d.update(lensPosition: 0.01, adjusting: false, now: 0.5); #expect(!r) }
        do { let r = d.update(lensPosition: 0, adjusting: false, now: 0.85); #expect(r) }
        // it stays until the lens has clearly moved off its limit, settled, for a moment
        do { let r = d.update(lensPosition: 0.08, adjusting: false, now: 1.0); #expect(r) }
        do { let r = d.update(lensPosition: 0.3, adjusting: false, now: 1.2); #expect(r) }
        do { let r = d.update(lensPosition: 0.3, adjusting: true, now: 1.5); #expect(r) }
        do { let r = d.update(lensPosition: 0.3, adjusting: false, now: 1.6); #expect(r) }
        do { let r = d.update(lensPosition: 0.35, adjusting: false, now: 2.3); #expect(!r) }
    }

    @Test func ordinaryFocusingNeverWarns() {
        var d = CloseFocusDetector()
        var t = 0.0
        for i in 0..<40 {
            do { let r = d.update(lensPosition: 0.4, adjusting: i % 10 < 3, now: t); #expect(!r) }
            t += 0.125
        }
        // passing the limit for a moment
        do { let r = d.update(lensPosition: 0.02, adjusting: true, now: t); #expect(!r) }
        do { let r = d.update(lensPosition: 0.1, adjusting: false, now: t + 0.125); #expect(!r) }
    }

    @Test func endlessHuntingIsTooClose() {
        var d = CloseFocusDetector()
        var t = 0.0
        while t < 2.4 {
            do { let r = d.update(lensPosition: 0.2, adjusting: true, now: t); #expect(!r) }
            t += 0.125
        }
        do { let r = d.update(lensPosition: 0.15, adjusting: true, now: 2.6); #expect(r) }
        d.reset()
        #expect(!d.tooClose)
    }
}

struct CaptureInfoTests {
    @Test func captureRecordLineAndLog() throws {
        var r = CaptureRecord()
        r.date = Date(timeIntervalSinceReferenceDate: 1000)
        r.sourceDevice = "AVCaptureDeviceTypeBuiltInUltraWideCamera"
        r.zoom = 2
        r.lens = CameraLens.main.rawValue
        r.depthRequested = true
        r.depthInPhoto = false
        r.lensPosition = 0
        r.minimumFocusDistanceMM = 200
        r.tooCloseHint = true
        let line = r.summary
        #expect(line.contains("shot by UltraWideCamera") && line.contains("zoom 2.0 (1×)"))
        #expect(line.contains("depth on→NO") && line.contains("minFocus 200mm") && line.contains("TOO CLOSE"))
        // the capture log is JSON
        let back = try JSONDecoder().decode(CaptureRecord.self, from: JSONEncoder().encode(r))
        #expect(back == r)
    }

    @Test func photoInfoReadsTheLensFromEXIF() throws {
        let ctx = try #require(CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.8, blue: 0.7, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let image = try #require(ctx.makeImage())
        let out = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(out as CFMutableData, "public.jpeg" as CFString, 1, nil))
        let props: [String: Any] = [
            kCGImagePropertyExifDictionary as String: [
                kCGImagePropertyExifFocalLenIn35mmFilm as String: 24,
                kCGImagePropertyExifFocalLength as String: 6.765,
                kCGImagePropertyExifLensModel as String: "iPhone 15 Pro back triple camera 6.765mm f/1.78",
            ] as [String: Any],
            kCGImagePropertyTIFFDictionary as String: [
                kCGImagePropertyTIFFMake as String: "Apple",
                kCGImagePropertyTIFFModel as String: "iPhone 15 Pro",
            ] as [String: Any],
        ]
        CGImageDestinationAddImage(destination, image, props as CFDictionary)
        #expect(CGImageDestinationFinalize(destination))
        let info = try #require(PhotoInfo.read(from: out as Data))
        #expect(info.fileType == "jpeg" && info.pixelWidth == 64 && info.pixelHeight == 48 && !info.hasDepth)
        #expect(info.focal35mm == 24)
        #expect(abs((info.focalOverLongSide ?? 0) - 24 * 1.25 / 43.27) < 1e-6)
        #expect(info.lensModel?.contains("6.765mm") == true)
        #expect(info.lensSummary.contains("back triple camera 6.765mm f/1.78") && info.lensSummary.contains("24mm"))
        if info.model == "iPhone 15 Pro" { #expect(!info.lensSummary.contains("iPhone 15 Pro back")) }
        #expect(info.focusRange == nil)
    }

    @Test func focusRangeOnlyWhenPlausible() {
        #expect(PhotoInfo.focusRange([0.29, 0.35]) == 0.29...0.35)
        #expect(PhotoInfo.focusRange([NSNumber(value: 0.29), NSNumber(value: 0.35)]) == 0.29...0.35)
        #expect(PhotoInfo.focusRange([0.35, 0.29]) == 0.29...0.35)   // order in the maker note isn't guaranteed
        #expect(PhotoInfo.focusRange([0.0, 0.3]) == nil)
        #expect(PhotoInfo.focusRange([0.3]) == nil)
        #expect(PhotoInfo.focusRange("0.3") == nil)
        #expect(PhotoInfo.focusRange(nil) == nil)
    }
}

struct DiagnosticsExportTests {
    private func photo() throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: 80, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.5, green: 0.6, blue: 0.7, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 80, height: 60))
        let image = try #require(ctx.makeImage())
        return try #require(ImageEncoding.jpegData(image, quality: 0.9))
    }

    /// The original goes out byte for byte (its depth map and EXIF inside), with a JSON of how it was taken and what the
    /// check said.
    @Test func exportsTheStoredBytesAndAJSON() throws {
        let original = try photo()
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fm-export-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        var scores = KindScores()
        scores.hasDepth = true
        let suggestion = KindSuggestion.unsure("noPlane", basis: .depth, scores: scores)
        var record = CaptureRecord()
        record.date = Date(timeIntervalSinceReferenceDate: 0)
        record.sourceDevice = "AVCaptureDeviceTypeBuiltInWideAngleCamera"
        let detection = PaperDetection(quad: .inset(0.1), isGuess: false, method: .detector)
        let urls = try DiagnosticsExport.write(original: original, artworkID: UUID(), kindNow: .flat, suggestion: suggestion,
                                               capture: record, detection: detection, device: "iPhone16,1",
                                               app: "1.5.0 (1)", system: "iOS 27.0",
                                               now: Date(timeIntervalSinceReferenceDate: 0), directory: dir)
        #expect(urls.count == 2)
        #expect(urls.first?.pathExtension == "jpg" && urls.last?.pathExtension == "json")
        #expect(try Data(contentsOf: urls[0]) == original)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: urls[1]))
        let json = try #require(object as? [String: Any])
        #expect(json["device"] as? String == "iPhone16,1" && json["kindNow"] as? String == "flat")
        #expect(json["reason"] as? String == "noPlane" && json["action"] as? String == "keep")
        #expect((json["capture"] as? [String: Any])?["sourceDevice"] as? String == "AVCaptureDeviceTypeBuiltInWideAngleCamera")
        #expect((json["paper"] as? [String: Any])?["method"] as? String == "detector")
        #expect((json["lines"] as? [String])?.contains("relief not measured") == true)
        #expect((json["photo"] as? [String: Any])?["fileType"] as? String == "jpeg")
    }

    @Test func fileTypeAndNameFromTheBytes() throws {
        #expect(DiagnosticsExport.fileExtension(for: Data([0xFF, 0xD8, 0xFF, 0xE0]), photo: nil) == "jpg")
        var heic = Data([0, 0, 0, 0x18])
        heic.append(contentsOf: Array("ftypheic".utf8))
        heic.append(Data(count: 8))
        #expect(DiagnosticsExport.fileExtension(for: heic, photo: nil) == "heic")
        #expect(DiagnosticsExport.fileExtension(for: Data([1, 2, 3]), photo: nil) == "bin")
        #expect(DiagnosticsExport.fileExtension(for: Data(), photo: PhotoInfo(fileType: "heic")) == "heic")
        let id = try #require(UUID(uuidString: "ABCDEF00-0000-0000-0000-000000000000"))
        let stem = DiagnosticsExport.fileStem(artworkID: id, date: Date())
        #expect(stem.hasPrefix("FridgeMuseum-") && stem.hasSuffix("-abcd"))
    }
}
