import AVFoundation
import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import Testing
@testable import FridgeMuseum

/// 1.5 自動判斷畫作／勞作 and the depth-assisted craft cut-out, on synthetic depth maps (the Simulator has no depth
/// camera). Distances in metres; heights stand along the viewing ray, as the classifier measures them. The scenarios
/// were also run through a line-by-line port of the algorithms before writing these expectations.
enum SyntheticDepth {
    /// A table at `table(x, y)` disparity (1/m) with things of `height(x, y)` metres on it; relative Gaussian noise on
    /// the distance and random holes, both from a fixed seed. (`columns` / `rows`: the map's size — not `height`, which is
    /// the relief closure's label; a duplicate label would bind `height:` to the size.)
    static func map(columns w: Int = 160, rows h: Int = 120, noise: Double = 0.003, holes: Double = 0, seed: UInt64 = 7,
                    table: (Double, Double) -> Double = { _, _ in 1 / 0.35 },
                    height: (Double, Double) -> Double = { _, _ in 0 }) -> DepthMap {
        var rng = DeterministicRandom(seed: seed)
        var d = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let fx = (Double(x) + 0.5) / Double(w), fy = (Double(y) + 0.5) / Double(h)
                var z = 1 / table(fx, fy) - height(fx, fy)
                if noise > 0 {
                    let u1 = max(1e-12, rng.nextUnit()), u2 = rng.nextUnit()
                    z *= 1 + noise * (-2 * log(u1)).squareRoot() * cos(2 * Double.pi * u2)
                }
                if holes > 0 && rng.nextUnit() < holes { continue }
                d[y * w + x] = Float(1 / z)
            }
        }
        return DepthMap(width: w, height: h, disparity: d)
    }

    /// A dome of radius `r` (share of the width; round on a 4:3 photo) and height `top`.
    static func dome(_ cx: Double, _ cy: Double, _ r: Double, _ top: Double) -> (Double, Double) -> Double {
        { x, y in
            let dx = x - cx, dy = (y - cy) / (4.0 / 3.0)
            let q = (dx * dx + dy * dy).squareRoot() / r
            return q < 1 ? top * (1 - q * q).squareRoot() : 0
        }
    }

    static func quad(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Quad {
        Quad(topLeft: .init(x: x0, y: y0), topRight: .init(x: x1, y: y0),
             bottomRight: .init(x: x1, y: y1), bottomLeft: .init(x: x0, y: y1))
    }

    static let sheet = quad(0.2, 0.2, 0.8, 0.8)
}

struct KindClassifierTests {
    typealias S = SyntheticDepth

    @Test func levelTableIsFlat() {
        let s = KindClassifier.classify(depth: S.map(), paperQuad: nil)
        #expect(s.kind == .flat && s.reason == "level" && s.basis == .depth)
        #expect(s.confidence >= KindSuggestion.switchConfidence)
        #expect(s.action(current: .flat) == .keep)
        #expect(s.action(current: .craft) == .switchTo(.flat))
    }

    @Test func tiltedTableIsFlat() {
        let tilted = S.map(table: { x, y in 1 / 0.4 + 1.2 * (y - 0.5) + 0.3 * (x - 0.5) })
        let s = KindClassifier.classify(depth: tilted, paperQuad: nil)
        #expect(s.kind == .flat && s.reason == "level")
    }

    @Test func bumpIsCraft() {
        let s = KindClassifier.classify(depth: S.map(height: S.dome(0.5, 0.5, 0.15, 0.04)), paperQuad: nil)
        #expect(s.kind == .craft && s.reason == "tall")
        #expect(s.confidence >= KindSuggestion.switchConfidence)
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(s.scores.peak > 0.1)
    }

    @Test func smallTallObjectIsCraft() {
        let s = KindClassifier.classify(depth: S.map(height: S.dome(0.5, 0.5, 0.05, 0.06)), paperQuad: nil)
        #expect(s.kind == .craft && s.confidence >= KindSuggestion.switchConfidence)
    }

    @Test func noisyTableWithHolesIsStillFlat() {
        let s = KindClassifier.classify(depth: S.map(noise: 0.006, holes: 0.25), paperQuad: nil)
        #expect(s.kind == .flat)
        #expect(s.scores.valid > 0.7 && s.scores.valid < 0.8)
    }

    @Test func mostlyHolesHasNoOpinion() {
        let s = KindClassifier.classify(depth: S.map(noise: 0.006, holes: 0.65), paperQuad: nil)
        #expect(s.kind == nil && s.reason == "holes")
        #expect(s.action(current: .flat) == .keep && s.action(current: .craft) == .keep)
    }

    /// Stickers (1 mm) and cotton balls (9 mm) on a drawing: a collage is a drawing.
    @Test func collageOnASheetIsFlat() {
        var rng = DeterministicRandom(seed: 11)
        var centres: [(Double, Double)] = []
        for _ in 0..<40 {
            let x = 0.22 + 0.56 * rng.nextUnit()
            let y = 0.22 + 0.56 * rng.nextUnit()
            centres.append((x, y))
        }
        let stickers = S.map(height: { x, y in
            centres.contains { abs(x - $0.0) < 0.02 && abs(y - $0.1) < 0.02 * 4 / 3 } ? 0.001 : 0
        })
        let s1 = KindClassifier.classify(depth: stickers, paperQuad: S.sheet)
        #expect(s1.kind == .flat && s1.reason == "level")
        #expect(KindClassifier.classify(depth: stickers, paperQuad: nil).kind == .flat)

        let balls = [(0.3, 0.3), (0.45, 0.35), (0.6, 0.3), (0.7, 0.5), (0.35, 0.6), (0.55, 0.65), (0.4, 0.45), (0.65, 0.7)]
            .map { S.dome($0.0, $0.1, 0.05, 0.009) }
        let cotton = S.map(height: { x, y in balls.map { $0(x, y) }.max() ?? 0 })
        let s2 = KindClassifier.classify(depth: cotton, paperQuad: S.sheet)
        #expect(s2.kind == .flat && s2.reason == "lowRelief")
        #expect(s2.confidence >= KindSuggestion.switchConfidence)
        #expect(s2.scores.raised > 0.05)
    }

    @Test func clayOnPaperIsCraft() {
        let blobs = [S.dome(0.4, 0.42, 0.08, 0.03), S.dome(0.6, 0.5, 0.08, 0.03), S.dome(0.48, 0.65, 0.08, 0.03)]
        let clay = S.map(height: { x, y in blobs.map { $0(x, y) }.max() ?? 0 })
        let s = KindClassifier.classify(depth: clay, paperQuad: S.sheet)
        #expect(s.kind == .craft && s.confidence >= KindSuggestion.switchConfidence)
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(KindClassifier.classify(depth: clay, paperQuad: nil).kind == .craft)
    }

    /// Curled edges, a sheet bent into a U, a tent fold: paper, never switched to 勞作.
    @Test func bentPaperIsNeverSwitchedToCraft() {
        let sheet = S.quad(0.15, 0.15, 0.85, 0.85)
        func onSheet(_ f: @escaping (Double, Double) -> Double) -> (Double, Double) -> Double {
            { x, y in (0.15...0.85).contains(x) && (0.15...0.85).contains(y) ? f(x, y) : 0 }
        }
        let shapes: [(Double, Double) -> Double] = [
            onSheet { x, _ in
                let t = (abs(x - 0.5) - 0.2) / 0.15
                return t > 0 ? 0.025 * t * t : 0
            },
            onSheet { x, _ in 0.03 * ((x - 0.5) / 0.35) * ((x - 0.5) / 0.35) },
            onSheet { x, _ in 0.03 * max(0, 1 - abs(x - 0.5) / 0.35) },
        ]
        for shape in shapes {
            let s = KindClassifier.classify(depth: S.map(height: shape), paperQuad: sheet)
            #expect(s.kind != .craft)
            #expect(s.action(current: .flat) == .keep)
            if case .switchTo = s.action(current: .craft) { Issue.record("a bent sheet must not switch by itself") }
        }
    }

    /// A whole sheet lifted 2.5 cm (on a book): with the outline it is a drawing (asked, not switched); without the
    /// outline it looks like a block — still only a question.
    @Test func drawingOnABookOnlyAsks() {
        let book = S.map(height: { x, y in (0.18...0.82).contains(x) && (0.18...0.82).contains(y) ? 0.025 : 0 })
        let withSheet = KindClassifier.classify(depth: book, paperQuad: S.sheet)
        #expect(withSheet.kind == .flat && withSheet.reason == "raisedSheet")
        #expect(withSheet.action(current: .flat) == .keep)
        let without = KindClassifier.classify(depth: book, paperQuad: nil)
        #expect(without.reason == "slab")
        #expect(without.action(current: .flat) == .suggest(.craft))
    }

    @Test func floorBeyondTheTableIsIgnored() {
        let s = KindClassifier.classify(depth: S.map(table: { _, y in y < 0.2 ? 1 / 1.2 : 1 / 0.35 }), paperQuad: nil)
        #expect(s.kind == .flat)
    }

    @Test func handAtTheEdgeHasNoOpinion() {
        let hand = S.map(height: { x, y in x < 0.25 && y > 0.4 && y < 0.6 ? 0.05 : 0 })
        #expect(KindClassifier.classify(depth: hand, paperQuad: S.sheet).reason == "edgeObject")
        #expect(KindClassifier.classify(depth: hand, paperQuad: nil).kind == nil)
    }

    @Test func noisyDepthOnlyAsks() {
        let noisy = KindClassifier.classify(depth: S.map(noise: 0.015), paperQuad: nil)
        #expect(noisy.kind == .flat && noisy.confidence < KindSuggestion.switchConfidence)
        #expect(noisy.action(current: .craft) == .suggest(.flat))
        let tooNoisy = KindClassifier.classify(depth: S.map(noise: 0.025), paperQuad: nil)
        #expect(tooNoisy.kind == nil && tooNoisy.reason == "noisy")
    }

    @Test func classificationIsDeterministic() {
        let m = S.map(height: S.dome(0.45, 0.55, 0.1, 0.03))
        #expect(KindClassifier.classify(depth: m, paperQuad: S.sheet) == KindClassifier.classify(depth: m, paperQuad: S.sheet))
    }
}

struct KindSuggestionTests {
    private func suggestion(_ kind: ArtworkKind?, _ confidence: Double, _ basis: KindSuggestion.Basis) -> KindSuggestion {
        KindSuggestion(kind: kind, confidence: confidence, basis: basis, reason: "test", scores: KindScores())
    }

    @Test func onlyConfidentDepthSwitches() {
        #expect(suggestion(.craft, 0.8, .depth).action(current: .flat) == .switchTo(.craft))
        #expect(suggestion(.craft, 0.7, .depth).action(current: .flat) == .suggest(.craft))
        #expect(suggestion(.craft, 0.95, .imageCues).action(current: .flat) == .suggest(.craft))
        #expect(suggestion(.craft, 0.5, .depth).action(current: .flat) == .keep)
        #expect(suggestion(.craft, 0.95, .depth).action(current: .craft) == .keep)
        #expect(suggestion(nil, 0.95, .depth).action(current: .flat) == .keep)
    }

    @Test func flatCaptureWithoutSheetAsksAboutAnObject() {
        let paper = PaperDetection(quad: .full, isGuess: true, method: .none)
        let figure = ForegroundCues(area: 0.15, fill: 0.5, touchedSides: 0, instances: 1, iouWithQuad: nil)
        let s = KindClassifier.imageCues(current: .flat, paper: paper, foreground: figure)
        #expect(s.kind == .craft && s.basis == .imageCues)
        #expect(s.action(current: .flat) == .suggest(.craft))
        // box-like foreground (a sheet the detector missed): no question
        let sheetLike = ForegroundCues(area: 0.4, fill: 0.9, touchedSides: 0, instances: 1, iouWithQuad: nil)
        #expect(KindClassifier.imageCues(current: .flat, paper: paper, foreground: sheetLike).kind == nil)
        // a sheet was found: nothing to ask
        let found = PaperDetection(quad: SyntheticDepth.sheet, isGuess: false, method: .vision)
        #expect(KindClassifier.imageCues(current: .flat, paper: found, foreground: figure).kind == nil)
    }

    @Test func craftCaptureOfASheetAsksAboutDrawing() {
        let found = PaperDetection(quad: SyntheticDepth.sheet, isGuess: false, method: .vision)
        let sheet = ForegroundCues(area: 0.36, fill: 0.95, touchedSides: 0, instances: 1, iouWithQuad: 0.9)
        let s = KindClassifier.imageCues(current: .craft, paper: found, foreground: sheet)
        #expect(s.kind == .flat && s.action(current: .craft) == .suggest(.flat))
        let objectOnSheet = ForegroundCues(area: 0.1, fill: 0.6, touchedSides: 0, instances: 1, iouWithQuad: 0.3)
        #expect(KindClassifier.imageCues(current: .craft, paper: found, foreground: objectOnSheet).kind == nil)
        let detectorOnly = PaperDetection(quad: SyntheticDepth.sheet, isGuess: false, method: .detector)
        #expect(KindClassifier.imageCues(current: .craft, paper: detectorOnly, foreground: sheet).kind == nil)
    }

    /// 1.5.0 TestFlight: a marker box on a white marble table, no depth. The brightness detector took the bright
    /// tabletop (47.5 % of the photo) for the sheet and the box sat in one corner of it: now a question, never a switch.
    @Test func boxOnABrightTableAsksWithoutDepth() {
        var table = PaperDetection(quad: SyntheticDepth.quad(0.05, 0.3, 0.75, 0.98), isGuess: false, method: .detector)
        table.detectorScore = 0.55
        let box = ForegroundCues(area: 0.05, fill: 0.85, touchedSides: 0, instances: 1, iouWithQuad: 0.1,
                                 centralShare: 0.3)
        let s = KindClassifier.imageCues(current: .flat, paper: table, foreground: box)
        #expect(s.kind == .craft && s.reason == "objectOnTable" && s.basis == .imageCues)
        #expect(s.confidence < KindSuggestion.switchConfidence)
        #expect(s.action(current: .flat) == .suggest(.craft))
        #expect(s.scores.paperScore == 0.55 && s.scores.paper == "detector")
        // seen at 0.5× it is a quarter of the size: still asked
        var small = box
        small.area = 0.013
        small.iouWithQuad = 0.03
        #expect(KindClassifier.imageCues(current: .flat, paper: table, foreground: small).reason == "objectOnTable")
        // already a craft: nothing to ask
        #expect(KindClassifier.imageCues(current: .craft, paper: table, foreground: box).kind == nil)
    }

    /// Drawings are not asked about: Vision's own sheet outline (the sticker colouring book), a detector outline that is
    /// the sheet, a drawn figure in the middle of its sheet, white paper on a white table that Vision's document
    /// outline saw, and anything that runs off the photo, comes in many pieces or is sheet-sized.
    @Test func drawingsAreNotAskedAboutWithoutDepth() {
        let book = PaperDetection(quad: SyntheticDepth.quad(0.3, 0.3, 0.72, 0.72), isGuess: false, method: .vision)
        let stickers = ForegroundCues(area: 0.06, fill: 0.5, touchedSides: 0, instances: 3, iouWithQuad: 0.2,
                                      centralShare: 0.5)
        #expect(KindClassifier.imageCues(current: .flat, paper: book, foreground: stickers).kind == nil)

        let detectorSheet = PaperDetection(quad: SyntheticDepth.sheet, isGuess: false, method: .detector)
        let wholeSheet = ForegroundCues(area: 0.35, fill: 0.95, touchedSides: 0, instances: 1, iouWithQuad: 0.92,
                                        centralShare: 0.56)
        #expect(KindClassifier.imageCues(current: .flat, paper: detectorSheet, foreground: wholeSheet).kind == nil)
        let drawnFigure = ForegroundCues(area: 0.08, fill: 0.45, touchedSides: 0, instances: 1, iouWithQuad: 0.22,
                                         centralShare: 1)
        #expect(KindClassifier.imageCues(current: .flat, paper: detectorSheet, foreground: drawnFigure).kind == nil)
        #expect(KindClassifier.imageCues(current: .flat, paper: detectorSheet, foreground: nil).kind == nil)

        var whiteOnWhite = PaperDetection(quad: SyntheticDepth.quad(0.05, 0.3, 0.75, 0.98), isGuess: false, method: .detector)
        whiteOnWhite.document = SyntheticDepth.quad(0.1, 0.55, 0.4, 0.95)
        let paperSheet = ForegroundCues(area: 0.12, fill: 0.9, touchedSides: 0, instances: 1, iouWithQuad: 0.25,
                                        centralShare: 0.75, iouWithDocument: 0.9)
        #expect(KindClassifier.imageCues(current: .flat, paper: whiteOnWhite, foreground: paperSheet).kind == nil)

        let table = PaperDetection(quad: SyntheticDepth.quad(0.05, 0.3, 0.75, 0.98), isGuess: false, method: .detector)
        let box = ForegroundCues(area: 0.05, fill: 0.85, touchedSides: 0, instances: 1, iouWithQuad: 0.1,
                                 centralShare: 0.3)
        var hand = box
        hand.touchedSides = 2
        var pieces = box
        pieces.instances = 5
        var sheetSized = box
        sheetSized.area = 0.4
        var inTheMiddle = box
        inTheMiddle.centralShare = 0.95
        var tiny = box
        tiny.area = 0.005
        var noOutlineMeasure = box
        noOutlineMeasure.centralShare = nil
        for f in [hand, pieces, sheetSized, inTheMiddle, tiny, noOutlineMeasure] {
            #expect(KindClassifier.imageCues(current: .flat, paper: table, foreground: f).kind == nil)
        }
    }

    /// The same two cases measured from synthetic masks, as the processor does: a box near the corner of a big bright
    /// outline is asked about; a figure drawn in the middle of its sheet, and a white sheet Vision's document saw, are not.
    @Test func measuredMasksTellABoxOnTheTableFromADrawing() throws {
        let W = 400, H = 300
        func mask(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> [UInt8] {
            var a = [UInt8](repeating: 0, count: W * H)
            for y in 0..<H {
                let fy = (Double(y) + 0.5) / Double(H)
                for x in 0..<W {
                    let fx = (Double(x) + 0.5) / Double(W)
                    if fx >= x0 && fx < x1 && fy >= y0 && fy < y1 { a[y * W + x] = 255 }
                }
            }
            return a
        }
        let tableQuad = SyntheticDepth.quad(0.05, 0.3, 0.75, 0.98)
        let table = PaperDetection(quad: tableQuad, isGuess: false, method: .detector)
        let box = try #require(ForegroundCues.measure(alpha: mask(0.52, 0.72, 0.72, 0.95), width: W, height: H,
                                                      instances: 1, quad: tableQuad))
        #expect(abs(box.area - 0.046) < 0.005 && box.touchedSides == 0)
        #expect((box.iouWithQuad ?? 1) < 0.15 && (box.centralShare ?? 1) < 0.7 && box.iouWithDocument == nil)
        #expect(KindClassifier.imageCues(current: .flat, paper: table, foreground: box).reason == "objectOnTable")

        let sheet = PaperDetection(quad: SyntheticDepth.sheet, isGuess: false, method: .detector)
        let figure = try #require(ForegroundCues.measure(alpha: mask(0.4, 0.38, 0.6, 0.62), width: W, height: H,
                                                         instances: 1, quad: SyntheticDepth.sheet))
        #expect((figure.centralShare ?? 0) > 0.99)
        #expect(KindClassifier.imageCues(current: .flat, paper: sheet, foreground: figure).kind == nil)

        let documentQuad = SyntheticDepth.quad(0.1, 0.55, 0.4, 0.95)
        var whiteOnWhite = table
        whiteOnWhite.document = documentQuad
        let paper = try #require(ForegroundCues.measure(alpha: mask(0.1, 0.55, 0.4, 0.95), width: W, height: H,
                                                        instances: 1, quad: tableQuad, document: documentQuad))
        #expect((paper.iouWithDocument ?? 0) > 0.9 && (paper.centralShare ?? 1) < 0.9)
        #expect(KindClassifier.imageCues(current: .flat, paper: whiteOnWhite, foreground: paper).kind == nil)
    }

    @Test func foregroundCuesMeasureShape() throws {
        let W = 400, H = 300
        var rect = [UInt8](repeating: 0, count: W * H)
        var disc = rect
        for y in 0..<H {
            for x in 0..<W {
                if x >= 80 && x < 320 && y >= 60 && y < 240 { rect[y * W + x] = 255 }
                let dx = Double(x) - 200, dy = Double(y) - 150
                if dx * dx + dy * dy < 100 * 100 { disc[y * W + x] = 255 }
            }
        }
        let quad = SyntheticDepth.quad(0.2, 0.2, 0.8, 0.8)
        let r = try #require(ForegroundCues.measure(alpha: rect, width: W, height: H, instances: 1, quad: quad))
        #expect(r.fill > 0.97 && r.touchedSides == 0)
        #expect((r.iouWithQuad ?? 0) > 0.95)
        #expect(abs(r.area - 0.36) < 0.02)
        let c = try #require(ForegroundCues.measure(alpha: disc, width: W, height: H, instances: 1, quad: nil))
        #expect(abs(c.fill - Double.pi / 4) < 0.05)
        #expect(ForegroundCues.measure(alpha: [UInt8](repeating: 0, count: W * H), width: W, height: H,
                                       instances: 0, quad: nil) == nil)
    }

    /// 收進這次 / 存到手機 never count an automatic switch whose card hasn't been on screen yet (a tool panel hid it):
    /// the tap only brings the card up. A question, or a switch already seen, doesn't hold them.
    @Test func keepWaitsForAnUnseenSwitch() {
        let toCraft = KindAdvice(mode: .switched, from: .flat, to: .craft)
        #expect(KindAdvice.keepWaitsForCard(toCraft, seen: false))
        #expect(!KindAdvice.keepWaitsForCard(toCraft, seen: true))
        #expect(KindAdvice.keepWaitsForCard(KindAdvice(mode: .switched, from: .craft, to: .flat), seen: false))
        #expect(!KindAdvice.keepWaitsForCard(KindAdvice(mode: .suggested, from: .flat, to: .craft), seen: false))
        #expect(!KindAdvice.keepWaitsForCard(nil, seen: false))
    }
}

struct TablePlaneTests {
    @Test func fitIgnoresOutliers() throws {
        let w = 80, h = 60
        var rng = DeterministicRandom(seed: 3)
        var d = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let fx = (Double(x) + 0.5) / Double(w), fy = (Double(y) + 0.5) / Double(h)
                var v = 2.5 + 0.6 * (fx - 0.5) - 0.4 * (fy - 0.5)
                if rng.nextUnit() < 0.3 { v *= 1.3 }       // 30 % of the readings are something on the table
                d[y * w + x] = Float(v)
            }
        }
        let fit = try #require(TablePlane.fit(DepthMap(width: w, height: h, disparity: d), points: Array(0..<(w * h))))
        #expect(abs(fit.plane.a - 0.6) < 1e-3 && abs(fit.plane.b + 0.4) < 1e-3 && abs(fit.plane.c - 2.5) < 1e-3)
        #expect(abs(fit.inlierFraction - 0.7) < 0.05)
        #expect(fit.plausibleDistance.map { abs($0 - 0.4) < 0.01 } == true)
    }

    @Test func reliefIsHeightOverDistance() {
        // table at 35 cm, one reading 3.5 cm above it: 10 % of the distance
        let plane = DepthPlane(a: 0, b: 0, c: 1 / 0.35)
        let map = DepthMap(width: 2, height: 1, disparity: [Float(1 / 0.35), Float(1 / 0.315)])
        let r = TablePlane.relief(map, plane)
        #expect(abs(r[0]) < 1e-5 && abs(r[1] - 0.1) < 1e-4)
    }

    @Test func downsamplingAveragesValidReadings() {
        let nan = Float.nan
        let m = DepthMap(width: 4, height: 4, disparity: [
            1, 1, 2, 0,
            1, 1, 0, 0,
            3, 3, 4, nan,
            0, 0, 4, 4,
        ])
        let s = m.downsampled(maxEdge: 2)
        #expect(s.width == 2 && s.height == 2)
        #expect(s.disparity == [1, 0, 3, 4])      // one reading in four is a hole; two are enough
        #expect(s.sourceWidth == 4)
    }

    @Test func plainPhotoHasNoDepth() throws {
        let ctx = try #require(CGContext(data: nil, width: 64, height: 48, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.8, blue: 0.7, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 48))
        let image = try #require(ctx.makeImage())
        let jpeg = try #require(ImageEncoding.jpegData(image, quality: 0.9))
        #expect(DepthReader.read(from: jpeg) == nil)
        #expect(DepthReader.read(from: Data([1, 2, 3])) == nil)
    }

    /// Depth stored as distance (not disparity) is converted when read — the conversion is only tried for a type
    /// AVFoundation lists for the map (anything else would raise an Objective-C exception). Returns early where this
    /// platform can't build or embed a depth map.
    @Test func depthStoredAsDistanceIsConverted() throws {
        let w = 64, h = 48
        var metres = [Float](repeating: 0.35, count: w * h)
        for y in 16..<32 { for x in 24..<40 { metres[y * w + x] = 0.30 } }
        let bytes = metres.withUnsafeBufferPointer { Data(buffer: $0) }
        let description: [String: Any] = [
            kCGImagePropertyWidth as String: w, kCGImagePropertyHeight as String: h,
            kCGImagePropertyBytesPerRow as String: w * 4,
            kCGImagePropertyPixelFormat as String: kCVPixelFormatType_DepthFloat32,
        ]
        let info: [AnyHashable: Any] = [
            kCGImageAuxiliaryDataInfoData as String: bytes,
            kCGImageAuxiliaryDataInfoDataDescription as String: description,
            kCGImageAuxiliaryDataInfoMetadata as String: CGImageMetadataCreateMutable(),
        ]
        guard let depth = try? AVDepthData(fromDictionaryRepresentation: info) else { return }
        var writtenType: NSString?
        guard let aux = depth.dictionaryRepresentation(forAuxiliaryDataType: &writtenType),
              let auxType = writtenType else { return }

        let ctx = try #require(CGContext(data: nil, width: 640, height: 480, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.8, blue: 0.7, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 640, height: 480))
        let image = try #require(ctx.makeImage())
        let out = NSMutableData()
        let destination = try #require(CGImageDestinationCreateWithData(out as CFMutableData, "public.jpeg" as CFString, 1, nil))
        CGImageDestinationAddImage(destination, image, nil)
        CGImageDestinationAddAuxiliaryDataInfo(destination, auxType as CFString, aux as CFDictionary)
        guard CGImageDestinationFinalize(destination) else { return }
        let file = out as Data
        guard let source = CGImageSourceCreateWithData(file as CFData, nil),
              CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, auxType as CFString) != nil else { return }

        let map = try #require(DepthReader.read(from: file))
        #expect(map.width == w && map.height == h)
        #expect(abs(map.disparity[0] - 1 / 0.35) < 0.05)                 // disparity = 1 / metres
        #expect(abs(map.disparity[24 * w + 32] - 1 / 0.30) < 0.05)
    }
}

struct DepthCutoutTests {
    /// A 3 cm box in the middle (as white as the table) and a small one in the top-right corner.
    private var boxes: DepthMap {
        SyntheticDepth.map(height: { x, y in
            if (0.35...0.65).contains(x) && (0.35...0.65).contains(y) { return 0.03 }
            if (0.86...0.96).contains(x) && (0.08...0.2).contains(y) { return 0.03 }
            return 0
        })
    }

    private let W = 400, H = 300

    /// Vision found only the left half of the middle box.
    private func halfMask() -> (alpha: [UInt8], labels: [UInt8]) {
        var alpha = [UInt8](repeating: 0, count: W * H)
        for y in Int(0.35 * Double(H))..<Int(0.65 * Double(H)) {
            for x in Int(0.35 * Double(W))..<Int(0.5 * Double(W)) { alpha[y * W + x] = 255 }
        }
        var labels = [UInt8](repeating: 0, count: 40 * 30)
        for y in 0..<30 {
            for x in 0..<40 {
                let fx = (Double(x) + 0.5) / 40, fy = (Double(y) + 0.5) / 30
                if (0.35...0.5).contains(fx) && (0.35...0.65).contains(fy) { labels[y * 40 + x] = 1 }
            }
        }
        return (alpha, labels)
    }

    private func value(_ a: [UInt8], _ fx: Double, _ fy: Double) -> UInt8 { a[Int(fy * Double(H)) * W + Int(fx * Double(W))] }

    @Test func flatTableHasNoRaisedRegion() {
        #expect(DepthCutout.raisedRegion(SyntheticDepth.map()) == nil)
    }

    @Test func unionCompletesTheObjectAndKeepsItOnePart() throws {
        let region = try #require(DepthCutout.raisedRegion(boxes))
        let mask = halfMask()
        let u = try #require(DepthCutout.union(alpha: mask.alpha, width: W, height: H, labels: mask.labels,
                                               labelWidth: 40, labelHeight: 30, region: region))
        #expect(value(u.alpha, 0.6, 0.5) == 255)     // the missing half is back
        #expect(value(u.alpha, 0.63, 0.62) == 255)
        #expect(value(u.alpha, 0.8, 0.5) == 0)       // the table stays out
        #expect(value(u.alpha, 0.91, 0.14) == 0)     // the far box doesn't touch the mask: not added
        #expect(value(u.alpha, 0.4, 0.5) == 255)     // nothing the mask had is removed
        #expect(u.labels[15 * 40 + 24] == 1)         // the added half joined the same part
        #expect(u.labels[4 * 40 + 36] == 0)
        // deterministic: re-rendering the same original gives the same mask
        let again = try #require(DepthCutout.union(alpha: mask.alpha, width: W, height: H, labels: mask.labels,
                                                   labelWidth: 40, labelHeight: 30, region: region))
        #expect(again.alpha == u.alpha && again.labels == u.labels)
    }

    @Test func unionRefusesImplausibleGrowth() throws {
        let region = try #require(DepthCutout.raisedRegion(boxes))
        // Vision kept only a speck of the box: adding the whole box would be more than 3× the mask.
        var speck = [UInt8](repeating: 0, count: W * H)
        for y in 135..<150 { for x in 180..<200 { speck[y * W + x] = 255 } }
        #expect(DepthCutout.union(alpha: speck, width: W, height: H, labels: [], labelWidth: 0, labelHeight: 0,
                                  region: region) == nil)
    }

    /// 12/9 third round: something standing further back on the table and touching the craft in the photo is not pasted
    /// into its cut-out. A 6 cm box in front, a 2 cm pouch behind it (the table recedes toward the top): one piece of the
    /// plain raised region, two once split at the depth step. Vision's mask on the box's left half: the right half is
    /// added, the pouch is not; the whole box in the mask adds nothing; the relief-only cut-out keeps the box alone.
    @Test func objectStandingBehindIsNotPasted() throws {
        let scene = SyntheticDepth.map(table: { _, y in 1 / 0.35 + 1.5 * (y - 0.5) }, height: { x, y in
            if (0.35...0.65).contains(x) && (0.45...0.8).contains(y) { return 0.06 }
            if (0.38...0.62).contains(x) && (0.25...0.45).contains(y) { return 0.02 }
            return 0
        })
        let region = try #require(DepthCutout.raisedRegion(scene))
        let w = region.width, h = region.height
        func label(_ c: Components, _ fx: Double, _ fy: Double) -> Int32 { c.labels[Int(fy * Double(h)) * w + Int(fx * Double(w))] }
        let plain = ImageOps.components(region.mask, w, h)
        #expect(label(plain, 0.5, 0.6) != 0 && label(plain, 0.5, 0.6) == label(plain, 0.5, 0.3))
        let split = DepthCutout.pieces(region, far: 0)
        #expect(split.count == 2 && label(split, 0.5, 0.6) != label(split, 0.5, 0.3))
        func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> [UInt8] {
            var a = [UInt8](repeating: 0, count: W * H)
            for y in Int(y0 * Double(H))..<Int(y1 * Double(H)) {
                for x in Int(x0 * Double(W))..<Int(x1 * Double(W)) { a[y * W + x] = 255 }
            }
            return a
        }
        let u = try #require(DepthCutout.union(alpha: rect(0.35, 0.45, 0.5, 0.8), width: W, height: H, labels: [],
                                               labelWidth: 0, labelHeight: 0, region: region))
        #expect(value(u.alpha, 0.56, 0.6) == 255 && value(u.alpha, 0.62, 0.76) == 255)   // the box's right half
        #expect(value(u.alpha, 0.5, 0.3) == 0 && value(u.alpha, 0.42, 0.28) == 0)        // the pouch behind
        #expect(value(u.alpha, 0.58, 0.42) == 0 && value(u.alpha, 0.8, 0.6) == 0)
        #expect(DepthCutout.union(alpha: rect(0.35, 0.45, 0.65, 0.8), width: W, height: H, labels: [], labelWidth: 0,
                                  labelHeight: 0, region: region) == nil)
        let r = try #require(DepthCutout.reliefAlpha(region: region, width: W, height: H))
        #expect(value(r.alpha, 0.5, 0.6) == 255 && value(r.alpha, 0.5, 0.3) == 0)
    }

    @Test func reliefAloneMakesACutout() throws {
        let region = try #require(DepthCutout.raisedRegion(boxes))
        let r = try #require(DepthCutout.reliefAlpha(region: region, width: W, height: H))
        #expect(value(r.alpha, 0.5, 0.5) == 255)
        #expect(value(r.alpha, 0.8, 0.5) == 0)
        #expect(value(r.alpha, 0.91, 0.14) == 0)     // much smaller than the main block: left out
        #expect(!r.touchesEdge)
    }
}

struct DepthCapturePolicyTests {
    @Test func depthOnlyWhereNothingElseChanges() {
        let triple = [2.0...2.0]
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: triple, zoom: 1) == .zoomOutsideDepthRange)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: triple, zoom: 2) == .enabled)
        #expect(DepthCapturePolicy.decide(outputSupported: false, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: triple, zoom: 2) == .outputUnsupported)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: false, isVirtual: false,
                                          zoomRanges: [], zoom: 1) == .noDepthFormats)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: false,
                                          zoomRanges: [], zoom: 1) == .enabled)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: [], zoom: 1) == .zoomOutsideDepthRange)
        #expect(DepthCapturePolicy.zoomAllowsDepth(3, ranges: [2.0...5.0], isVirtual: true))
    }

    /// 1.5: phones with a dual-wide / triple camera open on the 1× main lens (the first switch-over zoom), where depth
    /// comes; 0.5× is zoom 1.0. Nothing else gets a choice.
    @Test func lensZoomsOnlyOnUltraWideBasedCameras() {
        let triple = DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [2, 6], minZoom: 1, maxZoom: 15)
        #expect(triple == LensZooms(ultraWide: 1, main: 2))
        #expect(triple?.zoom(for: .main) == 2 && triple?.zoom(for: .ultraWide) == 1)
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [2], minZoom: 1, maxZoom: 10)?.main == 2)
        // wide + telephoto (its 1.0 is already the main lens), a single lens, odd factors, a restricted range
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: false, switchOver: [2], minZoom: 1, maxZoom: 10) == nil)
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [], minZoom: 1, maxZoom: 10) == nil)
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [1], minZoom: 1, maxZoom: 10) == nil)
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [2, 6], minZoom: 2, maxZoom: 2) == nil)
        #expect(DepthCapturePolicy.lensZooms(ultraWideBase: true, switchOver: [3], minZoom: 1, maxZoom: 2) == nil)
    }

    @Test func lensChoiceOnlyForPhonesWithDepthAtOneX() {
        let zooms = LensZooms(ultraWide: 1, main: 2)
        let phone = DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                                  zoomRanges: [2.0...2.0])
        #expect(phone == zooms)
        // iPads keep their view (no choice, as in 1.4)
        #expect(DepthCapturePolicy.lensChoice(isPhone: false, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                              zoomRanges: [2.0...2.0]) == nil)
        // no depth at 1× (another range, no depth at all, no depth formats): the old 0.5× view, no choice
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                              zoomRanges: [4.0...4.0]) == nil)
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: false, hasDepthFormats: true,
                                              zoomRanges: [2.0...2.0]) == nil)
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: true, hasDepthFormats: false,
                                              zoomRanges: [2.0...2.0]) == nil)
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: nil, outputSupported: true, hasDepthFormats: true,
                                              zoomRanges: [2.0...2.0]) == nil)
        // a continuous range that includes 1× counts too
        #expect(DepthCapturePolicy.lensChoice(isPhone: true, zooms: zooms, outputSupported: true, hasDepthFormats: true,
                                              zoomRanges: [2.0...5.0]) == zooms)
    }

    /// fix/v16-camera: the camera opens at 1× again (depth; too close moves it to 0.5× by itself); the TestFlight 0.5×
    /// test opens it at 0.5×, as 1.5.0 did.
    @Test func startLensAndDepthPerFraming() {
        #expect(DepthCapturePolicy.startLens(testsUltraWide: false) == .main)
        #expect(DepthCapturePolicy.startLens(testsUltraWide: true) == .ultraWide)
        let zooms = LensZooms(ultraWide: 1, main: 2)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: [2.0...2.0], zoom: zooms.zoom(for: .main)) == .enabled)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: [2.0...2.0], zoom: zooms.zoom(for: .ultraWide)) == .zoomOutsideDepthRange)
    }

    /// Without a choice (iPad, single lens) a zoom an earlier session left on the shared device goes back to 1.0.
    @Test func zoomGoesBackWithoutAChoice() {
        #expect(DepthCapturePolicy.zoomToRestore(current: 2) == DepthCapturePolicy.defaultZoom)
        #expect(DepthCapturePolicy.zoomToRestore(current: 1) == nil)
        #expect(DepthCapturePolicy.zoomToRestore(current: 1.0004) == nil)
        // back at the default, depth is decided as in 1.4 (a dual-wide iPad Pro's depth range is at 2×)
        #expect(DepthCapturePolicy.decide(outputSupported: true, hasDepthFormats: true, isVirtual: true,
                                          zoomRanges: [2.0...2.0], zoom: DepthCapturePolicy.defaultZoom)
                == .zoomOutsideDepthRange)
    }

    @Test func statusLine() {
        var s = CameraDepthStatus()
        s.device = "AVCaptureDeviceTypeBuiltInTripleCamera"
        s.zoomRanges = [2.0...2.0]
        s.reason = .zoomOutsideDepthRange
        s.lens = .ultraWide
        #expect(s.summary().contains("TripleCamera") && s.summary().contains("zoomOutsideDepthRange"))
        #expect(s.summary().contains("= 0.5×") && !s.summary().contains("last photo") && !s.summary().contains("test"))
        #expect(!s.summary().contains("(auto)") && !s.summary().contains("lens change"))
        s.ultraWideTest = true
        #expect(s.summary().contains("= 0.5× (0.5× test)"))
        // fix/v16-camera: the automatic move to 0.5× and how long a switch took
        s.ultraWideTest = false
        s.autoUltraWide = true
        s.lastSwitchMS = 180
        #expect(s.summary().contains("= 0.5× (auto)") && s.summary().contains("lens change 180ms"))
        // fix/v16-camera review: where 0.5× doesn't focus closer the line says the automatic switch is off
        #expect(s.summary().contains("auto .5 off") && !s.summary().contains("minFocus"))
        s.ultraWideMinFocusMM = 20
        s.mainMinFocusMM = 200
        s.autoSwitchHelps = true
        #expect(s.summary().contains("minFocus .5 20mm / 1× 200mm") && !s.summary().contains("auto .5 off"))
        s.reason = .enabled
        s.enabled = true
        s.zoom = 2
        s.lens = .main
        s.switching = "auto"
        s.lastPhotoDepth = false
        s.lastPhotoLens = "AVCaptureDeviceTypeBuiltInUltraWideCamera"
        let line = s.summary(activeLens: "AVCaptureDeviceTypeBuiltInUltraWideCamera")
        #expect(line.contains("depth ON") && line.contains("= 1×") && line.contains("switch auto"))
        #expect(!line.contains("(auto)"))     // only said at 0.5×
        #expect(line.contains("now UltraWideCamera") && line.contains("last photo NO depth by UltraWideCamera"))
    }
}

struct DepthRecipeTests {
    @Test func depthAssistOnlyForRecipesMadeFromNowOn() throws {
        #expect(ProcessingRecipe(kind: .craft).usesDepthAssist)
        let old = try ProcessingRecipe.decode(Data(#"{"kind":"craft","version":1}"#.utf8))
        #expect(!old.usesDepthAssist)
        // an edit (or an older app re-saving it) keeps its generation
        #expect(try !ProcessingRecipe.decode(old.encoded()).usesDepthAssist)
        // no version key at all: a 1.4 recipe
        #expect(try !ProcessingRecipe.decode(Data(#"{"kind":"craft"}"#.utf8)).usesDepthAssist)
        // 1.5 writes its generation explicitly
        let fresh = String(decoding: try ProcessingRecipe(kind: .craft).encoded(), as: UTF8.self)
        #expect(fresh.contains(#""version":2"#))
    }

    /// An artwork whose stored recipe is missing or unreadable falls back to the 1.4 defaults (no depth); an artwork
    /// made now stores a version 2 recipe from the start.
    @MainActor @Test func artworkRecipeFallbackIsLegacy() throws {
        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = ModelContext(container)
        let a = Artwork(kind: .craft, child: nil, capturedAt: day(2026, 3, 10), originalImageData: Data([0, 1, 2]))
        context.insert(a)
        try context.save()
        #expect(a.recipe.usesDepthAssist && a.recipe.version == ProcessingRecipe.currentVersion)
        a.recipeData = nil
        #expect(!a.recipe.usesDepthAssist && a.recipe.kind == .craft)
        a.recipeData = Data([1, 2, 3])
        #expect(!a.recipe.usesDepthAssist && a.recipe.kind == .craft)
    }
}

/// Through ImageProcessor with an ordinary photo (no depth inside): the check never switches by itself, and the craft
/// cut-out of a 1.5 recipe renders like before (no depth, no change).
struct DepthProcessorTests {
    private func photo() throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: 1200, height: 900, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.55, green: 0.38, blue: 0.22, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 1200, height: 900))
        ctx.setFillColor(CGColor(srgbRed: 0.95, green: 0.94, blue: 0.91, alpha: 1))
        ctx.fill(CGRect(x: 300, y: 238, width: 600, height: 424))
        let image = try #require(ctx.makeImage())
        return try #require(ImageEncoding.jpegData(image, quality: 0.9))
    }

    @Test func photoWithoutDepthNeverSwitches() async throws {
        let p = ImageProcessor()
        let id = UUID(), data = try photo()
        let hasDepth = await p.hasDepth(id: id, originalData: data)
        #expect(!hasDepth)
        for kind in ArtworkKind.allCases {
            let s = await p.suggestKind(id: id, originalData: data, current: kind, imageCues: true)
            #expect(s.basis != .depth && !s.scores.hasDepth)
            if case .switchTo = s.action(current: kind) { Issue.record("no depth must never switch") }
        }
        // depth-assisted recipe, no depth: same render as an old recipe
        var fresh = ProcessingRecipe(kind: .craft)
        fresh.version = ProcessingRecipe.currentVersion
        var old = fresh
        old.version = 1
        let a = try await p.preview(id: id, originalData: data, recipe: fresh, includeBefore: false)
        let b = try await p.preview(id: id, originalData: data, recipe: old, includeBefore: false)
        #expect(a.output.width == b.output.width && a.output.height == b.output.height)
        #expect(a.notes == b.notes)
    }
}
