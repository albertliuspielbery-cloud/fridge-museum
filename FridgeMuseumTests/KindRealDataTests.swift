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

    /// An outline almost all on the wall: its ring can't give a table → the middle of the photo is judged instead. 12/10
    /// round 5 (a bowl in a restaurant, the outline on the room behind): when that analysis is clean — a sure table all
    /// around, nothing high at the photo's edge, a big object several cm tall — it may switch (here: table 100 %, cup
    /// ~17 cm); with a fold of a bed sheet running off the photo it only asks, as before.
    @Test func rejectedOutlineFallsBackToTheMiddle() {
        let s = KindClassifier.classify(depth: CupScene.map, paperQuad: S.quad(0.1, 0.02, 0.9, 0.32), outlineTrusted: false)
        #expect(s.kind == .craft && s.scores.region == "center" && s.reason == "tall")
        #expect(s.scores.fallback.hasPrefix("noPlane") && !s.scores.fallbackCapped)
        #expect(KindClassifier.isStrongMiddle(s) && (s.scores.peakHeight ?? 0) >= KindClassifier.strongHeight)
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(s.action(current: .craft) == .keep)
        #expect(s.scores.lines.contains("outline rejected (\(s.scores.fallback)) → middle of photo"))
        let folded = S.map(columns: 120, rows: 160, table: { x, y in CupScene.table(x, y) }, height: { x, y in
            max(CupScene.cup(0.36, 0.64, 0.22, 0.78, 0.28)(x, y), (0.84...0.88).contains(y) ? 0.02 : 0)
        })
        let weak = KindClassifier.classify(depth: folded, paperQuad: S.quad(0.1, 0.02, 0.9, 0.32), outlineTrusted: false)
        #expect(weak.kind == .craft && weak.scores.fallbackCapped && weak.scores.highAtEdge > 0.01)
        #expect(weak.confidence <= KindClassifier.uncertainCap && weak.action(current: .flat) == .suggest(.craft))
        #expect(weak.scores.lines.contains { $0.hasPrefix("outline rejected") && $0.hasSuffix(", ask only") })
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

    /// 12/9 round 2 (replaces "depth far from the focus distance only asks"): the maker note's 0x000C pair is no focus
    /// distance — cards A–C read 1.00–1.62 / 2.16–2.19 / 1.34–2.45 while depth measured 0.20–0.22 m — so it caps
    /// nothing any more (it held card A's craft at 0.70, never a switch). The card still prints it, raw.
    @Test func makerNoteFocusPairIsOnlyADiagnostic() {
        let bump = S.map(height: S.dome(0.5, 0.5, 0.15, 0.04))   // table at 0.35 m
        for (near, far) in [(1.5, 2.0), (0.3, 0.36)] {
            let s = KindClassifier.classify(depth: bump, paperQuad: nil, photo: PhotoInfo(focusNear: near, focusFar: far))
            #expect(s.action(current: .flat) == .switchTo(.craft))
            #expect(s.scores.lines.contains(String(format: "makernote 0x0C %.2f–%.2f (raw, unused)", near, far)))
            #expect(!s.scores.lines.contains { $0.contains("mismatch") })
        }
        // also without depth (the processor copies it onto every card); the lens line no longer says "focus"
        var noDepth = KindScores()
        noDepth.focusNear = 1.34
        noDepth.focusFar = 2.45
        #expect(noDepth.lines.contains("makernote 0x0C 1.34–2.45 (raw, unused)"))
        let photo = PhotoInfo(focal35mm: 24, focusNear: 1.0, focusFar: 1.62)
        #expect(!photo.lensSummary.contains("focus"))
    }
}

/// 12/9 second round: the owner's diagnostics cards from this branch's build (iPhone, triple camera), rebuilt as
/// synthetic scenes with the cards' geometry — the raw photos are the family's and stay off this public repo. Each
/// scene was run through tools/kind_port with the old and the new rules first (check.py prints both).
enum CardScene {
    /// A: a box-like leather pouch (4.2 cm ≈ 20 % of the distance) standing on a desk at 0.21 m, no paper found.
    static func aTable(_ x: Double, _ y: Double) -> Double { 1 / 0.21 + 3.0 * (y - 0.5) }
    static var a: DepthMap {
        SyntheticDepth.map(columns: 120, rows: 160, table: aTable,
                           height: { x, y in (0.38...0.62).contains(x) && (0.4...0.66).contains(y) ? 0.042 : 0 })
    }

    /// B: a tumbler on a desk at 0.28 m (its top 5 cm nearer than its base), sticking into a detector "sheet" on the
    /// desk; a laptop screen stands behind it and runs off the top of the photo. In the photo the two touch — the most
    /// likely reading of the card (all its height "edgeObj", yet Vision's foreground of the tumbler touched no side).
    static func bTable(_ x: Double, _ y: Double) -> Double { 1 / 0.28 + 3.0 * (y - 0.5) }
    static func bHeight(_ x: Double, _ y: Double) -> Double {
        var z = 1 / bTable(x, y)
        if y < 0.25 && x > 0.25 { z = 1 / bTable(x, 0.25) }
        if (0.35...0.65).contains(x) && (0.2...0.7).contains(y) {
            let u = (x - 0.5) / 0.15
            z = min(z, 1 / bTable(x, 0.7) - (0.7 - y) / 0.5 * 0.05 + 0.02 * u * u)
        }
        return 1 / bTable(x, y) - z
    }
    static var b: DepthMap { SyntheticDepth.map(columns: 120, rows: 160, table: bTable, height: bHeight) }
    /// The card's 28.4 % detector outline.
    static let bSheet = SyntheticDepth.quad(0.1, 0.35, 0.81, 0.75)

    /// C: closer (0.25 m), a desk fan behind on the left (its grill a jumble of depths) and a laptop on the right; the
    /// tumbler stands in front of the laptop; the detector's "sheet" lies on the fan. The table is the lower part only.
    static func cTable(_ x: Double, _ y: Double) -> Double { 1 / 0.25 + 4.0 * (y - 0.5) }
    static func cHeight(_ x: Double, _ y: Double) -> Double {
        var z = 1 / cTable(x, y)
        if x < 0.6 && y < 0.68 {
            var r = DeterministicRandom(seed: UInt64(0xFA9 + Int(x * 30) * 64 + Int(y * 40)))
            z = min(z, 1 / cTable(x, 0.68) * (1 + 0.3 * (r.nextUnit() - 0.5)))
        } else if x >= 0.6 && y < 0.6 {
            z = min(z, 1 / cTable(x, 0.6))
        }
        if (0.6...0.86).contains(x) && (0.35...0.8).contains(y) {
            let u = (x - 0.73) / 0.13
            z = min(z, 1 / cTable(x, 0.8) - (0.8 - y) / 0.45 * 0.05 + 0.02 * u * u)
        }
        return 1 / cTable(x, y) - z
    }
    static var c: DepthMap { SyntheticDepth.map(columns: 120, rows: 160, table: cTable, height: cHeight) }
    /// The card's 22.4 % detector outline.
    static let cSheet = SyntheticDepth.quad(0.03, 0.04, 0.43, 0.6)

    /// A bottle whose top is cut off by the top of the photo, standing on a desk at 0.3 m.
    static func tTable(_ x: Double, _ y: Double) -> Double { 1 / 0.3 + 2.0 * (y - 0.5) }
    static func bottle(_ x: Double, _ y: Double) -> Double {
        guard (0.4...0.6).contains(x), y <= 0.7 else { return 0 }
        return 1 / tTable(x, y) - (1 / tTable(x, 0.7) - 0.2 * (0.7 - y) / 0.7)
    }
}

struct KindCardTests {
    typealias S = SyntheticDepth

    /// A: "craft 0.70 (tall)", held there only by the maker-note gate ("depth mismatch"), so it could never switch.
    @Test func cardAPouchSwitches() {
        var map = CardScene.a
        map.focalOverLongSide = 0.735                      // the card's "fov ×1.06" against a 24 mm photo
        let photo = PhotoInfo(pixelWidth: 4032, pixelHeight: 3024, focal35mm: 24, focusNear: 1.0, focusFar: 1.62)
        let s = KindClassifier.classify(depth: map, paperQuad: nil, photo: photo)
        #expect(s.kind == .craft && s.reason == "tall" && s.basis == .depth)
        #expect(s.confidence >= KindSuggestion.switchConfidence)
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(s.scores.fovRatio.map { abs($0 - 1.06) < 0.01 } == true)
        #expect(s.scores.highAtEdge == 0 && s.scores.largestHigh > 0.05 && !s.scores.largestSplit)
        #expect(s.scores.lines.contains("makernote 0x0C 1.00–1.62 (raw, unused)"))
    }

    /// B: the tumbler and the laptop screen touch in the photo, so plain 4-connected objects made them one thing that
    /// runs off the edge — all the height counted as "edgeObj", depth had no opinion (card: edgeObj 28.6 %, obj 0.0 %;
    /// the old rules say so on this scene too). Split at the depth edge (0.2 m against 0.3 m), the tumbler is its own
    /// object: a confident craft. The photo cues of the card still ask, but depth's switch is kept.
    @Test func cardBTumblerIntoADetectorSheetSwitches() {
        let s = KindClassifier.classify(depth: CardScene.b, paperQuad: CardScene.bSheet, outlineTrusted: false)
        #expect(s.kind == .craft && s.reason == "tall" && s.basis == .depth && s.scores.region == "quad")
        #expect(s.confidence >= KindSuggestion.switchConfidence)
        #expect(s.scores.largestHigh >= 0.1 && s.scores.largestSplit && s.scores.highAtEdge < 0.01)
        #expect(s.scores.p98 > 0.2)
        #expect(s.scores.lines.contains { $0.contains("split") })
        var paper = PaperDetection(quad: CardScene.bSheet, isGuess: false, method: .detector)
        paper.detectorScore = 0.80
        #expect(abs(paper.quad.area - 0.284) < 1e-9)
        let fg = ForegroundCues(area: 0.156, fill: 0.78, touchedSides: 0, instances: 1, iouWithQuad: 0.23,
                                centralShare: 0.29)
        let cues = KindClassifier.imageCues(current: .flat, paper: paper, foreground: fg, scores: s.scores)
        #expect(cues.reason == "objectAcrossOutline")
        #expect(KindClassifier.combine(depth: s, cues: cues).action(current: .flat) == .switchTo(.craft))
    }

    /// C: the outline's ring is no table (card: noPlane, 17 %) → the middle of the photo, whose margin is table only
    /// 43 % of the way (card: 42.9 %, "rejected" under 45 %); the photo cues didn't fire either (IoU 0.03 < 0.05,
    /// outline only 1.5× the object) → "unsure 0.00 (noCue)", not even asked. Now the table comes from the margin's
    /// lower half: measured, craft, a question (never a switch from that plane). The card's cues alone ask too.
    @Test func cardCTumblerBeforeAFanAndALaptopAsks() {
        let s = KindClassifier.classify(depth: CardScene.c, paperQuad: CardScene.cSheet, outlineTrusted: false)
        #expect(s.scores.region == "center")
        #expect(s.scores.fallback.hasPrefix("noPlane") || s.scores.fallback.hasPrefix("noisy"))
        #expect(s.scores.planeSource == "lower" && s.scores.weakPlane && s.scores.planeAccepted && s.scores.measured)
        #expect(s.scores.planeInliers >= KindClassifier.weakPlaneInliers)
        #expect(s.scores.planeInliers < KindClassifier.minPlaneInliers)
        #expect(s.scores.distance.map { abs($0 - 0.25) < 0.01 } == true)
        #expect((s.scores.planeOnSubject ?? 0) >= KindClassifier.weakPlaneOnSubject)
        #expect(s.kind == .craft && s.reason == "tall" && s.confidence <= KindClassifier.uncertainCap)
        #expect(s.action(current: .flat) == .suggest(.craft))
        #expect(s.action(current: .craft) == .keep)
        #expect(s.scores.lines.contains { $0.contains("plane lower") && $0.contains("(weak)") })

        let paper = PaperDetection(quad: CardScene.cSheet, isGuess: false, method: .detector)
        #expect(abs(paper.quad.area - 0.224) < 1e-9)
        let fg = ForegroundCues(area: 0.146, fill: 0.78, touchedSides: 0, instances: 1, iouWithQuad: 0.03,
                                centralShare: 0.01)
        let o = fg.overlap(quadArea: paper.quad.area)
        #expect(o.map { abs($0.outside - 0.926) < 0.005 && abs($0.uncovered - 0.952) < 0.005 } == true)
        let cues = KindClassifier.imageCues(current: .flat, paper: paper, foreground: fg)
        #expect(cues.reason == "objectOnTable" && cues.action(current: .flat) == .suggest(.craft))
        #expect(KindClassifier.combine(depth: s, cues: cues).action(current: .flat) == .suggest(.craft))
        let noOpinion = KindSuggestion.unsure("noPlane", basis: .depth, scores: s.scores)
        #expect(KindClassifier.combine(depth: noOpinion, cues: cues).action(current: .flat) == .suggest(.craft))
    }

    /// D: the tumbler at 0.5× (no depth): asked, as before (objectOnTable, outline 3.8× the object). E: an envelope at
    /// 0.5×, Vision found the paper (13.2 %): nothing asked — not even with a foreground that asks on a detector outline.
    @Test func cardsDAndEWithoutDepth() {
        var d = PaperDetection(quad: S.quad(0.3, 0.4, 0.8, 0.77), isGuess: false, method: .detector)
        d.detectorScore = 0.72
        #expect(abs(d.quad.area - 0.185) < 1e-9)
        let tumbler = ForegroundCues(area: 0.049, fill: 0.79, touchedSides: 0, instances: 1, iouWithQuad: 0.19,
                                     centralShare: 0.57)
        let sD = KindClassifier.imageCues(current: .flat, paper: d, foreground: tumbler)
        #expect(sD.reason == "objectOnTable" && sD.action(current: .flat) == .suggest(.craft))

        var e = PaperDetection(quad: S.quad(0.3, 0.3, 0.6, 0.74), isGuess: false, method: .vision)
        e.detectorScore = 0.96
        #expect(abs(e.quad.area - 0.132) < 1e-9)
        let beside = ForegroundCues(area: 0.146, fill: 0.78, touchedSides: 0, instances: 1, iouWithQuad: 0.03,
                                    centralShare: 0.01)
        let sheet = ForegroundCues(area: 0.12, fill: 0.9, touchedSides: 0, instances: 1, iouWithQuad: 0.9,
                                   centralShare: 0.6)
        for f in [nil, beside, sheet] as [ForegroundCues?] {
            let sE = KindClassifier.imageCues(current: .flat, paper: e, foreground: f)
            #expect(sE.kind == nil && sE.action(current: .flat) == .keep)
        }
    }

    /// The widened objectOnTable (an object beside the outline) leaves drawings alone: the sticker-book cover (Vision
    /// or detector, 15–20 %, the foreground covering the sheet), a whole sheet (IoU 0.9), a tilted sheet (IoU
    /// 0.65–0.85), an arm coming in from a side, an object in pieces, a photo where Vision saw a document.
    @Test func objectBesideTheOutlineLeavesDrawingsAlone() {
        let cover = ForegroundCues(area: 0.35, fill: 0.7, touchedSides: 0, instances: 1, iouWithQuad: 0.5,
                                   centralShare: 0.45)
        for method in [PaperDetection.Method.vision, .detector] {
            for q in [S.quad(0.3, 0.3, 0.7, 0.675), S.quad(0.3, 0.3, 0.75, 0.75)] {     // 15 %, 20 %
                let p = PaperDetection(quad: q, isGuess: false, method: method)
                #expect(KindClassifier.imageCues(current: .flat, paper: p, foreground: cover).kind == nil)
            }
        }
        let sheet = PaperDetection(quad: S.quad(0.2, 0.2, 0.8, 0.7), isGuess: false, method: .detector)   // 30 %
        let whole = ForegroundCues(area: 0.29, fill: 0.93, touchedSides: 0, instances: 1, iouWithQuad: 0.9,
                                   centralShare: 0.56)
        #expect(KindClassifier.imageCues(current: .flat, paper: sheet, foreground: whole).kind == nil)
        for iou in [0.65, 0.7, 0.75, 0.8, 0.85] {
            for fill in [0.5, 0.6, 0.75] {
                let tilted = ForegroundCues(area: 0.28, fill: fill, touchedSides: 0, instances: 1, iouWithQuad: iou,
                                            centralShare: 0.6)
                #expect(KindClassifier.imageCues(current: .flat, paper: sheet, foreground: tilted).kind == nil)
            }
        }
        // C's numbers, but an arm from a side / two instances / a Vision document somewhere in the photo: no question
        let cPaper = PaperDetection(quad: CardScene.cSheet, isGuess: false, method: .detector)
        let c = ForegroundCues(area: 0.146, fill: 0.78, touchedSides: 0, instances: 1, iouWithQuad: 0.03,
                               centralShare: 0.01)
        #expect(KindClassifier.looksLikeObjectOnTable(paper: cPaper, foreground: c))
        var arm = c
        arm.touchedSides = 1
        var pieces = c
        pieces.instances = 2
        for f in [arm, pieces] {
            #expect(!KindClassifier.looksLikeObjectOnTable(paper: cPaper, foreground: f))
            #expect(KindClassifier.imageCues(current: .flat, paper: cPaper, foreground: f).kind == nil)
        }
        var withDocument = cPaper
        withDocument.document = S.quad(0.5, 0.6, 0.8, 0.9)
        #expect(!KindClassifier.looksLikeObjectOnTable(paper: withDocument, foreground: c))
    }

    /// A tall thing running into a detector outline from the photo's edge (a bottle cut off by the top of the photo,
    /// 43 % of the distance high inside the outline): asks. Into a Vision outline (a sheet): no opinion, as before. A
    /// hand (5 cm) into a detector outline: no opinion either.
    @Test func tallThingFromTheEdgeIntoADetectorOutlineAsks() {
        let map = S.map(columns: 120, rows: 160, table: CardScene.tTable, height: CardScene.bottle)
        let outline = S.quad(0.2, 0.4, 0.8, 0.9)
        let detector = KindClassifier.classify(depth: map, paperQuad: outline, outlineTrusted: false)
        #expect(detector.kind == .craft && detector.reason == "tallAtEdge")
        #expect(detector.confidence < KindSuggestion.switchConfidence)
        #expect(detector.action(current: .flat) == .suggest(.craft))
        #expect(detector.scores.edgePeak >= KindClassifier.edgeTallPeak)
        #expect(detector.scores.highAtEdge >= KindClassifier.edgeTallShare)
        let vision = KindClassifier.classify(depth: map, paperQuad: outline, outlineTrusted: true)
        #expect(vision.kind == nil && vision.reason == "edgeObject")
        let hand = S.map(height: { x, y in x < 0.25 && y > 0.4 && y < 0.6 ? 0.05 : 0 })
        let handOnDetector = KindClassifier.classify(depth: hand, paperQuad: S.sheet, outlineTrusted: false)
        #expect(handOnDetector.reason == "edgeObject" && handOnDetector.action(current: .flat) == .keep)
    }

    /// Objects are split where the depth jumps, not along a smooth surface; with no limit the split is the plain one.
    @Test func objectsSplitAtADepthEdge() {
        let w = 10, h = 4
        let on = [UInt8](repeating: 1, count: w * h)
        var step = [Float](repeating: 0, count: w * h)
        var ramp = step
        for y in 0..<h {
            for x in 0..<w {
                step[y * w + x] = x < 5 ? 5 : 3.3                 // 0.2 m in front of 0.3 m
                ramp[y * w + x] = 5 - 0.1 * Float(x)              // 2 % per pixel: one surface
            }
        }
        let split = KindClassifier.linkedComponents(on, disparity: step, w, h, jump: KindClassifier.linkJump)
        #expect(split.count == 2 && split.x1[1] == 4 && split.x0[2] == 5)
        let smooth = KindClassifier.linkedComponents(on, disparity: ramp, w, h, jump: KindClassifier.linkJump)
        #expect(smooth.count == 1)
        let plain = ImageOps.components(on, w, h)
        let unlimited = KindClassifier.linkedComponents(on, disparity: step, w, h, jump: .infinity)
        #expect(plain.count == 1 && unlimited.count == 1 && unlimited.labels == plain.labels)
    }
}

/// 12/9 third round: the owner's cards from ce2ee55 ("makernote … (raw, unused)"). The crafts switched by themselves, as
/// they should; flat things on a sheet Vision found were asked "craft"; the depth cut-out pasted in things standing further
/// back on the table. Synthetic scenes with the cards' numbers (the photos are the family's and stay off this repo);
/// tools/kind_port/check.py runs the same scenes with the rules before and after.
enum Round3Scene {
    typealias S = SyntheticDepth

    /// A sheet Vision found (`q`) on a table at `dist` (tilted), lifted `h0` metres, rising `a × r²` from (`cx`, `cy`) of
    /// the sheet and `c × t²` past u + v = `s0` (a curled corner), plus flat layers (centre, half sizes, thickness): a
    /// booklet in a clear sleeve, a layered paper collage — and `extra` on the sheet (something standing on it, in photo
    /// coordinates). Portrait like the camera's maps.
    static func sheet(_ q: Quad, dist: Double, noise: Double, h0: Double, a: Double, cx: Double, cy: Double, c: Double,
                      s0: Double, layers: [(u: Double, v: Double, hw: Double, hh: Double, t: Double)],
                      extra: @escaping (Double, Double) -> Double = { _, _ in 0 }) -> DepthMap {
        let x0 = q.topLeft.x, y0 = q.topLeft.y, x1 = q.bottomRight.x, y1 = q.bottomRight.y
        return S.map(columns: 120, rows: 160, noise: noise, table: { _, y in 1 / dist + 2.0 * (y - 0.5) }, height: { x, y in
            guard x >= x0, x <= x1, y >= y0, y <= y1 else { return 0 }
            let u = (x - x0) / (x1 - x0), v = (y - y0) / (y1 - y0)
            var z = h0 + a * ((u - cx) * (u - cx) + (v - cy) * (v - cy))
            let t = u + v - s0
            if t > 0 { z += c * t * t }
            for l in layers where abs(u - l.u) < l.hw && abs(v - l.v) < l.hh { z += l.t }
            return z + extra(x, y)
        })
    }

    /// A school contact book in a clear sleeve, Vision 29.1 %, 0.37 m, noise 0.6 %. Card: "craft 0.60 (someRelief)",
    /// relief p50 1.9 % p90 3.0 % p98 5.3 %, raised 22.8 %, high 3.0 %, obj 3.0 % peak 9.7 %, rim 79 %, sheet p98 1.6 %.
    static let contactBookSheet = S.quad(0.23, 0.27, 0.77, 0.81)
    static var contactBook: DepthMap { contactBookWith { _, _ in 0 } }
    static func contactBookWith(_ extra: @escaping (Double, Double) -> Double) -> DepthMap {
        sheet(contactBookSheet, dist: 0.37, noise: 0.006, h0: 0, a: 0.0248, cx: 0.38, cy: 0.44, c: 0.066, s0: 1.56,
              layers: [(0.78, 0.49, 0.20, 0.13, 0.0026), (0.77, 0.23, 0.10, 0.076, 0.0037), (1.0, 0.87, 0.095, 0.046, 0.0019)],
              extra: extra)
    }

    /// The child's layered paper collage, Vision 14.2 %, 0.35 m, noise 0.4 %. Card: "craft 0.60 (someRelief)", p50 1.8 %
    /// p90 3.3 % p98 5.0 %, raised 45.2 %, high 3.0 %, obj 3.0 % peak 7.0 %, rim 62.5 %, sheet p98 1.7 %.
    static let collageSheet = S.quad(0.31, 0.36, 0.69, 0.735)
    static var collage: DepthMap { collageWith { _, _ in 0 } }
    static func collageWith(_ extra: @escaping (Double, Double) -> Double) -> DepthMap {
        sheet(collageSheet, dist: 0.35, noise: 0.004, h0: 0.0033, a: 0.0161, cx: 0.36, cy: 0.56, c: 0.015, s0: 1.27,
              layers: [(0.74, 0.53, 0.11, 0.13, 0.006), (0.23, 0.35, 0.20, 0.062, 0.0014)], extra: extra)
    }

    /// 12/9 review: a 1 cm notebook (Vision 18 %) at 0.35 m — a sheet lifted all over — with something on it or not.
    static let notebookSheet = S.quad(0.3, 0.3, 0.7, 0.75)
    static func notebookWith(_ extra: @escaping (Double, Double) -> Double) -> DepthMap {
        sheet(notebookSheet, dist: 0.35, noise: 0.003, h0: 0.01, a: 0, cx: 0, cy: 0, c: 0, s0: 9, layers: [], extra: extra)
    }

    /// A collage (cut paper glued in layers, edges lifted) from an older build, Vision 19.4 %, 0.32 m, noise 0.5 %.
    /// Card: "craft 0.70 (tall)", p50 2.0 % p90 3.7 % p98 6.0 %, raised 49.2 %, high 4.6 %, obj 4.6 % peak 9.0 %, rim
    /// 58.5 %, sheet p98 2.5 % raised 3.0 %.
    static let earlierCollageSheet = S.quad(0.28, 0.33, 0.72, 0.77)
    static var earlierCollage: DepthMap {
        sheet(earlierCollageSheet, dist: 0.32, noise: 0.005, h0: 0.0036, a: 0.0062, cx: 0.77, cy: 0.40, c: 0.037, s0: 1.24,
              layers: [(0.27, 0.59, 0.26, 0.17, 0.0016), (0.17, 0.56, 0.02, 0.12, 0.002), (0.44, 0.27, 0.07, 0.02, 0.0018),
                       (0.30, 0.82, 0.16, 0.17, 0.0015)])
    }

    /// A transparent amber plastic cup at 0.22 m (1×, depth), a plant standing behind it and touching it in the photo, a
    /// wall above; the detector's outline covers 86.1 %. Card: "craft 0.92 (tall)", plane all 78.7 %, p98 43.6 %,
    /// high 20.3 %, edgeObj 6.8 %, obj 13.6 % split, peak 51.6 %.
    static func amberTable(_ x: Double, _ y: Double) -> Double { 1 / 0.22 + 3.0 * (y - 0.5) }
    static func amberHeight(_ x: Double, _ y: Double) -> Double {
        if y < 0.08 { return 1 / amberTable(x, y) - 1.0 }
        var z = 1 / amberTable(x, y)
        if x < 0.45 && y < 0.4 {
            var r = DeterministicRandom(seed: UInt64(0xA3B + Int(x * 30) * 64 + Int(y * 40)))
            z = min(z, 1 / amberTable(x, 0.4) * (1.15 + 0.2 * (r.nextUnit() - 0.5)) - (0.4 - y) * 0.5)
        }
        if (0.35...0.65).contains(x) && (0.3...0.75).contains(y) {
            let u = (x - 0.5) / 0.15
            z = min(z, 1 / amberTable(x, 0.75) - (0.75 - y) / 0.45 * 0.075 + 0.02 * u * u)
        }
        return 1 / amberTable(x, y) - z
    }
    static var amberCup: DepthMap { S.map(columns: 120, rows: 160, table: amberTable, height: amberHeight) }
    static let amberSheet = S.quad(0.02, 0.08, 0.98, 0.977)

    /// A white cup on light wood at 0.26 m, no outline. Card: "craft 0.92 (tall)", plane ring 96 %, p90 39.5 %, p98 50 %,
    /// high 21.6 %, obj 20.8 %, peak 53.9 %.
    static func whiteTable(_ x: Double, _ y: Double) -> Double { 1 / 0.26 + 2.5 * (y - 0.5) }
    static var whiteCup: DepthMap {
        S.map(columns: 120, rows: 160, table: whiteTable, height: { x, y in
            guard (0.36...0.64).contains(x), (0.3...0.72).contains(y) else { return 0 }
            let u = (x - 0.5) / 0.14
            let side = 1 / Round3Scene.whiteTable(x, 0.72) - (0.72 - y) / 0.42 * 0.11 + 0.02 * u * u
            return 1 / Round3Scene.whiteTable(x, y) - side
        })
    }

    /// An iPad standing in its case, leaning back, at 0.35 m; a pouch (left) and a wooden tray (right) stand behind it
    /// and touch it in the photo; a wall above. Detector outline 78.6 %. Card: "craft 0.92 (tall)", plane all 56 %,
    /// p98 44.9 %, high 29.4 %, obj 23.8 %, peak 49.5 %. Its cut-out pasted in the pouch and the tray.
    static func iPadTable(_ x: Double, _ y: Double) -> Double { 1 / 0.35 + 2.0 * (y - 0.5) }
    static func iPadHeight(_ x: Double, _ y: Double) -> Double {
        if y < 0.14 { return 1 / iPadTable(x, y) - 1.2 }
        var z = 1 / iPadTable(x, y)
        if x <= 0.35 && (0.14...0.42).contains(y) { z = min(z, 1 / iPadTable(x, 0.42) - 0.04) }
        if x >= 0.65 && (0.14...0.4).contains(y) { z = min(z, 1 / iPadTable(x, 0.4) - 0.025) }
        if (0.28...0.72).contains(x) && (0.25...0.7).contains(y) {
            z = min(z, 1 / iPadTable(x, 0.7) - (0.7 - y) / 0.45 * 0.11)
        }
        return 1 / iPadTable(x, y) - z
    }
    static var iPad: DepthMap { S.map(columns: 120, rows: 160, table: iPadTable, height: iPadHeight) }
    static let iPadSheet = S.quad(0.025, 0.14, 0.975, 0.967)

    /// The same amber cup on an older build's card: the detector's outline (15.2 %) landed on the plant behind the table.
    /// Card: "unsure (edgeObject)", plane ring 49.0 % ~0.25 m, p98 70.8 %, high 83.3 %, edgeObj 83.2 %, obj 0.1 %.
    static func plantTable(_ x: Double, _ y: Double) -> Double { 1 / 0.25 + 3.0 * (y - 0.5) }
    static var plantBehind: DepthMap {
        S.map(columns: 120, rows: 160, table: plantTable, height: { x, y in
            var z = 1 / Round3Scene.plantTable(x, y)
            if y < 0.12 { z = 1.0 }
            if x >= 0.5 && y < 0.5 { z = min(z, 1 / Round3Scene.plantTable(x, 0.5) * 1.3 - (0.5 - y) * 0.4) }
            if (0.15...0.42).contains(x) && (0.45...0.8).contains(y) {
                let u = (x - 0.285) / 0.135
                z = min(z, 1 / Round3Scene.plantTable(x, 0.8) - (0.8 - y) / 0.35 * 0.09 + 0.02 * u * u)
            }
            return 1 / Round3Scene.plantTable(x, y) - z
        })
    }
    static let plantSheet = S.quad(0.55, 0.04, 0.93, 0.44)

    /// The marker box on white marble (12/8, 1×, depth): 2 cm at 0.39 m in a corner of the detector's outline (half the
    /// table). Card: p98 5.1 %, high 4.0 %, obj 4.0 %, peak 6.1 %.
    static var markerBox: DepthMap {
        S.map(table: { _, y in 1 / 0.39 + 1.5 * (y - 0.79) }, height: { x, y in
            (0.53...0.70).contains(x) && (0.73...0.85).contains(y) ? 0.02 : 0
        })
    }
}

struct KindRound3Tests {
    typealias S = SyntheticDepth

    /// The contact book in its sleeve and the two collages: no question any more — on a sheet Vision found, low relief
    /// that the sheet's own smooth surface explains is paper (`liftedPaper`). The full check on a 畫作 capture keeps it.
    @Test func liftedPaperOnAVisionSheetIsNotAsked() {
        let cards: [(String, Quad, DepthMap)] = [
            ("contact book", Round3Scene.contactBookSheet, Round3Scene.contactBook),
            ("collage", Round3Scene.collageSheet, Round3Scene.collage),
            ("earlier collage", Round3Scene.earlierCollageSheet, Round3Scene.earlierCollage),
        ]
        for (name, sheet, map) in cards {
            let s = KindClassifier.classify(depth: map, paperQuad: sheet)
            #expect(s.kind == .flat && s.reason == "liftedPaper" && s.basis == .depth, "\(name)")
            #expect(s.action(current: .flat) == .keep, "\(name)")
            #expect(s.scores.peak < KindClassifier.paperPeak && s.scores.high <= KindClassifier.paperHigh, "\(name)")
            #expect(s.scores.raised >= KindClassifier.paperRaised, "\(name)")
            #expect((s.scores.sheetP98 ?? 1) < KindClassifier.paperResidual, "\(name)")
            var paper = PaperDetection(quad: sheet, isGuess: false, method: .vision)
            paper.detectorScore = 0.9
            let cues = KindClassifier.imageCues(current: .flat, paper: paper, foreground: nil, scores: s.scores)
            #expect(KindClassifier.combine(depth: s, cues: cues).action(current: .flat) == .keep, "\(name)")
            // only a sheet Vision found counts as paper that way; the brightness detector's outline does not
            let detector = KindClassifier.classify(depth: map, paperQuad: sheet, outlineTrusted: false)
            #expect(detector.kind == .craft && detector.reason != "liftedPaper", "\(name)")
        }
    }

    /// 12/9 review (NO-GO on 704b5db): the rule compared the LARGEST object's peak and the sheet's p98, so a small craft on
    /// a lifted sheet read as paper — a 3 cm clay figure on the contact book, the collage or a 1 cm notebook, a 2.5 cm box
    /// on the notebook (all switched with ce2ee55), a 10 cm thin post on the contact book (asked). Now the tallest object
    /// and the sheet's p99.5 count: they are back to their ce2ee55 verdicts. The notebook alone is paper (no question).
    @Test func smallCraftsOnALiftedSheetAreNotHidden() {
        let clay = S.dome(0.5, 0.55, 0.03, 0.03)
        let box: (Double, Double) -> Double = { x, y in abs(x - 0.5) < 0.03 && abs(y - 0.55) < 0.04 ? 0.025 : 0 }
        let post: (Double, Double) -> Double = { x, y in abs(x - 0.5) < 0.012 && abs(y - 0.55) < 0.012 ? 0.10 : 0 }
        let switched: [(String, Quad, DepthMap)] = [
            ("contact book + clay", Round3Scene.contactBookSheet, Round3Scene.contactBookWith(clay)),
            ("collage + clay", Round3Scene.collageSheet, Round3Scene.collageWith(clay)),
            ("notebook + clay", Round3Scene.notebookSheet, Round3Scene.notebookWith(clay)),
            ("notebook + box", Round3Scene.notebookSheet, Round3Scene.notebookWith(box)),
        ]
        for (name, sheet, map) in switched {
            let s = KindClassifier.classify(depth: map, paperQuad: sheet)
            #expect(s.kind == .craft && s.reason != "liftedPaper", "\(name)")
            #expect(s.action(current: .flat) == .switchTo(.craft), "\(name)")
            #expect((s.scores.sheetP995 ?? 0) >= 0.045, "\(name)")
        }
        let onBook = KindClassifier.classify(depth: Round3Scene.contactBookWith(post), paperQuad: Round3Scene.contactBookSheet)
        #expect(onBook.kind == .craft && onBook.reason != "liftedPaper")
        #expect(onBook.action(current: .flat) == .suggest(.craft))
        #expect(onBook.scores.tallest > onBook.scores.peak && onBook.scores.tallest >= KindClassifier.paperPeak)
        #expect(onBook.scores.lines.contains { $0.contains(" top ") })
        let notebook = KindClassifier.classify(depth: Round3Scene.notebookWith { _, _ in 0 }, paperQuad: Round3Scene.notebookSheet)
        #expect(notebook.kind == .flat && notebook.reason == "liftedPaper" && notebook.action(current: .flat) == .keep)
        // the three paper cards keep their p99.5 under the high line (4.0 / 3.0 / 2.2 % in the port; collage 1 is close)
        let cards: [(Quad, DepthMap)] = [(Round3Scene.contactBookSheet, Round3Scene.contactBook),
                                         (Round3Scene.collageSheet, Round3Scene.collage),
                                         (Round3Scene.earlierCollageSheet, Round3Scene.earlierCollage)]
        for (sheet, map) in cards {
            let s = KindClassifier.classify(depth: map, paperQuad: sheet)
            #expect(s.reason == "liftedPaper" && (s.scores.sheetP995 ?? 1) < 0.045)
            #expect(s.scores.lines.contains { $0.hasPrefix("sheet p98") && $0.contains("p99.5") })
        }
    }

    /// What still stands on a Vision sheet: clay (high well over 6 %) switches as before; a small clay ball on an
    /// otherwise flat sheet (≈ 2 % of it, little of the sheet lifted) is still asked, in the middle or at the border.
    @Test func objectsOnAVisionSheetAreStillCraft() {
        let blobs = [S.dome(0.4, 0.42, 0.08, 0.03), S.dome(0.6, 0.5, 0.08, 0.03), S.dome(0.48, 0.65, 0.08, 0.03)]
        let clay = KindClassifier.classify(depth: S.map(height: { x, y in blobs.map { $0(x, y) }.max() ?? 0 }), paperQuad: S.sheet)
        #expect(clay.kind == .craft && clay.scores.high > KindClassifier.paperHigh)
        #expect(clay.action(current: .flat) == .switchTo(.craft))
        for cx in [0.45, 0.25] {
            let ball = KindClassifier.classify(depth: S.map(height: S.dome(cx, 0.5, 0.06, 0.025)), paperQuad: S.sheet)
            #expect(ball.kind == .craft && ball.reason != "liftedPaper")
            #expect(ball.action(current: .flat) == .suggest(.craft))
        }
    }

    /// The crafts of the round switch by themselves (depth sure: craft 0.92): the transparent amber cup (the plant behind
    /// split off at the depth step), the white cup on wood, the iPad in its case.
    @Test func round3CraftsSwitch() {
        let amber = KindClassifier.classify(depth: Round3Scene.amberCup, paperQuad: Round3Scene.amberSheet, outlineTrusted: false)
        #expect(amber.kind == .craft && amber.reason == "tall" && amber.basis == .depth)
        #expect(amber.scores.planeSource == "all" && amber.scores.largestSplit && amber.scores.peak > 0.4)
        #expect(amber.action(current: .flat) == .switchTo(.craft))
        let white = KindClassifier.classify(depth: Round3Scene.whiteCup, paperQuad: nil)
        #expect(white.kind == .craft && white.reason == "tall" && white.action(current: .flat) == .switchTo(.craft))
        let iPad = KindClassifier.classify(depth: Round3Scene.iPad, paperQuad: Round3Scene.iPadSheet, outlineTrusted: false)
        #expect(iPad.kind == .craft && iPad.reason == "tall" && iPad.scores.planeSource == "all")
        #expect(iPad.action(current: .flat) == .switchTo(.craft))
    }

    /// The older amber-cup card (detector outline on the plant behind): with ce2ee55's rules depth asks (`tallAtEdge`), and
    /// the photo cues ask too (the cup lies wholly beside the outline: `objectOnTable`), also when depth has no opinion.
    @Test func earlierAmberCupCardAsks() {
        let s = KindClassifier.classify(depth: Round3Scene.plantBehind, paperQuad: Round3Scene.plantSheet, outlineTrusted: false)
        #expect(s.kind == .craft && s.reason == "tallAtEdge" && s.action(current: .flat) == .suggest(.craft))
        #expect(s.scores.highAtEdge > 0.7 && s.scores.largestHigh < 0.01)
        var paper = PaperDetection(quad: Round3Scene.plantSheet, isGuess: false, method: .detector)
        paper.detectorScore = 0.67
        #expect(abs(paper.quad.area - 0.152) < 1e-9)
        let fg = ForegroundCues(area: 0.112, fill: 0.78, touchedSides: 0, instances: 1, iouWithQuad: 0, centralShare: 0)
        #expect(fg.overlap(quadArea: paper.quad.area).map { $0.outside == 1 && $0.uncovered == 1 } == true)
        let cues = KindClassifier.imageCues(current: .flat, paper: paper, foreground: fg, scores: s.scores)
        #expect(cues.reason == "objectOnTable")
        #expect(KindClassifier.combine(depth: s, cues: cues).action(current: .flat) == .suggest(.craft))
        let edge = KindSuggestion.unsure("edgeObject", basis: .depth, scores: s.scores)
        #expect(KindClassifier.combine(depth: edge, cues: cues).action(current: .flat) == .suggest(.craft))
    }

    /// The marker box on white marble (no Vision paper: the detector took half the table) keeps its verdict — craft,
    /// switched or asked, never silenced by the lifted-paper rule.
    @Test func markerBoxIsStillCraft() {
        let s = KindClassifier.classify(depth: Round3Scene.markerBox, paperQuad: S.quad(0.05, 0.3, 0.75, 0.98),
                                        outlineTrusted: false)
        #expect(s.kind == .craft && s.action(current: .flat) != .keep)
        #expect(abs(s.scores.peak - 0.061) < 0.01 && s.scores.high < 0.05)
    }

    /// The iPad's cut-out pasted in the pouch and the tray standing behind it: the plain raised region was one piece with
    /// them. Split at the depth step and kept to the iPad's own depth, only the iPad is completed.
    @Test func iPadCutoutLeavesThePouchAndTrayBehind() throws {
        let region = try #require(DepthCutout.raisedRegion(Round3Scene.iPad))
        let w = region.width, h = region.height
        func label(_ c: Components, _ fx: Double, _ fy: Double) -> Int32 { c.labels[Int(fy * Double(h)) * w + Int(fx * Double(w))] }
        let plain = ImageOps.components(region.mask, w, h)
        #expect(label(plain, 0.5, 0.5) != 0)
        #expect(label(plain, 0.15, 0.3) == label(plain, 0.5, 0.5) && label(plain, 0.85, 0.3) == label(plain, 0.5, 0.5))
        let W = 300, H = 400
        func rect(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> [UInt8] {
            var a = [UInt8](repeating: 0, count: W * H)
            for y in Int(y0 * Double(H))..<Int(y1 * Double(H)) {
                for x in Int(x0 * Double(W))..<Int(x1 * Double(W)) { a[y * W + x] = 255 }
            }
            return a
        }
        func value(_ a: [UInt8], _ fx: Double, _ fy: Double) -> UInt8 { a[Int(fy * Double(H)) * W + Int(fx * Double(W))] }
        for mask in [rect(0.3, 0.27, 0.7, 0.68), rect(0.28, 0.25, 0.5, 0.7)] {
            let u = try #require(DepthCutout.union(alpha: mask, width: W, height: H, labels: [], labelWidth: 0,
                                                   labelHeight: 0, region: region))
            #expect(value(u.alpha, 0.5, 0.26) == 255 && value(u.alpha, 0.6, 0.5) == 255)     // the iPad, completed
            #expect(value(u.alpha, 0.15, 0.3) == 0 && value(u.alpha, 0.32, 0.2) == 0)        // the pouch behind
            #expect(value(u.alpha, 0.85, 0.3) == 0)                                           // the tray behind
        }
    }
}

/// 12/9 fourth round: the owner's cards from 3c4fb75 / d69ad8d (cards with `top` and `p99.5`). The A/C remote on a bed
/// sheet and a toy doll switched correctly; a stuffed fabric heart under a detector outline stayed 畫作 with no question
/// (and its flat render warped the outline on the pillow's top); a MagSafe puck's cut-out held the wall socket, the plug,
/// the cable, a lamp and part of the wall. Synthetic scenes with the cards' numbers; tools/kind_port/check.py runs them.
enum Round4Scene {
    typealias S = SyntheticDepth

    /// The heart: a ~4.7 cm flat-topped pillow on a black table at 0.32 m; the detector's 8.1 % outline lies on its top.
    /// Card: plane ring 87.7 %, relief p50 14.0 % p90 17.1 % p98 17.6 %, raised 97.0 %, high 96.3 %, sheet p98 1.6 %
    /// raised 0.8 %, "middle of photo says craft 0.70 (tall)", "unsure (outlineDisagrees)" → photo cues: noCue.
    static func heartTable(_ x: Double, _ y: Double) -> Double { 1 / 0.32 + 2.5 * (y - 0.5) }
    static var heart: DepthMap {
        S.map(columns: 120, rows: 160, table: heartTable, height: { x, y in
            let dx = (x - 0.5) / 0.17, dy = (y - 0.5) / 0.19
            let r2 = dx * dx + dy * dy
            return r2 < 1 ? 0.047 * (1 - r2 * r2 * r2).squareRoot() : 0
        })
    }
    static let heartSheet = S.quad(0.365, 0.35, 0.635, 0.65)

    /// The A/C remote on a grey bed sheet at 0.22 m (noise 0.8 %), detector outline 25.4 %. Card: craft 0.92, plane ring
    /// 95.5 %, p50 1.0 % p90 6.7 % p98 7.0 %, raised 39.8 %, high 39.4 %, peak 7.2 %.
    static var remote: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.008, table: { _, y in 1 / 0.22 + 2.0 * (y - 0.5) }, height: { x, y in
            abs(x - 0.5) < 0.1 && abs(y - 0.55) < 0.25 ? 0.0135 : 0
        })
    }
    static let remoteSheet = S.quad(0.33, 0.21, 0.67, 0.957)

    /// A toy doll lying on a black table at 0.34 m (noise 0.5 %), detector outline 22.2 %. Card: craft 0.92, plane ring
    /// 73.6 %, p50 8.4 % p90 19.4 % p98 21.3 %, raised 71.9 %, high 60.2 %, peak 21.7 %.
    static var doll: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.005, table: { _, y in 1 / 0.34 + 2.0 * (y - 0.5) }, height: { x, y in
            let dx = (x - 0.5) / 0.16, dy = (y - 0.5) / 0.3
            let r2 = dx * dx + dy * dy
            return r2 < 1 ? 0.074 * (1 - r2).squareRoot() : 0
        })
    }
    static let dollSheet = S.quad(0.33, 0.2, 0.67, 0.853)

    /// The charger: a 4 cm MagSafe puck on a white mat at 0.39 m; behind it the wall (vertical, as far as the mat's back
    /// edge) with a socket and plug standing out of it, and a lamp — its pole up to the top of the photo, its 1 cm base on
    /// the mat. Card: region center, plane ring 47.5 %, edgeObj 20.2 % (peak 88.1 %), obj 9.4 % peak 31.0 % top 42.1 %.
    static func chargerTable(_ x: Double, _ y: Double) -> Double { 1 / 0.39 + 3.0 * (y - 0.5) }
    static func chargerHeight(_ x: Double, _ y: Double) -> Double {
        var z = 1 / chargerTable(x, y)
        if y < 0.33 && x < 0.5 {
            z = 1 / chargerTable(x, 0.33)
            if (0.08...0.38).contains(x) && (0.03...0.2).contains(y) { z -= 0.03 }
        }
        if (0.35...0.4).contains(x) && y < 0.4 { z = min(z, 1 / chargerTable(x, 0.4) - 0.005) }
        if inEllipse(x, y, 0.37, 0.4, 0.09, 0.04) { z = min(z, 1 / chargerTable(x, y) - 0.01) }
        if inEllipse(x, y, 0.5, 0.56, 0.13, 0.08) { z = min(z, 1 / chargerTable(x, y) - 0.04) }
        return 1 / chargerTable(x, y) - z
    }
    static var charger: DepthMap { S.map(columns: 120, rows: 160, table: chargerTable, height: chargerHeight) }

    /// Review of 654c6d4: a drawing lying on a book or box the same size as the paper (the ring is the table), under a
    /// detector outline, at 1× distances — `box` metres thick at `dist`.
    static func drawingOnABox(dist: Double, box: Double) -> DepthMap {
        S.map(columns: 120, rows: 160, table: { _, y in 1 / dist + 2.0 * (y - 0.5) }, height: { x, y in
            (0.2...0.8).contains(x) && (0.25...0.75).contains(y) ? box : 0
        })
    }
    static let boxSheet = S.quad(0.2, 0.25, 0.8, 0.75)

    /// A drawing held ~6 cm above a table at 0.3 m, the arm running from its left edge to the photo's edge.
    static var handHeld: DepthMap {
        S.map(columns: 120, rows: 160, table: { _, y in 1 / 0.3 + 2.0 * (y - 0.5) }, height: { x, y in
            if (0.25...0.75).contains(x) && (0.25...0.75).contains(y) { return 0.06 }
            return x < 0.25 && (0.45...0.6).contains(y) ? 0.06 : 0
        })
    }
    static let handHeldSheet = S.quad(0.25, 0.25, 0.75, 0.75)

    static func inEllipse(_ x: Double, _ y: Double, _ cx: Double, _ cy: Double, _ ax: Double, _ ay: Double) -> Bool {
        let dx = (x - cx) / ax, dy = (y - cy) / ay
        return dx * dx + dy * dy < 1
    }

    /// Vision's mask on the charger photo: the puck, the socket and plug, a strip of the wall, the lamp's pole and base,
    /// and the cable from the plug down the wall and over the mat to the puck — one connected mask.
    static func chargerMask(_ fx: Double, _ fy: Double) -> Bool {
        if inEllipse(fx, fy, 0.5, 0.56, 0.13, 0.08) { return true }
        if (0.08...0.38).contains(fx) && (0.03...0.2).contains(fy) { return true }
        if fx >= 0.04 && fx < 0.12 && fy <= 0.26 { return true }
        if (0.35...0.4).contains(fx) && fy < 0.4 { return true }
        if inEllipse(fx, fy, 0.37, 0.4, 0.09, 0.04) { return true }
        if (0.2...0.36).contains(fy) && abs(fx - (0.25 + (fy - 0.2) / 0.16 * 0.05)) < 0.006 { return true }
        if (0.36...0.49).contains(fy) && abs(fx - (0.3 + (fy - 0.36) / 0.13 * 0.25)) < 0.008 { return true }
        return false
    }

    /// A W × H mask (255 where `f` holds at the pixel's centre).
    static func mask(_ W: Int, _ H: Int, _ f: (Double, Double) -> Bool) -> [UInt8] {
        var a = [UInt8](repeating: 0, count: W * H)
        for y in 0..<H {
            let fy = (Double(y) + 0.5) / Double(H)
            for x in 0..<W where f((Double(x) + 0.5) / Double(W), fy) { a[y * W + x] = 255 }
        }
        return a
    }

    static func rects(_ rs: [(Double, Double, Double, Double)]) -> (Double, Double) -> Bool {
        { fx, fy in rs.contains { fx >= $0.0 && fx < $0.2 && fy >= $0.1 && fy < $0.3 } }
    }
}

struct KindRound4Tests {
    typealias S = SyntheticDepth

    /// The heart: the whole outline floats ~14 % of the distance above a well-fitted table ring — an object's top, not a
    /// sheet. Before: `raisedSheet`, vetoed by the middle of the photo (`outlineDisagrees`), and the photo cues had nothing
    /// (a centred single object the outline covers, IoU 0.85, fill 0.57, is exactly what a tilted sheet looks like to
    /// them). Now: judged as the object, a confident craft — switched. Under a Vision outline the sheet checks stay.
    @Test func heartUnderADetectorOutlineSwitches() {
        let s = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect(s.kind == .craft && s.reason == "tall" && s.basis == .depth)
        #expect(s.confidence >= KindSuggestion.switchConfidence && s.action(current: .flat) == .switchTo(.craft))
        #expect(s.scores.outlineOnObject && s.scores.p50 >= KindClassifier.objectTopP50)
        #expect(s.scores.raised >= KindClassifier.objectTopRaised && abs(s.scores.planeInliers - 0.877) < 0.02)
        #expect(s.scores.lines.contains { $0.hasPrefix("outline floats above the table") })
        #expect(abs(Round4Scene.heartSheet.area - 0.081) < 1e-9)
        let vision = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: true)
        #expect(!vision.scores.outlineOnObject)
        // the cues alone still don't ask: noted, not changed (they can't tell it from a tilted sheet)
        var paper = PaperDetection(quad: Round4Scene.heartSheet, isGuess: false, method: .detector)
        paper.detectorScore = 0.49
        let fg = ForegroundCues(area: 0.088, fill: 0.57, touchedSides: 0, instances: 1, iouWithQuad: 0.85, centralShare: 0.51)
        #expect(KindClassifier.imageCues(current: .flat, paper: paper, foreground: fg).kind == nil)
    }

    /// Review of 654c6d4: the route needs a real height (p50 × the table's distance ≥ 3.5 cm), not 10 % of the distance —
    /// at 1× a drawing on a 2.5 cm book at 0.22 m is 11.4 %, on a 3 cm box at 0.25 m 12 %: no switch (as before round 4).
    /// The heart is ~4.5 cm and still switches; with a disparity that isn't metric (no distance) it only asks.
    @Test func objectTopNeedsARealHeight() {
        for (dist, box) in [(0.22, 0.025), (0.25, 0.03), (0.20, 0.02)] {
            let s = KindClassifier.classify(depth: Round4Scene.drawingOnABox(dist: dist, box: box),
                                            paperQuad: Round4Scene.boxSheet, outlineTrusted: false)
            #expect(!s.scores.outlineOnObject, "\(dist) m, \(box) m")
            #expect(s.scores.objectTopHeight.map { abs($0 - box) < 0.002 } == true, "\(dist) m, \(box) m")
            #expect(s.action(current: .flat) != .switchTo(.craft), "\(dist) m, \(box) m")
        }
        let heart = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect((heart.scores.objectTopHeight ?? 0) >= KindClassifier.objectTopHeight)
        #expect(heart.scores.lines.contains { $0.contains("cm → an object's top") })
        let m = Round4Scene.heart
        let relative = DepthMap(width: m.width, height: m.height, disparity: m.disparity.map { $0 * 100 })
        let unsure = KindClassifier.classify(depth: relative, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect(unsure.kind == .craft && unsure.scores.outlineOnObject && unsure.scores.objectTopHeight == nil)
        #expect(unsure.confidence <= KindClassifier.uncertainCap && unsure.action(current: .flat) == .suggest(.craft))
    }

    /// Review of 654c6d4 / 12/10 round 5: only a craft verdict keeps the flat render off a floating outline (a question
    /// is enough since round 5). A drawing held above the table floats too (the flag is set), but the hand runs to the
    /// photo's edge, its sheet is flat and depth has no verdict: it is still straightened to its outline. The heart's
    /// outline is not, nor is one depth only asks about.
    @Test func handHeldDrawingKeepsItsOutline() {
        let held = KindClassifier.classify(depth: Round4Scene.handHeld, paperQuad: Round4Scene.handHeldSheet, outlineTrusted: false)
        #expect(held.kind == nil && held.reason == "edgeObject" && held.scores.outlineOnObject)
        #expect((held.scores.sheetP995 ?? 1) < KindClassifier.curvedTop)
        #expect(!KindClassifier.flatRenderSkipsOutline(held))
        let heart = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect(KindClassifier.flatRenderSkipsOutline(heart))
        var asked = heart
        asked.confidence = KindClassifier.uncertainCap
        #expect(KindClassifier.flatRenderSkipsOutline(asked))
        asked.confidence = 0.5
        #expect(!KindClassifier.flatRenderSkipsOutline(asked))
    }

    /// Lifted paper is never an object's top: the contact book, both collages, a 1 cm notebook, a drawing on a 2.5 cm
    /// book (p50 ≤ 7 %) — not even under a detector outline.
    @Test func liftedSheetsAreNoObjectTop() {
        let book = S.map(height: { x, y in (0.18...0.82).contains(x) && (0.18...0.82).contains(y) ? 0.025 : 0 })
        let cards: [(String, Quad, DepthMap)] = [
            ("contact book", Round3Scene.contactBookSheet, Round3Scene.contactBook),
            ("collage", Round3Scene.collageSheet, Round3Scene.collage),
            ("earlier collage", Round3Scene.earlierCollageSheet, Round3Scene.earlierCollage),
            ("notebook", Round3Scene.notebookSheet, Round3Scene.notebookWith { _, _ in 0 }),
            ("drawing on a book", S.sheet, book),
        ]
        for (name, sheet, map) in cards {
            let s = KindClassifier.classify(depth: map, paperQuad: sheet, outlineTrusted: false)
            #expect(!s.scores.outlineOnObject, "\(name)")
            #expect(KindClassifier.classify(depth: map, paperQuad: sheet).reason == (name == "drawing on a book" ? "raisedSheet" : "liftedPaper"),
                    "\(name)")
        }
    }

    /// The remote and the doll switched correctly and still do.
    @Test func remoteAndDollStillSwitch() {
        let remote = KindClassifier.classify(depth: Round4Scene.remote, paperQuad: Round4Scene.remoteSheet, outlineTrusted: false)
        #expect(remote.kind == .craft && remote.reason == "tall" && remote.action(current: .flat) == .switchTo(.craft))
        #expect(!remote.scores.outlineOnObject && abs(remote.scores.raised - 0.398) < 0.02)
        let doll = KindClassifier.classify(depth: Round4Scene.doll, paperQuad: Round4Scene.dollSheet, outlineTrusted: false)
        #expect(doll.kind == .craft && doll.reason == "tall" && doll.action(current: .flat) == .switchTo(.craft))
    }

    /// The charger's cut-out keeps only the puck: the socket and plug, the wall, the lamp's pole and base go, and so does
    /// the cable that joined them to the puck in Vision's mask; completing the puck afterwards adds none of it back.
    @Test func chargerCutoutKeepsOnlyThePuck() throws {
        let region = try #require(DepthCutout.raisedRegion(Round4Scene.charger))
        let W = 300, H = 400
        func value(_ a: [UInt8], _ fx: Double, _ fy: Double) -> UInt8 { a[Int(fy * Double(H)) * W + Int(fx * Double(W))] }
        let mask = Round4Scene.mask(W, H, Round4Scene.chargerMask)
        let trimmed = try #require(DepthCutout.trimBackground(alpha: mask, width: W, height: H, region: region))
        #expect(value(trimmed, 0.5, 0.56) == 255 && value(trimmed, 0.6, 0.6) == 255)          // the puck
        #expect(value(trimmed, 0.25, 0.1) == 0 && value(trimmed, 0.08, 0.15) == 0)            // plug, wall
        #expect(value(trimmed, 0.375, 0.2) == 0 && value(trimmed, 0.33, 0.4) == 0)            // lamp pole, base
        #expect(value(trimmed, 0.4346, 0.43) == 0 && value(trimmed, 0.27, 0.28) == 0)         // the cable
        let u = DepthCutout.union(alpha: trimmed, width: W, height: H, labels: [], labelWidth: 0, labelHeight: 0, region: region)
        let final = u?.alpha ?? trimmed
        #expect(value(final, 0.25, 0.1) == 0 && value(final, 0.375, 0.2) == 0)
    }

    /// The iPad: with the pouch and the tray behind it in Vision's mask, they go and the iPad stays; with the iPad alone
    /// in the mask nothing changes. Nor does it for a craft running off the photo, a hand holding it at its depth, a big
    /// craft off the edge beside a small thing, a pompom on a plate running off the photo, or a pouch behind a box that
    /// stays inside the photo and isn't far behind (it could be part of the craft).
    @Test func trimLeavesCraftsAlone() throws {
        let W = 300, H = 400
        func value(_ a: [UInt8], _ fx: Double, _ fy: Double) -> UInt8 { a[Int(fy * Double(H)) * W + Int(fx * Double(W))] }
        let iPad = try #require(DepthCutout.raisedRegion(Round3Scene.iPad))
        let withBehind = Round4Scene.mask(W, H, Round4Scene.rects([(0.28, 0.25, 0.72, 0.7), (0.0, 0.14, 0.35, 0.42),
                                                                   (0.65, 0.14, 1.0, 0.4)]))
        let t = try #require(DepthCutout.trimBackground(alpha: withBehind, width: W, height: H, region: iPad))
        #expect(value(t, 0.5, 0.5) == 255 && value(t, 0.5, 0.3) == 255)
        #expect(value(t, 0.15, 0.3) == 0 && value(t, 0.85, 0.3) == 0)
        let alone = Round4Scene.mask(W, H, Round4Scene.rects([(0.3, 0.27, 0.7, 0.68)]))
        #expect(DepthCutout.trimBackground(alpha: alone, width: W, height: H, region: iPad) == nil)

        let cases: [(String, DepthMap, [(Double, Double, Double, Double)])] = [
            ("off both sides", S.map(height: { _, y in (0.3...0.7).contains(y) ? 0.03 : 0 }), [(0.0, 0.3, 1.0, 0.7)]),
            ("hand at its depth", S.map(height: { x, y in
                ((0.4...0.6).contains(x) && (0.4...0.6).contains(y)) || (x < 0.42 && (0.47...0.53).contains(y)) ? 0.03 : 0
            }), [(0.4, 0.4, 0.6, 0.6), (0.0, 0.47, 0.42, 0.53)]),
            ("big craft off the edge", S.map(table: { _, y in 1 / 0.35 + 1.5 * (y - 0.5) }, height: { x, y in
                if x <= 0.45 && (0.3...0.7).contains(y) { return 0.05 }
                return (0.55...0.65).contains(x) && (0.45...0.6).contains(y) ? 0.03 : 0
            }), [(0.0, 0.3, 0.45, 0.7), (0.55, 0.45, 0.65, 0.6)]),
            ("pompom on a plate", S.map(height: { x, y in
                x <= 0.7 && (0.2...0.8).contains(y) ? 0.015 + S.dome(0.4, 0.5, 0.06, 0.03)(x, y) : 0
            }), [(0.0, 0.2, 0.7, 0.8)]),
            ("pouch behind a box", S.map(table: { _, y in 1 / 0.35 + 1.5 * (y - 0.5) }, height: { x, y in
                if (0.35...0.65).contains(x) && (0.45...0.8).contains(y) { return 0.06 }
                return (0.38...0.62).contains(x) && (0.25...0.45).contains(y) ? 0.02 : 0
            }), [(0.35, 0.45, 0.65, 0.8), (0.38, 0.25, 0.62, 0.45)]),
        ]
        for (name, map, rs) in cases {
            let region = try #require(DepthCutout.raisedRegion(map), "\(name)")
            let mask = Round4Scene.mask(400, 300, Round4Scene.rects(rs))
            #expect(DepthCutout.trimBackground(alpha: mask, width: 400, height: 300, region: region) == nil, "\(name)")
        }
    }

    /// Review of 654c6d4: pieces of the craft that the frame cuts are no background — two clay pieces, the left one (3 cm)
    /// running off the photo beside a taller right one (4 cm); a big 2 cm craft running off the edge beside a 5 cm small
    /// piece. Compared with the subject's middle they were removed; with its far side (8 %) they stay.
    @Test func trimKeepsCraftPiecesCutByTheFrame() throws {
        let table: (Double, Double) -> Double = { _, y in 1 / 0.35 + 1.5 * (y - 0.5) }
        let left = S.dome(0.1, 0.5, 0.18, 0.03), right = S.dome(0.65, 0.5, 0.12, 0.04)
        let clay = S.map(table: table, height: { x, y in max(left(x, y), right(x, y)) })
        let clayRegion = try #require(DepthCutout.raisedRegion(clay))
        let clayMask = Round4Scene.mask(400, 300) { fx, fy in left(fx, fy) > 0 || right(fx, fy) > 0 }
        #expect(DepthCutout.trimBackground(alpha: clayMask, width: 400, height: 300, region: clayRegion) == nil)
        let piece = S.dome(0.7, 0.5, 0.06, 0.05)
        let low = S.map(table: table, height: { x, y in x <= 0.5 && (0.25...0.75).contains(y) ? 0.02 : max(0, piece(x, y)) })
        let lowRegion = try #require(DepthCutout.raisedRegion(low))
        let lowMask = Round4Scene.mask(400, 300) { fx, fy in (fx <= 0.5 && (0.25...0.75).contains(fy)) || piece(fx, fy) > 0 }
        #expect(DepthCutout.trimBackground(alpha: lowMask, width: 400, height: 300, region: lowRegion) == nil)
    }
}

/// 12/10 round 5 (a6c4519 at a restaurant, 1×). Synthetic numbers only: the owner's photos stay private. The same scenes
/// run through tools/kind_port (check.py) with the same results.
enum Round5Scene {
    typealias S = SyntheticDepth

    /// A: a green melamine bowl (~12 cm, its side facing the camera) at 0.5 m on a restaurant table, the room 2–3 m
    /// away above y = 0.22. The detector's 20.1 % outline lies on the room behind: its ring is no table (noPlane), the
    /// middle of the photo is judged instead — table all around, nothing high at the photo's edge, a big object. Before
    /// round 5 that was only asked, and the flat preview was warped to the outline (a strip of the room).
    static func aTable(_ x: Double, _ y: Double) -> Double { 1 / 0.5 + 2.5 * (y - 0.5) }
    static func aHeight(_ x: Double, _ y: Double) -> Double {
        if y < 0.22 {
            var r = DeterministicRandom(seed: UInt64(0x5A + Int(x * 25) * 64 + Int(y * 30)))
            return 1 / aTable(x, y) - (2.0 + 1.0 * r.nextUnit())
        }
        if (0.3...0.7).contains(x) && (0.35...0.75).contains(y) {
            let u = (x - 0.5) / 0.2
            return 1 / aTable(x, y) - (1 / aTable(x, 0.75) - (0.75 - y) / 0.4 * 0.12 + 0.03 * u * u)
        }
        return 0
    }
    static var a: DepthMap { S.map(columns: 120, rows: 160, noise: 0.004, table: aTable, height: aHeight) }
    static let aSheet = S.quad(0.2, 0.02, 0.8, 0.355)

    /// B: a white bowl at 0.28 m — soup 5 cm up, the inside walls to the 8.7 cm rim, the outside down to the table — and
    /// black plates (2.5 cm) either side running off the photo; `joined`: the right one meets the bowl's side (3.5 cm),
    /// as the card's edgeObj suggests. The detector's 12.2 % outline lies on the bowl's inside.
    static func bTable(_ x: Double, _ y: Double) -> Double { 1 / 0.28 + 3.0 * (y - 0.5) }
    static func bBowl(_ x: Double, _ y: Double) -> Double {
        let dx = abs(x - 0.5) / 0.27, dy = abs(y - 0.47) / 0.17
        let r = (dx * dx * dx * dx + dy * dy * dy * dy).squareRoot().squareRoot()
        if r >= 1 { return 0 }
        if r < 0.55 { return 0.05 }
        if r < 0.85 { return 0.05 + (r - 0.55) / 0.3 * 0.037 }
        return 0.087 * (1 - (r - 0.85) / 0.15).squareRoot()
    }
    static func bPlates(_ x: Double, _ y: Double, joined: Bool) -> Double {
        var h = (x < 0.09 || x > 0.91) && (0.25...0.6).contains(y) ? 0.025 : 0.0
        if joined && x >= 0.75 && (0.4...0.54).contains(y) { h = max(h, 0.035) }
        return h
    }
    static func b(joined: Bool) -> DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.008, table: bTable, height: { x, y in
            max(Round5Scene.bBowl(x, y), Round5Scene.bPlates(x, y, joined: joined))
        })
    }
    static let bSheet = S.quad(0.27, 0.325, 0.73, 0.59)

    /// C: a 3.2 cm power bank at 0.24 m; the detector's 8.8 % outline lies on its blank top.
    static func cTable(_ x: Double, _ y: Double) -> Double { 1 / 0.24 + 3.0 * (y - 0.5) }
    static var c: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.002, table: cTable, height: { x, y in
            (0.33...0.67).contains(x) && (0.38...0.7).contains(y) ? 0.032 : 0
        })
    }
    static let cSheet = S.quad(0.35, 0.4, 0.65, 0.693)

    /// Review of 814b49b: a drawing held `lift` above a table at `dist` (as `Round4Scene.handHeld`: the arm runs to the
    /// photo's left edge), a thumb pressing on its front — x0, x1, y0, y1 in the photo and its height above the sheet.
    typealias Thumb = (x0: Double, x1: Double, y0: Double, y1: Double, h: Double)
    static func handHeld(lift: Double = 0.06, dist: Double = 0.3, thumb: Thumb? = nil) -> DepthMap {
        S.map(columns: 120, rows: 160, table: { _, y in 1 / dist + 2.0 * (y - 0.5) }, height: { x, y in
            if let t = thumb, x >= t.x0, x <= t.x1, y >= t.y0, y <= t.y1 { return lift + t.h }
            let sheet = (0.25...0.75).contains(x) && (0.25...0.75).contains(y)
            let arm = x < 0.25 && (0.45...0.6).contains(y)
            return sheet || arm ? lift : 0
        })
    }
    static let handHeldSheet = S.quad(0.25, 0.25, 0.75, 0.75)
    /// A thumb at the sheet's left edge (where the arm is): `share` of the 0.5 × 0.5 sheet, `high` above it.
    static func thumbOnSheet(share: Double, high: Double) -> Thumb {
        let half = share * 0.25 / 0.05 / 2
        return (x0: 0.25, x1: 0.30, y0: 0.525 - half, y1: 0.525 + half, h: high)
    }
}

struct KindRound5Tests {
    /// A: the middle of the photo is clean (table ring ≥ 70 %, nothing high at the edge, a big object several cm tall):
    /// the craft verdict may switch now. The flat preview no longer warps to the rejected outline.
    @Test func cardAGreenBowlSwitches() {
        let s = KindClassifier.classify(depth: Round5Scene.a, paperQuad: Round5Scene.aSheet, outlineTrusted: false)
        #expect(s.kind == .craft && s.reason == "tall" && s.scores.region == "center")
        #expect(s.scores.fallback.hasPrefix("noPlane") && !s.scores.fallbackCapped)
        #expect(s.scores.planeInliers >= KindClassifier.strongInliers && s.scores.highAtEdge < 0.01)
        #expect(s.scores.largestHigh >= KindClassifier.strongObject)
        #expect((s.scores.peakHeight ?? 0) >= KindClassifier.strongHeight)
        #expect(KindClassifier.isStrongMiddle(s))
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(KindClassifier.flatRenderSkipsOutline(s))
    }

    /// B: the outline floats ~5.6 cm on the bowl's inside. On its own the bowl is judged as the object: craft, switched.
    /// Joined to a plate that runs off the photo (edgeObj ~100 %, as on the card) neither the outline nor the middle of
    /// the photo gives a verdict — but the floating surface is curved (soup and walls, p99.5 ≥ 3 %): asked
    /// (`floatingTop`). Either way the flat preview isn't warped to the bowl's inside.
    @Test func cardBWhiteBowlIsJudgedAsAnObject() {
        let alone = KindClassifier.classify(depth: Round5Scene.b(joined: false), paperQuad: Round5Scene.bSheet,
                                            outlineTrusted: false)
        #expect(alone.kind == .craft && alone.reason == "tall" && alone.scores.outlineOnObject)
        #expect((alone.scores.objectTopHeight ?? 0) >= KindClassifier.objectTopHeight)
        #expect(alone.action(current: .flat) == .switchTo(.craft))
        #expect(KindClassifier.flatRenderSkipsOutline(alone))
        let joined = KindClassifier.classify(depth: Round5Scene.b(joined: true), paperQuad: Round5Scene.bSheet,
                                             outlineTrusted: false)
        #expect(joined.kind == .craft && joined.reason == "floatingTop" && joined.scores.outlineOnObject)
        #expect(joined.scores.highAtEdge > 0.9 && (joined.scores.sheetP995 ?? 0) >= KindClassifier.curvedTop)
        #expect(joined.confidence <= KindClassifier.uncertainCap && joined.action(current: .flat) == .suggest(.craft))
        #expect(KindClassifier.flatRenderSkipsOutline(joined))
    }

    /// C: the outline floats 3.2 cm (2–3.5 cm: no object top) and the middle of the photo says craft → asked (0.7), never
    /// silent and never a switch; the flat preview isn't warped to the blank top.
    @Test func cardCPowerBankAsks() {
        let s = KindClassifier.classify(depth: Round5Scene.c, paperQuad: Round5Scene.cSheet, outlineTrusted: false)
        #expect(s.kind == .craft && s.scores.judgedOnMiddle && !s.scores.outlineOnObject)
        #expect(s.scores.objectTopHeight.map { abs($0 - 0.032) < 0.002 } == true)
        #expect(KindClassifier.floatBand(s.scores) == .band)
        #expect(s.confidence <= KindClassifier.uncertainCap && s.action(current: .flat) == .suggest(.craft))
        #expect(s.scores.lines.contains { $0.hasPrefix("outline floats ~3.") && $0.hasSuffix("middle of photo, ask only") })
        #expect(KindClassifier.flatRenderSkipsOutline(s))
    }

    /// Below 2 cm nothing changes: a drawing on a 1.5 cm book (at 1×, 0.22 m) is no floating outline, kept and warped.
    /// A drawing on a 2.5 / 3 cm box may be asked about now (and then not warped) — never switched.
    @Test func floatingBandLimits() {
        let low = KindClassifier.classify(depth: Round4Scene.drawingOnABox(dist: 0.22, box: 0.015),
                                          paperQuad: Round4Scene.boxSheet, outlineTrusted: false)
        #expect(KindClassifier.floatBand(low.scores) == nil)
        #expect(low.action(current: .flat) == .keep && !KindClassifier.flatRenderSkipsOutline(low))
        for (dist, box) in [(0.22, 0.025), (0.25, 0.03)] {
            let s = KindClassifier.classify(depth: Round4Scene.drawingOnABox(dist: dist, box: box),
                                            paperQuad: Round4Scene.boxSheet, outlineTrusted: false)
            #expect(KindClassifier.floatBand(s.scores) == .band, "\(dist) m, \(box) m")
            #expect(s.action(current: .flat) != .switchTo(.craft), "\(dist) m, \(box) m")
        }
    }

    /// Review of 814b49b: a thumb pressing on a held drawing (0.7–2 % of the sheet, 1–1.5 cm, at 0.3–0.4 m) moves the
    /// sheet's p99.5 to 3–6.5 %: `floatingTop` asked and the preview lost the outline. The curved part must also cover
    /// ≥ `curvedTopArea` 8 % of the outline (the joined bowl: 16 %; a thumb: 1–2 %) — back to no verdict, straightened.
    /// A drawing held 10 cm up is asked (`tallAtEdge`, about the arm reaching in, as before) and still straightened.
    @Test func thumbOnAHeldDrawingIsNoCurvedTop() {
        var movedP995 = 0
        for share in [0.007, 0.01, 0.02] {
            for high in [0.01, 0.015] {
                for dist in [0.3, 0.4] {
                    let thumb = Round5Scene.thumbOnSheet(share: share, high: high)
                    let s = KindClassifier.classify(depth: Round5Scene.handHeld(dist: dist, thumb: thumb),
                                                    paperQuad: Round5Scene.handHeldSheet, outlineTrusted: false)
                    let label = "\(share) of the sheet, \(high) m, \(dist) m"
                    #expect(s.kind == nil && s.reason == "edgeObject" && s.scores.outlineOnObject, "\(label)")
                    #expect((s.scores.sheetRaised ?? 1) < KindClassifier.curvedTopArea, "\(label)")
                    #expect(!KindClassifier.flatRenderSkipsOutline(s), "\(label)")
                    if (s.scores.sheetP995 ?? 0) >= KindClassifier.curvedTop { movedP995 += 1 }
                }
            }
        }
        #expect(movedP995 >= 6)   // p99.5 alone would have asked about most of them (11 of 12 in the port)
        let bowl = KindClassifier.classify(depth: Round5Scene.b(joined: true), paperQuad: Round5Scene.bSheet,
                                           outlineTrusted: false)
        #expect(bowl.reason == "floatingTop" && (bowl.scores.sheetRaised ?? 0) >= KindClassifier.curvedTopArea)
        let up = KindClassifier.classify(depth: Round5Scene.handHeld(lift: 0.10), paperQuad: Round5Scene.handHeldSheet,
                                         outlineTrusted: false)
        #expect(up.kind == .craft && up.reason == "tallAtEdge" && up.scores.outlineOnObject)
        #expect(up.action(current: .flat) == .suggest(.craft))
        #expect(!KindClassifier.flatRenderSkipsOutline(up))
    }

    /// The earlier cards keep their answers: the hand-held drawing (no verdict, straightened), the heart (switch, not
    /// warped), and lifted paper — the contact book, the collage, a 1 cm notebook: no question under Vision's outline,
    /// never a switch under the detector's, always straightened.
    @Test func earlierCardsKeepTheirAnswers() {
        let held = KindClassifier.classify(depth: Round4Scene.handHeld, paperQuad: Round4Scene.handHeldSheet,
                                           outlineTrusted: false)
        #expect(held.kind == nil && held.reason == "edgeObject" && !KindClassifier.flatRenderSkipsOutline(held))
        let heart = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect(heart.action(current: .flat) == .switchTo(.craft) && KindClassifier.flatRenderSkipsOutline(heart))
        let sheets: [(String, Quad, DepthMap)] = [
            ("contact book", Round3Scene.contactBookSheet, Round3Scene.contactBook),
            ("collage", Round3Scene.collageSheet, Round3Scene.collage),
            ("notebook", Round3Scene.notebookSheet, Round3Scene.notebookWith { _, _ in 0 }),
        ]
        for (name, sheet, map) in sheets {
            let vision = KindClassifier.classify(depth: map, paperQuad: sheet)
            #expect(vision.action(current: .flat) == .keep && !KindClassifier.flatRenderSkipsOutline(vision), "\(name)")
            let detector = KindClassifier.classify(depth: map, paperQuad: sheet, outlineTrusted: false)
            #expect(detector.action(current: .flat) != .switchTo(.craft), "\(name)")
            #expect(!KindClassifier.flatRenderSkipsOutline(detector), "\(name)")
        }
    }
}

/// 12/10 round 6: ten cards the owner took with the a6c4519 build (round 4 — round 5 never reached his phone), 1×.
/// Synthetic numbers only: the photos stay private. The same scenes run through tools/kind_port (check.py).
enum Round6Scene {
    typealias S = SyntheticDepth

    /// (1) A drawing with cotton wool glued on (a layer ~7 mm, a thick tuft), Vision 14 %, 0.43 m. Card: liftedPaper,
    /// high 1.5 %, raised 34.8 %, sheet p98 3.0 % → no question (correct, kept).
    static var cottonDrawing: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.003, table: { _, y in 1 / 0.43 + 2.0 * (y - 0.5) }, height: { x, y in
            guard (0.31...0.69).contains(x), (0.36...0.73).contains(y) else { return 0 }
            let u = (x - 0.31) / 0.38, v = (y - 0.36) / 0.37
            var h = 0.002 + 0.006 * ((u - 0.5) * (u - 0.5) + (v - 0.4) * (v - 0.4))
            if (0.2...0.8).contains(u) && (0.15...0.7).contains(v) { h += 0.0075 }
            if (0.42...0.52).contains(u) && (0.3...0.42).contains(v) { h += 0.013 }
            return h
        })
    }
    static let cottonSheet = S.quad(0.31, 0.36, 0.69, 0.73)

    /// (2) An A4 drawing on a coffee table seen from standing height: the floor ~0.94 m away, the table top ~0.28 m
    /// above it (its own plane), running off the photo's left edge; magazines (2 cm) at the left edge, a TV cabinet
    /// and a basket stool behind. The brightness detector's outline (57 %) is the table top. Card: ring 61.9 % ~0.94 m,
    /// p50 29.8 %, edgeObj 88.9 % (peak 43.9 %), "outline floats ~27.4cm" → tallAtEdge, asked, whole-photo preview.
    static func floorPlane(_ x: Double, _ y: Double) -> Double { 1 / 0.94 + 0.6 * (y - 0.5) }
    static func tableTop(_ x: Double, _ y: Double) -> Double { 1 / 0.66 + 2.0 * (y - 0.5) }
    static func onTable(_ x: Double, _ y: Double) -> Bool { y >= 0.205 && y <= 0.875 && x <= 0.92 + 0.08 * (y - 0.21) / 0.66 }
    static func livingRoomHeight(_ x: Double, _ y: Double) -> Double {
        if y < 0.15 { return 0.35 }
        if x > 0.84 && (0.06...0.3).contains(y) && !onTable(x, y) { return 0.40 }
        if onTable(x, y) {
            var h = 1 / floorPlane(x, y) - 1 / tableTop(x, y)
            if x < 0.1 && (0.4...0.62).contains(y) { h += 0.02 }
            return h
        }
        return 0
    }
    static var livingRoom: DepthMap { S.map(columns: 120, rows: 160, noise: 0.009, table: floorPlane, height: livingRoomHeight) }
    static let tableSheet = Quad(topLeft: .init(x: 0.02, y: 0.22), topRight: .init(x: 0.92, y: 0.21),
                                 bottomRight: .init(x: 0.97, y: 0.85), bottomLeft: .init(x: 0.02, y: 0.87))
    /// The drawing on it (A4 in the photo's pixels: 0.377 × 0.75 ≈ 1.414 × 0.2).
    static let drawingOnTable = S.quad(0.33, 0.52, 0.707, 0.72)

    /// (4) A cat lying on a rug at 0.69 m, the detector's outline 24 % on it. Card: craft 0.92 (correct, kept).
    static var cat: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.004, table: { _, y in 1 / 0.69 + 1.5 * (y - 0.5) },
              height: S.dome(0.42, 0.5, 0.22, 0.27))
    }
    static let catSheet = S.quad(0.25, 0.3, 0.75, 0.78)

    /// (6) A closed iPad folio (the map sees ~2 mm) on a black desk at 0.36 m, a low-quality map. Card: flat 0.70 level.
    static var folio: DepthMap {
        let m = S.map(columns: 120, rows: 160, noise: 0.007, table: { _, y in 1 / 0.36 + 2.0 * (y - 0.5) }, height: { x, y in
            (0.35...0.65).contains(x) && (0.4...0.79).contains(y) ? 0.002 : 0
        })
        return DepthMap(width: m.width, height: m.height, disparity: m.disparity, isLowQuality: true)
    }
    static let folioSheet = S.quad(0.35, 0.4, 0.65, 0.79)

    /// (8) A quilted cloud cushion (~4 cm) on a black desk at 0.30 m, a monitor stand along the top, a mat at the right;
    /// no paper. Card: craft 0.92 (correct, kept).
    static var cushion: DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.003, table: { _, y in 1 / 0.30 + 2.0 * (y - 0.5) }, height: { x, y in
            var h = S.dome(0.5, 0.52, 0.2, 0.039)(x, y)
            if y < 0.1 { h = max(h, 0.05) }
            if x > 0.92 { h = max(h, 0.012) }
            return h
        })
    }

    /// (9) A tumbler (~20 cm) on a kitchen counter at 0.43 m; a clear cup off the left edge, a glass behind touching
    /// both in the photo, a jar off the right edge, the kitchen 1.5–2 m behind. `size` scales the tumbler's width.
    /// Card: obj 25.5 % split, edgeObj 11.5 % → craft 0.70, asked.
    static func counter(_ x: Double, _ y: Double) -> Double { 1 / 0.43 + 2.5 * (y - 0.5) }
    static func kitchen(tumbler: Bool = true, size: Double = 1) -> DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.003, table: counter, height: { x, y in
            let t = 1 / Round6Scene.counter(x, y)
            if y < 0.3 {
                var r = DeterministicRandom(seed: UInt64(0x9C + Int(x * 20) * 64 + Int(y * 30)))
                return t - (1.5 + 0.5 * r.nextUnit())
            }
            var h = 0.0
            let half = 0.17 * size
            if tumbler && x >= 0.5 - half && x <= 0.5 + half && (0.3...0.74).contains(y) {
                let u = (x - 0.5) / half
                h = t - (1 / Round6Scene.counter(x, 0.74) + 0.02 * u * u)
            } else if x < 0.17 && (0.36...0.72).contains(y) {
                h = t - (1 / Round6Scene.counter(x, 0.72) + 0.02)
            } else if x >= 0.15 && x < 0.5 - half && (0.31...0.46).contains(y) {
                h = t - (1 / Round6Scene.counter(x, 0.46) + 0.01)
            } else if x > 0.76 && (0.29...0.56).contains(y) {
                h = t - (1 / Round6Scene.counter(x, 0.56) + 0.01)
            }
            return max(0, h)
        })
    }

    /// (10) School papers in a clear folder (~1 cm) on a desk at 0.46 m, Vision 20.5 %; a bag beside its corner (10 cm,
    /// a sliver inside the outline) and a glare speck on the sleeve (one or two readings at 10 cm). Card: "top 21.7 %"
    /// → someRelief, asked.
    static func folder(speck: Bool = true, beside: Bool = true) -> DepthMap {
        S.map(columns: 120, rows: 160, noise: 0.004, table: { _, y in 1 / 0.46 + 2.0 * (y - 0.5) }, height: { x, y in
            var h = 0.0
            if (0.27...0.76).contains(x) && (0.3...0.72).contains(y) { h = 0.0088 + 0.0035 * (x - 0.27) / 0.49 }
            if beside { h = max(h, S.dome(0.835, 0.255, 0.075, 0.10)(x, y)) }
            if speck && (0.300...0.310).contains(x) && (0.680...0.688).contains(y) { h = 0.10 }
            return h
        })
    }
    static let folderSheet = S.quad(0.27, 0.3, 0.76, 0.72)

    /// A square outline of `area` in the middle (the photo cues only use its area).
    static func outline(area: Double) -> Quad {
        let half = area.squareRoot() / 2
        return S.quad(0.5 - half, 0.5 - half, 0.5 + half, 0.5 + half)
    }
}

struct KindRound6Tests {
    typealias S = SyntheticDepth

    /// (2) The detector's outline is the coffee table's top: it floats ~29 cm over the floor and runs off the photo —
    /// furniture-sized, a table top, not an object's top. What lies on it is judged on its own plane: flat, no
    /// question (2069f8d: tallAtEdge, asked). A craft standing on it still switches; the drawing's own outline lies
    /// flat on it (the render straightens that one: `PaperCandidateScoring.sheetsOnTable`).
    @Test func tableTopIsNoObjectTop() {
        let s = KindClassifier.classify(depth: Round6Scene.livingRoom, paperQuad: Round6Scene.tableSheet, outlineTrusted: false)
        #expect(s.kind == .flat && s.action(current: .flat) == .keep)
        #expect(s.scores.planeSource == "top" && !s.scores.outlineOnObject)
        #expect((s.scores.tableTopHeight ?? 0) >= KindClassifier.tableTopHeight)
        #expect(s.scores.lines.contains { $0.contains("a table top") })
        #expect(!KindClassifier.flatRenderSkipsOutline(s))
        let sheet = KindClassifier.classify(depth: Round6Scene.livingRoom, paperQuad: Round6Scene.drawingOnTable,
                                            outlineTrusted: false)
        #expect(sheet.kind != .craft && KindClassifier.floatBand(sheet.scores) == nil)
        #expect(sheet.scores.fallback.isEmpty && sheet.scores.tableTopHeight == nil)
        let craft = S.map(columns: 120, rows: 160, noise: 0.009, table: Round6Scene.floorPlane, height: { x, y in
            Round6Scene.livingRoomHeight(x, y) + S.dome(0.55, 0.55, 0.1, 0.08)(x, y)
        })
        let onTable = KindClassifier.classify(depth: craft, paperQuad: Round6Scene.tableSheet, outlineTrusted: false)
        #expect(onTable.kind == .craft && onTable.action(current: .flat) == .switchTo(.craft))
        #expect(onTable.scores.tableTopHeight != nil)
    }

    /// Not furniture: the heart, a hand-held drawing (also held 10 cm up), an 18 cm box craft whose top the detector
    /// outlines (small, inside the photo) — object tops as before.
    @Test func smallerTopsAreNoTable() {
        let heart = KindClassifier.classify(depth: Round4Scene.heart, paperQuad: Round4Scene.heartSheet, outlineTrusted: false)
        #expect(heart.scores.tableTopHeight == nil && heart.action(current: .flat) == .switchTo(.craft))
        for lift in [0.06, 0.10] {
            let held = KindClassifier.classify(depth: Round5Scene.handHeld(lift: lift), paperQuad: Round5Scene.handHeldSheet,
                                               outlineTrusted: false)
            #expect(held.scores.tableTopHeight == nil, "\(lift)")
        }
        let box = S.map(columns: 120, rows: 160, noise: 0.004, table: { _, y in 1 / 0.45 + 2.0 * (y - 0.5) }, height: { x, y in
            (0.35...0.65).contains(x) && (0.35...0.62).contains(y) ? 0.18 : 0
        })
        let top = KindClassifier.classify(depth: box, paperQuad: S.quad(0.38, 0.38, 0.62, 0.6), outlineTrusted: false)
        #expect(top.scores.outlineOnObject && top.scores.tableTopHeight == nil)
        #expect(top.action(current: .flat) == .switchTo(.craft))
    }

    /// (9) The tumbler is kept apart from the cups at the edges only by a depth step (split): it was held to 0.70.
    /// Big (≥ 10 %) and clearly tall (≥ 5 cm): it switches now. Only things running off the edges, or a small split
    /// piece: never a switch.
    @Test func tumblerBetweenEdgeObjectsSwitches() {
        let s = KindClassifier.classify(depth: Round6Scene.kitchen(), paperQuad: nil)
        #expect(s.kind == .craft && s.reason == "tall" && s.scores.largestSplit && s.scores.splitSure)
        #expect(s.scores.highAtEdge > 0.02 && s.scores.largestHigh >= KindClassifier.splitSureObject)
        #expect((s.scores.peakHeight ?? 0) >= KindClassifier.splitSureHeight)
        #expect(s.action(current: .flat) == .switchTo(.craft))
        #expect(s.scores.lines.contains { $0.contains("split (sure)") })
        let none = KindClassifier.classify(depth: Round6Scene.kitchen(tumbler: false), paperQuad: nil)
        #expect(none.action(current: .flat) != .switchTo(.craft))
        let small = KindClassifier.classify(depth: Round6Scene.kitchen(size: 0.3), paperQuad: nil)
        #expect(small.scores.largestSplit && !small.scores.splitSure)
        #expect(small.action(current: .flat) != .switchTo(.craft))
    }

    /// (10) The folder of school papers: a glare speck (< 0.1 % of the sheet) and a bag beside it reaching in by a
    /// sliver are no object on the sheet — `tallest` stays low, lifted paper, no question (2069f8d: "top" 25 % →
    /// someRelief, asked). The round-3 review's 10 cm post and 3 cm clay on lifted sheets still count
    /// (`KindRound3Tests`).
    @Test func folderOfPapersIsNotAsked() {
        for (speck, beside) in [(true, true), (true, false), (false, true)] {
            let s = KindClassifier.classify(depth: Round6Scene.folder(speck: speck, beside: beside),
                                            paperQuad: Round6Scene.folderSheet)
            #expect(s.scores.tallest < KindClassifier.paperPeak, "\(speck) \(beside)")
            #expect(s.action(current: .flat) == .keep, "\(speck) \(beside)")
            #expect(s.reason == "liftedPaper" || s.reason == "outlineDisagrees", "\(speck) \(beside)")
        }
    }

    /// (1) cotton-wool drawing, (4) cat, (6) folio, (8) cushion: unchanged.
    @Test func correctCardsStay() {
        let cotton = KindClassifier.classify(depth: Round6Scene.cottonDrawing, paperQuad: Round6Scene.cottonSheet)
        #expect(cotton.reason == "liftedPaper" && cotton.action(current: .flat) == .keep && cotton.scores.high > 0.01)
        let cat = KindClassifier.classify(depth: Round6Scene.cat, paperQuad: Round6Scene.catSheet, outlineTrusted: false)
        #expect(cat.reason == "tall" && cat.action(current: .flat) == .switchTo(.craft))
        let folio = KindClassifier.classify(depth: Round6Scene.folio, paperQuad: Round6Scene.folioSheet, outlineTrusted: false)
        #expect(folio.kind == .flat && folio.reason == "level" && folio.action(current: .flat) == .keep)
        #expect(!KindClassifier.flatRenderSkipsOutline(folio))
        let cushion = KindClassifier.classify(depth: Round6Scene.cushion, paperQuad: nil)
        #expect(cushion.reason == "tall" && cushion.action(current: .flat) == .switchTo(.craft))
    }

    /// (5) hairbrush, (7) globe: the detector's outline was rejected, depth had no verdict, the photo's cues asked —
    /// and the preview was a warped strip (only depth's verdict was looked at). The cues' question on a rejected
    /// outline now keeps the flat preview off it; on an outline that wasn't rejected, or a hand-held drawing's, it
    /// doesn't.
    @Test func cueQuestionOnARejectedOutlineUsesTheWholePhoto() {
        let cards: [(String, String, Double, ForegroundCues)] = [
            ("hairbrush", "noisy ring 80.3%", 0.239,
             ForegroundCues(area: 0.079, fill: 0.30, touchedSides: 0, instances: 1, iouWithQuad: 0.22, centralShare: 0.49)),
            ("globe", "noPlane ring 33.7%", 0.694,
             ForegroundCues(area: 0.201, fill: 0.77, touchedSides: 0, instances: 1, iouWithQuad: 0.27, centralShare: 0.79)),
        ]
        for (name, fallback, area, fg) in cards {
            var scores = KindScores()
            scores.hasDepth = true
            scores.fallback = fallback
            let depth = KindSuggestion.unsure("noPlane", basis: .depth, scores: scores)
            #expect(KindClassifier.outlineRejected(depth.scores) && KindClassifier.needsImageCues(depth), "\(name)")
            #expect(!KindClassifier.flatRenderSkipsOutline(depth), "\(name)")
            let paper = PaperDetection(quad: Round6Scene.outline(area: area), isGuess: false, method: .detector)
            let cues = KindClassifier.imageCues(current: .flat, paper: paper, foreground: fg, scores: depth.scores)
            let final = KindClassifier.combine(depth: depth, cues: cues)
            #expect(final.kind == .craft && final.basis == .imageCues && final.action(current: .flat) == .suggest(.craft),
                    "\(name)")
            #expect(KindClassifier.flatRenderSkipsOutline(final), "\(name)")
            var plain = final
            plain.scores.fallback = ""
            #expect(!KindClassifier.flatRenderSkipsOutline(plain), "\(name)")
        }
        let held = KindClassifier.classify(depth: Round4Scene.handHeld, paperQuad: Round4Scene.handHeldSheet, outlineTrusted: false)
        let asked = KindSuggestion(kind: .craft, confidence: 0.6, basis: .imageCues, reason: "objectOnTable", scores: held.scores)
        #expect(held.scores.outlineOnObject && !KindClassifier.flatRenderSkipsOutline(asked))
    }

    /// (2) The render's sheet on the table top: a paper outline nested in it, sheet-like, scoring — the table itself
    /// and a strip are not; best first.
    @Test func sheetsOnATableTop() {
        let table = Round6Scene.tableSheet
        let aspect = 3.0 / 4.0
        let sheet = PaperCandidate(quad: Round6Scene.drawingOnTable, source: .detector, confidence: 0.7, edgeSupport: 12,
                                   fit: 0.9)
        let itself = PaperCandidate(quad: table, source: .detector, confidence: 0.98, edgeSupport: 20, fit: 0.95)
        let strip = PaperCandidate(quad: S.quad(0.3, 0.5, 0.8, 0.55), source: .detector, confidence: 0.7, edgeSupport: 12,
                                   fit: 0.9)
        let outside = PaperCandidate(quad: S.quad(0.05, 0.02, 0.35, 0.2), source: .document, confidence: 0.9,
                                     edgeSupport: 12)
        let found = PaperCandidateScoring.sheetsOnTable([itself, strip, outside, sheet], table: table, imageAspect: aspect)
        #expect(found.map(\.quad) == [Round6Scene.drawingOnTable])
        #expect(PaperCandidateScoring.sheetsOnTable([itself], table: table, imageAspect: aspect).isEmpty)
    }

    /// (2) The detector run again on the table top alone (`PaperDetector.detectInside`): the floor and the room
    /// around it painted with the table's colour, the white sheet on the grey table is found.
    @Test func detectorFindsTheSheetOnATableTop() throws {
        var img = RGBA8Image(width: 240, height: 180, fill: (70, 62, 55))   // the floor
        let table = Quad(topLeft: .init(x: 0.03, y: 0.15), topRight: .init(x: 0.9, y: 0.12),
                         bottomRight: .init(x: 0.96, y: 0.9), bottomLeft: .init(x: 0.02, y: 0.92))
        for y in 0..<180 {
            for x in 0..<240 where table.containsNormalized(x: (Double(x) + 0.5) / 240, y: (Double(y) + 0.5) / 180) {
                img.set(x, y, (172, 170, 164))
            }
        }
        for y in 70..<130 { for x in 100..<184 { img.set(x, y, (247, 246, 242)) } }   // the sheet, 84 × 60 px
        let r = try #require(PaperDetector.detectInside(table, in: img))
        #expect(abs(r.quad.topLeft.x - 100.0 / 240) < 0.03 && abs(r.quad.topLeft.y - 70.0 / 180) < 0.03)
        #expect(abs(r.quad.bottomRight.x - 184.0 / 240) < 0.03 && abs(r.quad.bottomRight.y - 130.0 / 180) < 0.03)
        #expect(PaperCandidateScoring.contains(table, r.quad) && !r.isGuess)
        // an empty table top: nothing
        var empty = RGBA8Image(width: 240, height: 180, fill: (70, 62, 55))
        for y in 0..<180 {
            for x in 0..<240 where table.containsNormalized(x: (Double(x) + 0.5) / 240, y: (Double(y) + 0.5) / 180) {
                empty.set(x, y, (172, 170, 164))
            }
        }
        #expect(PaperDetector.detectInside(table, in: empty) == nil)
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

/// Frames every 0.125 s, like the camera's ~8 analyses a second: index `i` is at `from + i * 0.125`.
private func feed(_ d: inout CloseFocusDetector, from: Double, frames: Int, position: Float, adjusting: Bool) -> [Bool] {
    (0..<frames).map { d.update(lensPosition: position, adjusting: adjusting, now: from + Double($0) * 0.125) }
}

/// The start-up second (fix/v16-camera: nothing counts in `warmUp`): a lens far off and settled. Returns when it ends.
private func warmedUp(_ d: inout CloseFocusDetector) -> Double {
    let n = Int((CloseFocusDetector.warmUp / 0.125).rounded(.up))
    let r = feed(&d, from: 0, frames: n, position: 0.5, adjusting: false)
    #expect(!r.contains(true))
    return Double(n) * 0.125
}

struct CloseFocusDetectorTests {
    @Test func lensStuckAtItsNearestFocusIsTooClose() {
        var d = CloseFocusDetector()
        let t0 = warmedUp(&d)
        do { let r = d.update(lensPosition: 0, adjusting: true, now: t0); #expect(!r) }
        #expect(!feed(&d, from: t0 + 0.125, frames: 5, position: 0.01, adjusting: false).contains(true))   // …t0 + 0.625
        do { let r = d.update(lensPosition: 0.01, adjusting: false, now: t0 + 0.75); #expect(!r) }
        do { let r = d.update(lensPosition: 0, adjusting: false, now: t0 + 0.875); #expect(r && d.switchesLens) }
        // it stays until the lens has clearly moved off its limit, settled, for a moment
        do { let r = d.update(lensPosition: 0.08, adjusting: false, now: t0 + 1.0); #expect(r) }
        #expect(!feed(&d, from: t0 + 1.125, frames: 3, position: 0.3, adjusting: false).contains(false))  // …t0 + 1.375
        do { let r = d.update(lensPosition: 0.3, adjusting: true, now: t0 + 1.5); #expect(r) }           // focusing again
        #expect(!feed(&d, from: t0 + 1.625, frames: 4, position: 0.3, adjusting: false).contains(false))  // …t0 + 2.0
        do { let r = d.update(lensPosition: 0.35, adjusting: false, now: t0 + 2.125); #expect(r) }       // 0.5 s settled
        do { let r = d.update(lensPosition: 0.35, adjusting: false, now: t0 + 2.25); #expect(!r && !d.switchesLens) }
    }

    @Test func ordinaryFocusingNeverWarns() {
        var d = CloseFocusDetector()
        var t = warmedUp(&d)
        for i in 0..<40 {
            do { let r = d.update(lensPosition: 0.4, adjusting: i % 10 < 3, now: t); #expect(!r) }
            t += 0.125
        }
        // passing the limit for a moment
        do { let r = d.update(lensPosition: 0.02, adjusting: true, now: t); #expect(!r) }
        do { let r = d.update(lensPosition: 0.1, adjusting: false, now: t + 0.125); #expect(!r) }
    }

    /// Hunting near the nearest focus may switch to 0.5×; reset starts afresh.
    @Test func endlessHuntingIsTooClose() {
        var d = CloseFocusDetector()
        let t0 = warmedUp(&d)
        #expect(!feed(&d, from: t0, frames: 20, position: 0.15, adjusting: true).contains(true))   // …t0 + 2.375
        do { let r = d.update(lensPosition: 0.1, adjusting: true, now: t0 + 2.5); #expect(r && d.switchesLens) }
        d.reset()
        #expect(!d.tooClose && !d.switchesLens)
    }

    /// fix/v16-camera review: hunting with the lens well out (a plain white sheet, a dim room at a normal distance) is
    /// 「太近了」 for the hint only — it must not throw depth away. The lens settling at its nearest focus later still may.
    @Test func huntingFarOutOnlyHints() {
        var d = CloseFocusDetector()
        let t0 = warmedUp(&d)
        let hunt = feed(&d, from: t0, frames: 28, position: 0.4, adjusting: true)              // …t0 + 3.375
        #expect(hunt.last == true && !d.switchesLens)
        // a mostly-far hunt that dips near for a frame or two still averages far
        _ = feed(&d, from: t0 + 3.5, frames: 2, position: 0.02, adjusting: true)
        #expect(d.tooClose && !d.switchesLens)
        // the lens then sits at its nearest focus for 0.8 s: now it may switch, and it doesn't flap back while too close
        _ = feed(&d, from: t0 + 3.75, frames: 7, position: 0, adjusting: false)                 // …t0 + 4.5
        #expect(d.tooClose && d.switchesLens)
        _ = feed(&d, from: t0 + 4.625, frames: 2, position: 0.4, adjusting: true)
        #expect(d.tooClose && d.switchesLens)
    }

    /// fix/v16-camera: nothing counts in the first second after a (re)start — the camera just opened, the parent just
    /// tapped 1. A lens at its nearest focus from the very first frame is too close at warmUp + 0.8 s, not at 0.8 s.
    @Test func startUpSecondDoesNotCount() {
        var d = CloseFocusDetector()
        let w = CloseFocusDetector.warmUp
        let pinnedFrames = Int(((w + CloseFocusDetector.pinnedFor) / 0.125).rounded(.up))
        let r = feed(&d, from: 0, frames: pinnedFrames + 1, position: 0, adjusting: true)
        #expect(!r.dropLast().contains(true))
        #expect(r.last == true)
        // hunting from the first frame: too close at warmUp + 2.5 s
        var h = CloseFocusDetector()
        let huntFrames = Int(((w + CloseFocusDetector.huntingFor) / 0.125).rounded(.up))
        let rh = feed(&h, from: 0, frames: huntFrames + 1, position: 0.1, adjusting: true)
        #expect(!rh.dropLast().contains(true) && rh.last == true)
    }

    /// fix/v16-camera review (must fix): back from the background, a call or the lock screen, timers from before the
    /// pause made the first frame look like seconds of hunting and switched the camera at a normal distance.
    @Test func pauseStartsAfresh() {
        // the reviewer's case: focusing for 0–0.5 s, nothing until 30 s, focusing at 30 s → not too close
        var a = CloseFocusDetector()
        _ = feed(&a, from: 0, frames: 5, position: 0.3, adjusting: true)
        do { let r = a.update(lensPosition: 0.3, adjusting: true, now: 30); #expect(!r) }
        // the same after the start-up second, where the timers really run: hunting 1.0–2.0 s, pause, hunting at 30 s
        var b = CloseFocusDetector()
        let t0 = warmedUp(&b)
        #expect(!feed(&b, from: t0, frames: 9, position: 0.15, adjusting: true).contains(true))     // …t0 + 1.0
        do { let r = b.update(lensPosition: 0.15, adjusting: true, now: 30); #expect(!r) }
        // it starts afresh: another start-up second, then 2.5 s of hunting
        #expect(!feed(&b, from: 30.125, frames: 26, position: 0.15, adjusting: true).contains(true)) // …33.25
        do { let r = b.update(lensPosition: 0.15, adjusting: true, now: 33.5); #expect(r) }
        // the lens at its nearest focus before and after the pause
        var c = CloseFocusDetector()
        let s0 = warmedUp(&c)
        #expect(!feed(&c, from: s0, frames: 5, position: 0, adjusting: false).contains(true))       // …s0 + 0.5
        do { let r = c.update(lensPosition: 0, adjusting: false, now: 30); #expect(!r) }
        #expect(!feed(&c, from: 30.125, frames: 14, position: 0, adjusting: false).contains(true))   // …31.75
        do { let r = c.update(lensPosition: 0, adjusting: false, now: 31.875); #expect(r) }
        // a 「太近了」 from before the pause doesn't survive it either
        var e = CloseFocusDetector()
        let u0 = warmedUp(&e)
        _ = feed(&e, from: u0, frames: 8, position: 0, adjusting: false)
        #expect(e.tooClose)
        do { let r = e.update(lensPosition: 0, adjusting: false, now: u0 + 20); #expect(!r && !e.switchesLens) }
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
