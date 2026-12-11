import CoreGraphics
import Foundation
import Testing
@testable import FridgeMuseum

/// 1.2.2: combining Vision's document / rectangle outlines with the prototype detector (pure scoring with synthetic
/// quads; Vision itself is only exercised where it may return nothing, like the AutoOrientation text tests).
struct PaperCandidateScoringTests {
    /// 4:3 photo, A4 landscape sheet: 0.5 × 0.47 of the frame (2/3 : 0.47 in real proportions ≈ √2).
    let aspect = 4.0 / 3.0
    let a4 = Quad(topLeft: .init(x: 0.25, y: 0.2), topRight: .init(x: 0.75, y: 0.2),
                  bottomRight: .init(x: 0.75, y: 0.67), bottomLeft: .init(x: 0.25, y: 0.67))

    func shifted(_ q: Quad, _ dx: Double, _ dy: Double) -> Quad {
        Quad(topLeft: .init(x: q.topLeft.x + dx, y: q.topLeft.y + dy), topRight: .init(x: q.topRight.x + dx, y: q.topRight.y + dy),
             bottomRight: .init(x: q.bottomRight.x + dx, y: q.bottomRight.y + dy),
             bottomLeft: .init(x: q.bottomLeft.x + dx, y: q.bottomLeft.y + dy))
    }

    @Test func aspectPrefersRealSheets() {
        #expect(abs(PaperCandidateScoring.sheetAspect(a4, imageAspect: aspect) - 2.0.squareRoot()) < 0.03)
        #expect(PaperCandidateScoring.aspectScore(2.0.squareRoot()) > 0.99)
        #expect(PaperCandidateScoring.aspectScore(1.294) > 0.99)          // Letter
        #expect(PaperCandidateScoring.aspectScore(1) > 0.99)              // origami square
        #expect(PaperCandidateScoring.aspectScore(1.8) < 0.65)
        #expect(PaperCandidateScoring.aspectScore(3) == 0.3)
    }

    @Test func shapeRejectsBadQuads() {
        let bowtie = Quad(topLeft: a4.topLeft, topRight: a4.bottomRight, bottomRight: a4.topRight, bottomLeft: a4.bottomLeft)
        #expect(PaperCandidateScoring.shapeScore(bowtie, imageAspect: aspect) == 0)
        #expect(PaperCandidateScoring.shapeScore(.inset(0.45), imageAspect: aspect) < 0.01)      // 1 % of the frame
        #expect(PaperCandidateScoring.shapeScore(.full, imageAspect: aspect) < 0.5)              // the whole frame
        #expect(PaperCandidateScoring.shapeScore(a4, imageAspect: aspect) > 0.95)
    }

    @Test func edgeGateIsMonotone() {
        #expect(PaperCandidateScoring.edgeGate(0) == 0.2)
        #expect(PaperCandidateScoring.edgeGate(-1) == 0.3)
        #expect(PaperCandidateScoring.edgeGate(7) == 1)
        #expect(PaperCandidateScoring.edgeGate(3) < PaperCandidateScoring.edgeGate(5))
    }

    /// The owner's case: Vision sees the sheet on white marble in dim light, but the edge under it is faint (4.5;
    /// 1.2.1 required ≥ 5 and fell back to the whole photo).
    @Test func confidentVisionOutlineWithFaintEdgeWins() throws {
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.85, edgeSupport: 4.5)
        let pick = try #require(PaperCandidateScoring.pick([doc], imageAspect: aspect))
        #expect(pick.isConfident)
        #expect(pick.quad == a4)
        #expect(pick.source == .document)
    }

    /// A Vision outline on a featureless surface (no edge at all) is only a suggestion.
    @Test func visionOutlineWithoutAnyEdgeIsOnlyASuggestion() throws {
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.9, edgeSupport: 0.5)
        let pick = try #require(PaperCandidateScoring.pick([doc], imageAspect: aspect))
        #expect(!pick.isConfident)
        #expect(pick.quad == a4)
    }

    @Test func detectorAloneKeepsItsOldAcceptance() throws {
        let det = PaperCandidate(quad: a4, source: .detector, confidence: 0.4, edgeSupport: 3, fit: 0.9)
        #expect(PaperCandidateScoring.pick([det], imageAspect: aspect)?.isConfident == true)
        let weak = PaperCandidate(quad: a4, source: .detector, confidence: 0.15, edgeSupport: 3, fit: 0.9)
        #expect(PaperCandidateScoring.pick([weak], imageAspect: aspect)?.isConfident != true)
    }

    /// Two weak, agreeing sources add up; the corners come from the one with the stronger edges (the snapped one).
    @Test func agreeingWeakCandidatesCombineAndTakeTheSharperCorners() throws {
        let nudged = shifted(a4, 0.012, -0.008)
        // alone: 0.24 and 0.13 (< 0.3); together 0.34
        let doc = PaperCandidate(quad: nudged, source: .document, confidence: 0.4, edgeSupport: 5)
        let det = PaperCandidate(quad: a4, source: .detector, confidence: 0.1, edgeSupport: 6.5, fit: 0.9)
        #expect(PaperCandidateScoring.pick([doc], imageAspect: aspect)?.isConfident != true)
        #expect(PaperCandidateScoring.pick([det], imageAspect: aspect)?.isConfident != true)
        let pick = try #require(PaperCandidateScoring.pick([doc, det], imageAspect: aspect))
        #expect(pick.isConfident)
        #expect(pick.quad == a4)
        #expect(pick.agreeing == [.document, .detector])
    }

    @Test func disagreeingCandidatesHighestScoreWins() throws {
        let plate = Quad(topLeft: .init(x: 0.05, y: 0.05), topRight: .init(x: 0.3, y: 0.05),
                         bottomRight: .init(x: 0.3, y: 0.38), bottomLeft: .init(x: 0.05, y: 0.38))
        let rect = PaperCandidate(quad: plate, source: .rectangles, confidence: 1, edgeSupport: 30)
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.8, edgeSupport: 8)
        let pick = try #require(PaperCandidateScoring.pick([rect, doc], imageAspect: aspect))
        #expect(pick.quad == a4)
        #expect(pick.agreeing == [.document])
    }

    /// Rectangles alone need an edge clearly above marble-vein noise.
    @Test func rectangleAloneNeedsARealEdge() throws {
        let veins = PaperCandidate(quad: a4, source: .rectangles, confidence: 1, edgeSupport: 4.5)
        #expect(PaperCandidateScoring.pick([veins], imageAspect: aspect)?.isConfident != true)
        // a strong edge alone is still only a suggestion (a placemat, tray or book has one too)
        let sheet = PaperCandidate(quad: a4, source: .rectangles, confidence: 1, edgeSupport: 12)
        let alone = try #require(PaperCandidateScoring.pick([sheet], imageAspect: aspect))
        #expect(!alone.isConfident)
        // with an agreeing document it counts
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.4, edgeSupport: 5)
        #expect(PaperCandidateScoring.pick([sheet, doc], imageAspect: aspect)?.isConfident == true)
    }

    /// 1.2.1 passed a Vision document at 0.5 confidence with edge contrast 5; so does 1.2.2.
    @Test func documentAtOldThresholdStillPasses() throws {
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.5, edgeSupport: 5)
        #expect(PaperCandidateScoring.pick([doc], imageAspect: aspect)?.isConfident == true)
    }

    /// Paper filling the frame (or a white table caught whole): not a confident crop unless all four edges are clear
    /// (tight framing with a real edge, which 1.2.1 cropped too).
    @Test func nearlyFullFrameNeedsClearEdges() {
        let detectorGuess = PaperCandidate(quad: .inset(0.003), source: .detector, confidence: 0.3, edgeSupport: -1, fit: 0.97)
        let weakDocument = PaperCandidate(quad: .inset(0.01), source: .document, confidence: 1, edgeSupport: 5)
        let threeSides = PaperCandidate(quad: .inset(0.01), source: .document, confidence: 1, edgeSupport: 10, edgeSides: 3)
        let clearDocument = PaperCandidate(quad: .inset(0.01), source: .document, confidence: 1, edgeSupport: 10)
        #expect(PaperCandidateScoring.pick([detectorGuess], imageAspect: aspect)?.isConfident != true)
        #expect(PaperCandidateScoring.pick([weakDocument], imageAspect: aspect)?.isConfident != true)
        #expect(PaperCandidateScoring.pick([threeSides], imageAspect: aspect)?.isConfident != true)
        #expect(PaperCandidateScoring.pick([detectorGuess, weakDocument], imageAspect: aspect)?.isConfident != true)
        #expect(PaperCandidateScoring.pick([clearDocument], imageAspect: aspect)?.isConfident == true)
    }

    /// A big rectangle (placemat / tray) around a medium detector outline: the sheet wins.
    @Test func innerSheetBeatsOuterRectangle() throws {
        let mat = PaperCandidate(quad: .inset(0.1), source: .rectangles, confidence: 1, edgeSupport: 30)
        let det = PaperCandidate(quad: a4, source: .detector, confidence: 0.5, edgeSupport: 8, fit: 0.9)
        let pick = try #require(PaperCandidateScoring.pick([mat, det], imageAspect: aspect))
        #expect(pick.quad == a4 && pick.isConfident)
    }

    /// A tray that Vision calls a document (moderate edge), with the detector's sheet inside it: the inner sheet wins.
    /// With a clear document edge (≥ 8) the document is trusted, as in 1.2.1.
    @Test func innerSheetVersusOuterDocument() throws {
        let tray = PaperCandidate(quad: .inset(0.08), source: .document, confidence: 0.9, edgeSupport: 6)
        let det = PaperCandidate(quad: a4, source: .detector, confidence: 0.45, edgeSupport: 8, fit: 0.9)
        let pick = try #require(PaperCandidateScoring.pick([tray, det], imageAspect: aspect))
        #expect(pick.quad == a4 && pick.isConfident)
        let clearTray = PaperCandidate(quad: .inset(0.08), source: .document, confidence: 0.9, edgeSupport: 30)
        let kept = try #require(PaperCandidateScoring.pick([clearTray, det], imageAspect: aspect))
        #expect(kept.quad == .inset(0.08))
        #expect(PaperCandidateScoring.contains(.inset(0.08), a4))
        #expect(!PaperCandidateScoring.contains(a4, .inset(0.08)))
    }

    /// A confident document (the 1.2.1 0.5 / edge-5 case) is not traded for a weak guess inside it.
    @Test func confidentOuterIsNotTradedForAWeakInnerGuess() throws {
        let doc = PaperCandidate(quad: a4, source: .document, confidence: 0.5, edgeSupport: 5)
        let inner = Quad(topLeft: .init(x: 0.35, y: 0.3), topRight: .init(x: 0.65, y: 0.3),
                         bottomRight: .init(x: 0.65, y: 0.57), bottomLeft: .init(x: 0.35, y: 0.57))
        let guess = PaperCandidate(quad: inner, source: .detector, confidence: 0.3, edgeSupport: 3, fit: 0.8)
        let pick = try #require(PaperCandidateScoring.pick([doc, guess], imageAspect: aspect))
        #expect(pick.quad == a4)
        #expect(pick.isConfident)
    }

    /// A detector guess with no evidence of its own agreeing with a lone rectangle doesn't lift the rectangle cap.
    @Test func zeroEvidenceAgreementDoesNotCount() {
        let mat = PaperCandidate(quad: a4, source: .rectangles, confidence: 1, edgeSupport: 12)
        let guess = PaperCandidate(quad: a4, source: .detector, confidence: 0.15, edgeSupport: 3, fit: 0.9)
        #expect(PaperCandidateScoring.pick([mat, guess], imageAspect: aspect)?.isConfident != true)
    }

    // MARK: Drawn frame vs tray (ring check on a synthetic image)

    /// Brown table, white sheet (60…300 × 40…230 of 360 × 270) with a black frame drawn 25 px inside its edge.
    /// `margin`: colour of the sheet outside the frame (shaded margin); `interior`: fill inside the frame (nil = white
    /// paper with a blue scribble).
    func sheetWithDrawnFrame(margin: (UInt8, UInt8, UInt8) = (245, 243, 238),
                             interior: (UInt8, UInt8, UInt8)? = nil) -> RGBA8Image {
        var img = RGBA8Image(width: 360, height: 270, fill: (120, 85, 55))
        for y in 40..<230 { for x in 60..<300 { img.set(x, y, margin) } }
        for y in 64..<206 { for x in 84..<276 { img.set(x, y, interior ?? (245, 243, 238)) } }
        for y in 64..<206 {
            for x in 84..<276 where x < 86 || x >= 274 || y < 66 || y >= 204 { img.set(x, y, (20, 20, 20)) }
        }
        if interior == nil { for y in 120..<130 { for x in 130..<230 { img.set(x, y, (40, 80, 200)) } } }
        return img
    }

    /// Dark tray (40…320 × 25…245) with a white sheet (100…260 × 70…200) on it, light table around.
    func sheetOnTray() -> RGBA8Image {
        var img = RGBA8Image(width: 360, height: 270, fill: (190, 185, 175))
        for y in 25..<245 { for x in 40..<320 { img.set(x, y, (80, 70, 60)) } }
        for y in 70..<200 { for x in 100..<260 { img.set(x, y, (245, 243, 238)) } }
        return img
    }

    func px(_ x0: Double, _ y0: Double, _ x1: Double, _ y1: Double) -> Quad {
        Quad(topLeft: .init(x: x0 / 360, y: y0 / 270), topRight: .init(x: x1 / 360, y: y0 / 270),
             bottomRight: .init(x: x1 / 360, y: y1 / 270), bottomLeft: .init(x: x0 / 360, y: y1 / 270))
    }

    @Test func ringCheckTellsDrawnFrameFromTray() {
        let sheet = px(60, 40, 300, 230), frame = px(85, 65, 275, 205)
        #expect(!PaperDetector.ringLooksLikeTray(outer: sheet, inner: frame, in: sheetWithDrawnFrame()))
        // shaded margin (about 0.9× as bright) is still the sheet
        #expect(!PaperDetector.ringLooksLikeTray(outer: sheet, inner: frame, in: sheetWithDrawnFrame(margin: (221, 219, 214))))
        // fully painted interior: the white margin is still paper
        #expect(!PaperDetector.ringLooksLikeTray(outer: sheet, inner: frame, in: sheetWithDrawnFrame(interior: (40, 80, 200))))
        #expect(PaperDetector.ringLooksLikeTray(outer: px(40, 25, 320, 245), inner: px(100, 70, 260, 200), in: sheetOnTray()))
    }

    /// The detector traces the drawn frame; the document has the sheet: the sheet stays.
    @Test func drawnFrameDoesNotBeatTheSheet() throws {
        let img = sheetWithDrawnFrame()
        let imageAspect = 360.0 / 270.0
        let sheet = px(60, 40, 300, 230), frame = px(85, 65, 275, 205)
        let doc = PaperCandidate(quad: sheet, source: .document, confidence: 0.9, edgeSupport: 7.5)
        let det = PaperCandidate(quad: frame, source: .detector, confidence: 0.45, edgeSupport: 40, fit: 0.9)
        let picked = PaperCandidateScoring.pick([doc, det], imageAspect: imageAspect, innerIsOnATray: { outer, inner in
            PaperDetector.ringLooksLikeTray(outer: outer, inner: inner, in: img)
        })
        let pick = try #require(picked)
        #expect(pick.quad == sheet)
        // without the ring check the inner frame would have won
        #expect(PaperCandidateScoring.pick([doc, det], imageAspect: imageAspect)?.quad == frame)
    }

    @Test func agreementUsesTheLongEdge() {
        #expect(PaperCandidateScoring.agree(a4, shifted(a4, 0.03, 0), imageAspect: aspect))
        #expect(!PaperCandidateScoring.agree(a4, shifted(a4, 0.06, 0), imageAspect: aspect))
        // portrait photo: y spans the long edge
        #expect(PaperCandidateScoring.agree(a4, shifted(a4, 0, 0.03), imageAspect: 0.75))
        #expect(!PaperCandidateScoring.agree(a4, shifted(a4, 0, 0.06), imageAspect: 0.75))
    }

    @Test func nothingUsableGivesNil() {
        #expect(PaperCandidateScoring.pick([], imageAspect: aspect) == nil)
        let tiny = PaperCandidate(quad: .inset(0.47), source: .document, confidence: 1, edgeSupport: 30)
        #expect(PaperCandidateScoring.pick([tiny], imageAspect: aspect) == nil)
    }

    @Test func cropStartsAtSuggestionElseInset() {
        #expect(PaperCandidateScoring.startingCorners(suggestion: nil) == .inset(0.12))
        #expect(PaperCandidateScoring.startingCorners(suggestion: a4) == a4)
        #expect(PaperCandidateScoring.startingCorners(suggestion: .inset(0.4)) == .inset(0.12))   // too small
        #expect(PaperCandidateScoring.startingCorners(suggestion: .full) == .inset(0.12))         // the whole photo
    }

    // MARK: Measured on a synthetic white-on-white image (no Vision)

    /// Light warm "marble" with thin grey veins, a sheet only 3 levels brighter and without veins (dim, no shadow).
    func marbleWithSheet() -> RGBA8Image {
        var img = RGBA8Image(width: 360, height: 270, fill: (205, 200, 192))
        for y in 0..<270 {
            for x in 0..<360 {
                let onSheet = x >= 90 && x < 270 && y >= 72 && y < 199
                if onSheet {
                    img.set(x, y, (208, 203, 195))
                } else if (x + Int(Double(y) * 0.6)) % 37 < 3 {
                    img.set(x, y, (183, 179, 174))
                }
            }
        }
        return img
    }

    @Test func faintSheetEdgeBeatsMarbleVeins() throws {
        let img = marbleWithSheet()
        let planes = PaperDetector.Planes(img)
        let truth = Quad(topLeft: .init(x: 90.0 / 360, y: 72.0 / 270), topRight: .init(x: 270.0 / 360, y: 72.0 / 270),
                         bottomRight: .init(x: 270.0 / 360, y: 199.0 / 270), bottomLeft: .init(x: 90.0 / 360, y: 199.0 / 270))
        let onSheet = PaperDetector.edgeContrast(truth, planes: planes)
        let c = SIMD2(0.5, 135.5 / 270)
        let grown = Quad(topLeft: .init(x: c.x + (truth.topLeft.x - c.x) * 1.12, y: c.y + (truth.topLeft.y - c.y) * 1.12),
                         topRight: .init(x: c.x + (truth.topRight.x - c.x) * 1.12, y: c.y + (truth.topRight.y - c.y) * 1.12),
                         bottomRight: .init(x: c.x + (truth.bottomRight.x - c.x) * 1.12, y: c.y + (truth.bottomRight.y - c.y) * 1.12),
                         bottomLeft: .init(x: c.x + (truth.bottomLeft.x - c.x) * 1.12, y: c.y + (truth.bottomLeft.y - c.y) * 1.12))
        let onMarble = PaperDetector.edgeContrast(grown, planes: planes)
        #expect(onSheet > 4, "sheet edge \(onSheet)")
        #expect(onMarble < onSheet / 2, "marble \(onMarble) vs sheet \(onSheet)")

        let imageAspect = 360.0 / 270.0
        let right = PaperCandidate(quad: truth, source: .document, confidence: 0.7, edgeSupport: onSheet)
        let wrong = PaperCandidate(quad: grown, source: .document, confidence: 0.7, edgeSupport: onMarble)
        #expect(PaperCandidateScoring.pick([right], imageAspect: imageAspect)?.isConfident == true)
        #expect(PaperCandidateScoring.pick([wrong], imageAspect: imageAspect)?.isConfident != true)
        // refine keeps (or snaps back to) the true outline
        // a sheet running off a frame corner: 2 sides measured (still known); only 1 side: unknown
        let corner = Quad(topLeft: .init(x: 0, y: 0), topRight: .init(x: 0.5, y: 0),
                          bottomRight: .init(x: 0.5, y: 0.5), bottomLeft: .init(x: 0, y: 0.5))
        let cornerEdge = PaperDetector.edgeMeasure(corner, planes: planes)
        #expect(cornerEdge.sides == 2 && cornerEdge.contrast >= 0)
        let half = Quad(topLeft: .init(x: 0, y: 0), topRight: .init(x: 0.5, y: 0),
                        bottomRight: .init(x: 0.5, y: 1), bottomLeft: .init(x: 0, y: 1))
        #expect(PaperDetector.edgeContrast(half, planes: planes) == -1)
        let refined = PaperDetector.refine(truth, planes: planes)
        #expect(PaperCandidateScoring.agree(refined.quad, truth, imageAspect: imageAspect, tolerance: 0.015))
    }

    /// A guess rejected for a (nearly) whole-frame mask never becomes a candidate, even though the 0.994 shrink can
    /// bring its outline just under 95 %.
    @Test func wholeFrameGuessOffersNoCandidate() {
        let white = PaperDetector.detectFull(RGBA8Image(width: 240, height: 180, fill: (246, 244, 240)))
        #expect(white.isGuess)
        #expect(!white.offersCandidate)
        let shrunk = PaperDetector.Result(quad: .full, isGuess: true, score: 0.7, candidate: .inset(0.0013), fit: 0.99,
                                          areaFraction: 0.955)
        #expect(!shrunk.offersCandidate)
    }

    @Test func detectorExposesItsBestOutline() {
        var img = RGBA8Image(width: 240, height: 180, fill: (120, 80, 50))
        for y in 40..<140 { for x in 50..<190 { img.set(x, y, (240, 238, 232)) } }
        let r = PaperDetector.detectFull(img)
        #expect(!r.isGuess)
        #expect(r.candidate == r.quad)
        #expect(r.fit > 0.8)
        let empty = PaperDetector.detectFull(RGBA8Image(width: 200, height: 150, fill: (120, 80, 50)))
        #expect(empty.isGuess && empty.quad == .full)
    }
}

struct LivePaperPickerTests {
    let aspect = 4.0 / 3.0
    let sheet = Quad(topLeft: .init(x: 0.25, y: 0.2), topRight: .init(x: 0.75, y: 0.2),
                     bottomRight: .init(x: 0.75, y: 0.67), bottomLeft: .init(x: 0.25, y: 0.67))
    var nudged: Quad {
        Quad(topLeft: .init(x: 0.26, y: 0.21), topRight: .init(x: 0.76, y: 0.2),
             bottomRight: .init(x: 0.75, y: 0.68), bottomLeft: .init(x: 0.25, y: 0.66))
    }

    @Test func confidentDocumentAlone() {
        #expect(LivePaperPicker.pick(document: (sheet, 0.7), rectangles: [], previousRectangle: nil, imageAspect: aspect) == sheet)
    }

    @Test func weakDocumentNeedsAnAgreeingRectangle() {
        #expect(LivePaperPicker.pick(document: (nudged, 0.4), rectangles: [], previousRectangle: nil, imageAspect: aspect) == nil)
        #expect(LivePaperPicker.pick(document: (nudged, 0.4), rectangles: [(sheet, 0.6)], previousRectangle: nil,
                                     imageAspect: aspect) == sheet)
    }

    @Test func rectangleAloneMustRepeat() {
        #expect(LivePaperPicker.pick(document: nil, rectangles: [(sheet, 0.9)], previousRectangle: nil, imageAspect: aspect) == nil)
        #expect(LivePaperPicker.pick(document: nil, rectangles: [(sheet, 0.9)], previousRectangle: nudged,
                                     imageAspect: aspect) == sheet)
        #expect(LivePaperPicker.pick(document: nil, rectangles: [(sheet, 0.5)], previousRectangle: nudged,
                                     imageAspect: aspect) == nil)       // not confident enough alone
    }

    @Test func stripsAreNotSheets() {
        let strip = Quad(topLeft: .init(x: 0.05, y: 0.4), topRight: .init(x: 0.95, y: 0.4),
                         bottomRight: .init(x: 0.95, y: 0.62), bottomLeft: .init(x: 0.05, y: 0.62))
        #expect(LivePaperPicker.pick(document: nil, rectangles: [(strip, 1)], previousRectangle: strip, imageAspect: aspect) == nil)
    }

    @Test func rectanglesOnlyWhenUnsureAndThrottled() {
        #expect(!LivePaperPicker.wantsRectangles(documentConfidence: 0.7, now: 10, lastRectangles: 0))
        #expect(LivePaperPicker.wantsRectangles(documentConfidence: nil, now: 10, lastRectangles: 0))
        #expect(LivePaperPicker.wantsRectangles(documentConfidence: 0.4, now: 10, lastRectangles: 9.6))
        #expect(!LivePaperPicker.wantsRectangles(documentConfidence: nil, now: 10, lastRectangles: 9.8))
    }
}

struct LowLightTests {
    @Test func brightnessFromExifOrExposure() throws {
        #expect(LowLightClassifier.brightness(LowLightSample(brightnessValue: 2.5)) == 2.5)
        // ISO 1000, 1/30 s: a dim restaurant
        let est = try #require(LowLightClassifier.brightness(LowLightSample(iso: 1000, exposureSeconds: 1.0 / 30)))
        #expect(est < -1.5 && est > -2.5)
        // ISO 100, 1/60 s: a bright room
        #expect((LowLightClassifier.brightness(LowLightSample(iso: 100, exposureSeconds: 1.0 / 60)) ?? -99) > 1.5)
        #expect(LowLightClassifier.brightness(LowLightSample()) == nil)
    }

    @Test func verdicts() {
        #expect(LowLightClassifier.verdict(LowLightSample(brightnessValue: -1)) == true)
        #expect(LowLightClassifier.verdict(LowLightSample(brightnessValue: 3)) == false)
        #expect(LowLightClassifier.verdict(LowLightSample(brightnessValue: 0.5)) == nil)      // in between: keep
        #expect(LowLightClassifier.verdict(LowLightSample(brightnessValue: 3, meanLuma: 30)) == true)
        #expect(LowLightClassifier.verdict(LowLightSample(brightnessValue: 3, isoRatio: 0.9)) == true)
        #expect(LowLightClassifier.verdict(LowLightSample()) == nil)
    }

    @Test func holdsBeforeFlippingWithHysteresis() {
        var c = LowLightClassifier()
        let dark = LowLightSample(brightnessValue: -1), mid = LowLightSample(brightnessValue: 0.5)
        let bright = LowLightSample(brightnessValue: 2)
        let r1 = c.update(dark, now: 0)
        #expect(!r1)
        let r2 = c.update(dark, now: 0.5)
        #expect(!r2)
        let r3 = c.update(dark, now: 1.1)
        #expect(r3)          // held ≥ 1 s
        let r4 = c.update(mid, now: 2)
        #expect(r4)             // in between: stays dim
        let r5 = c.update(bright, now: 3)
        #expect(r5)
        let r6 = c.update(bright, now: 4)
        #expect(r6)          // 1.0 s < 1.5 s
        let r7 = c.update(bright, now: 4.6)
        #expect(!r7)
        // a single dark frame doesn't flip it back
        let r8 = c.update(dark, now: 5)
        #expect(!r8)
        let r9 = c.update(bright, now: 5.2)
        #expect(!r9)
        let r10 = c.update(dark, now: 6.0)
        #expect(!r10)
        c.reset()
        #expect(!c.isDim)
    }
}

struct TorchStateTests {
    @Test func userTogglesAndDeviceRefusal() {
        var t = TorchState()
        let r11 = t.toggle(available: true, now: 0)
        #expect(r11)
        t.applied(false, now: 0.1)                 // overheated: the device said no
        #expect(!t.wanted)
        let r12 = t.toggle(available: true, now: 1)
        #expect(r12)
        let r13 = t.toggle(available: true, now: 2)
        #expect(!r13)
        let r14 = t.toggle(available: false, now: 3)
        #expect(!r14)
    }

    @Test func systemTurningItOffIsAcceptedAfterSettling() {
        var t = TorchState()
        _ = t.toggle(available: true, now: 0)
        t.applied(true, now: 0.05)
        let r15 = t.deviceReported(active: false, available: true, now: 0.5)
        #expect(!r15)   // hardware lag right after the change
        #expect(t.wanted)
        let r16 = t.deviceReported(active: true, available: true, now: 2)
        #expect(!r16)
        let r17 = t.deviceReported(active: true, available: false, now: 3)
        #expect(r17)      // thermal: torch unavailable
        #expect(!t.wanted)
        let r18 = t.deviceReported(active: false, available: false, now: 5)
        #expect(!r18)    // already off: nothing to do
    }

    @Test func leavingTurnsItOff() {
        var t = TorchState()
        let r19 = t.leave(now: 0)
        #expect(!r19)
        _ = t.toggle(available: true, now: 1)
        let r20 = t.leave(now: 2)
        #expect(r20)
        #expect(!t.wanted)
    }
}

/// Vision on a synthetic photo: runs where Vision works; returns early where it gives nothing (some Simulators).
struct PaperVisionSmokeTests {
    @Test func visionCandidatesFindAPlainSheet() throws {
        let w = 1200, h = 900
        let ctx = try #require(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.42, green: 0.3, blue: 0.2, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 1))
        ctx.fill(CGRect(x: 300, y: 238, width: 600, height: 424))
        let image = try #require(ctx.makeImage())
        let found = VisionPaths.paperCandidates(cgImage: image)
        guard !found.isEmpty else { return }
        let truth = Quad(topLeft: .init(x: 0.25, y: 238.0 / 900), topRight: .init(x: 0.75, y: 238.0 / 900),
                         bottomRight: .init(x: 0.75, y: 662.0 / 900), bottomLeft: .init(x: 0.25, y: 662.0 / 900))
        let best = found.map { PaperCandidateScoring.cornerDistance($0.quad, truth, imageAspect: 4.0 / 3.0) }.min() ?? 1
        #expect(best < 0.05, "\(found)")
        #expect(found.allSatisfy { $0.confidence >= 0.3 && $0.confidence <= 1 })
    }

    /// An all-white frame (a sheet filling the photo): the whole photo, marked as not found, as in 1.2.1.
    @Test func allWhiteFrameIsAGuess() async throws {
        let ctx = try #require(CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.97, green: 0.96, blue: 0.94, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        let image = try #require(ctx.makeImage())
        let data = try #require(ImageEncoding.jpegData(image, quality: 0.9))
        let det = await ImageProcessor().detectPaper(id: UUID(), originalData: data)
        #expect(det.isGuess)
        #expect(det.quad == .full)
    }
}

/// 1.2.2 still-photo decision: whatever 1.2.1 cropped is cropped identically; the new scoring only rescues photos
/// 1.2.1 left whole.
struct PaperDecisionTests {
    let aspect = 4.0 / 3.0
    let a4 = Quad(topLeft: .init(x: 0.25, y: 0.2), topRight: .init(x: 0.75, y: 0.2),
                  bottomRight: .init(x: 0.75, y: 0.67), bottomLeft: .init(x: 0.25, y: 0.67))
    /// A slightly different outline (what refine might snap to).
    var a4Snapped: Quad {
        Quad(topLeft: .init(x: 0.252, y: 0.201), topRight: .init(x: 0.748, y: 0.2),
             bottomRight: .init(x: 0.75, y: 0.668), bottomLeft: .init(x: 0.251, y: 0.67))
    }
    let tray = Quad.inset(0.08)

    /// What refine might snap an outline to (a little different from Vision's).
    func snapped(_ q: Quad) -> Quad {
        Quad(topLeft: .init(x: q.topLeft.x + 0.004, y: q.topLeft.y + 0.002),
             topRight: .init(x: q.topRight.x - 0.003, y: q.topRight.y + 0.001),
             bottomRight: .init(x: q.bottomRight.x - 0.002, y: q.bottomRight.y - 0.003),
             bottomLeft: .init(x: q.bottomLeft.x + 0.001, y: q.bottomLeft.y - 0.002))
    }
    /// 2 : 1, not a known sheet.
    let offRatio = Quad(topLeft: .init(x: 0.1, y: 0.3), topRight: .init(x: 0.85, y: 0.3),
                        bottomRight: .init(x: 0.85, y: 0.675), bottomLeft: .init(x: 0.1, y: 0.675))

    func detector(_ quad: Quad?, score: Double, guess: Bool) -> PaperDetector.Result {
        PaperDetector.Result(quad: guess ? .full : (quad ?? .full), isGuess: guess, score: score, candidate: quad,
                             fit: 0.9, areaFraction: quad?.area ?? 0)
    }

    /// 1.2.1's ImageProcessor.detectPaperSync decision, copied here so `PaperDecision.legacy` can't drift.
    func old121(visionQuad: Quad?, refined: Quad, contrast: Double, det: PaperDetector.Result) -> PaperDetection {
        let none = PaperDetection(quad: .full, isGuess: true, method: .none)
        if visionQuad != nil {
            if contrast < 5 || (contrast < 8 && !det.isGuess && det.score > 0.6) {
                return det.isGuess ? none : PaperDetection(quad: det.quad, isGuess: false, method: .detector)
            }
            return PaperDetection(quad: refined, isGuess: false, method: .vision)
        } else if det.isGuess {
            return none
        }
        return PaperDetection(quad: det.quad, isGuess: false, method: .detector)
    }

    /// The candidates detectPaperSync would build from the same inputs.
    func candidates(_ doc: PaperDecision.VisionDocument?, sides: Int, det: PaperDetector.Result) -> [PaperCandidate] {
        var out: [PaperCandidate] = []
        if let d = doc {
            out.append(PaperCandidate(quad: d.refined, source: .document, confidence: d.confidence,
                                      edgeSupport: PaperDetector.knownContrast(d.rawContrast, sides: sides), edgeSides: sides))
        }
        if det.offersCandidate, let q = det.candidate {
            out.append(PaperCandidate(quad: q, source: .detector, confidence: det.score, edgeSupport: 6, fit: det.fit))
        }
        return out
    }

    @Test func parityWith121WheneverItCropped() {
        var checked = 0
        let docQuads: [Quad] = [a4, offRatio, .inset(0.01), .inset(0.35), tray]
        let dets = [detector(nil, score: 0, guess: true), detector(a4, score: 0.2, guess: true),
                    detector(a4, score: 0.5, guess: false), detector(tray, score: 0.7, guess: false),
                    detector(tray, score: 0.9, guess: false), detector(.inset(0.002), score: 0.8, guess: true)]
        for quad in docQuads {
            for conf in [0.3, 0.45, 0.5, 0.55, 0.7, 0.95] {
                for contrast in [-1.0, 2, 4, 4.99, 5, 6, 7.99, 8, 12, 30] {
                    for sides in [1, 2, 4] {
                        for (det, refined) in dets.flatMap({ d in [(d, quad), (d, snapped(quad))] }) {
                            let doc = PaperDecision.VisionDocument(original: quad, confidence: conf, refined: refined,
                                                                   rawContrast: contrast)
                            let usedByOld = conf >= 0.5 && quad.isPlausible
                            let old = old121(visionQuad: usedByOld ? quad : nil, refined: refined, contrast: contrast, det: det)
                            #expect(PaperDecision.legacy(document: doc, detector: det) == (old.isGuess ? nil : old))
                            let new = PaperDecision.decide(document: doc, detector: det,
                                                           candidates: candidates(doc, sides: sides, det: det),
                                                           imageAspect: aspect)
                            if !old.isGuess {
                                #expect(new == old, "conf \(conf) contrast \(contrast) sides \(sides) det \(det.score)")
                                checked += 1
                            }
                        }
                    }
                }
            }
        }
        // no Vision document at all
        for det in dets {
            let old = old121(visionQuad: nil, refined: .full, contrast: 0, det: det)
            let new = PaperDecision.decide(document: nil, detector: det, candidates: candidates(nil, sides: 4, det: det),
                                           imageAspect: aspect)
            if !old.isGuess { #expect(new == old) }
        }
        #expect(checked > 100)
    }

    func decide(conf: Double, contrast: Double, quad: Quad, refined: Quad? = nil, sides: Int = 4,
                det: PaperDetector.Result) -> PaperDetection {
        let doc = PaperDecision.VisionDocument(original: quad, confidence: conf, refined: refined ?? quad, rawContrast: contrast)
        return PaperDecision.decide(document: doc, detector: det, candidates: candidates(doc, sides: sides, det: det),
                                    imageAspect: aspect)
    }

    /// A clear document inside a confident tray outline (white or dark tray): the sheet, with its refined corners.
    @Test func clearDocumentInsideTrayCropsTheSheet() {
        for trayScore in [0.7, 0.95] {
            for contrast in [9.0, 25] {
                let r = decide(conf: 0.9, contrast: contrast, quad: a4, refined: a4Snapped,
                               det: detector(tray, score: trayScore, guess: false))
                #expect(r == PaperDetection(quad: a4Snapped, isGuess: false, method: .vision))
            }
        }
    }

    @Test func casesThat121CroppedStayTheSame() {
        let guess = detector(nil, score: 0, guess: true)
        // 0.5 / edge 5 on an off-ratio sheet
        #expect(decide(conf: 0.5, contrast: 5, quad: offRatio, det: guess)
                == PaperDetection(quad: offRatio, isGuess: false, method: .vision))
        // nearly full frame, edge 6
        #expect(decide(conf: 0.9, contrast: 6, quad: .inset(0.01), det: guess)
                == PaperDetection(quad: .inset(0.01), isGuess: false, method: .vision))
        // only one side measurable (raw contrast still counts, as in 1.2.1)
        #expect(decide(conf: 0.8, contrast: 6, quad: a4, sides: 1, det: guess)
                == PaperDetection(quad: a4, isGuess: false, method: .vision))
    }

    /// The owner's case: Vision sees the sheet on dim white marble, edge 4 (1.2.1: whole photo) → crops now.
    @Test func dimMarbleRescue() {
        let r = decide(conf: 0.7, contrast: 4, quad: a4, det: detector(nil, score: 0, guess: true))
        #expect(r == PaperDetection(quad: a4, isGuess: false, method: .vision))
    }

    /// The detector's own rejected outline (score < 0.4) needs an agreeing Vision document to crop in a rescue.
    @Test func detectorOnlyRescueIsASuggestion() {
        let det = detector(a4, score: 0.35, guess: true)
        let alone = PaperDecision.decide(document: nil, detector: det, candidates: candidates(nil, sides: 4, det: det),
                                         imageAspect: aspect)
        #expect(alone.isGuess && alone.suggestion == a4)
        let weakDoc = PaperDecision.VisionDocument(original: a4, confidence: 0.4, refined: a4, rawContrast: 6)
        let agreed = PaperDecision.decide(document: weakDoc, detector: det,
                                          candidates: candidates(weakDoc, sides: 4, det: det), imageAspect: aspect)
        #expect(!agreed.isGuess && agreed.quad == a4)
    }

    /// The detectPaperSync glue: the document input is exactly refine(_:in:) of Vision's outline.
    @Test func prepareMatchesRefine() throws {
        var img = RGBA8Image(width: 360, height: 270, fill: (120, 85, 55))
        for y in 60..<210 { for x in 70..<290 { img.set(x, y, (240, 238, 232)) } }
        let raw = Quad(topLeft: .init(x: 75.0 / 360, y: 63.0 / 270), topRight: .init(x: 286.0 / 360, y: 58.0 / 270),
                       bottomRight: .init(x: 291.0 / 360, y: 212.0 / 270), bottomLeft: .init(x: 68.0 / 360, y: 207.0 / 270))
        let rect = Quad(topLeft: .init(x: 0.1, y: 0.1), topRight: .init(x: 0.6, y: 0.1),
                        bottomRight: .init(x: 0.6, y: 0.6), bottomLeft: .init(x: 0.1, y: 0.6))
        let vision = [PaperCandidate(quad: raw, source: .document, confidence: 0.8),
                      PaperCandidate(quad: rect, source: .rectangles, confidence: 0.9)]
        let prepared = PaperDecision.prepare(vision: vision, planes: PaperDetector.Planes(img))
        let doc = try #require(prepared.document)
        let expected = PaperDetector.refine(raw, in: img)
        #expect(doc.original == raw && doc.confidence == 0.8)
        #expect(doc.refined == expected.quad)
        #expect(doc.rawContrast == expected.contrast)
        #expect(prepared.candidates.count == 2)
        #expect(prepared.candidates[0].quad == expected.quad)
        #expect(prepared.candidates[1].quad == PaperDetector.refine(rect, in: img).quad)
    }

    @Test func rescueGuardrails() {
        let guess = detector(nil, score: 0, guess: true)
        // weak document (0.3–0.5): crops only with a faint (4…8) edge
        #expect(!decide(conf: 0.45, contrast: 6, quad: a4, det: guess).isGuess)
        let strongEdge = decide(conf: 0.4, contrast: 12, quad: a4, det: guess)
        #expect(strongEdge.isGuess && strongEdge.suggestion == a4)
        // too faint, or nearly the whole frame: suggestion only
        #expect(decide(conf: 0.9, contrast: 3, quad: a4, det: guess).isGuess)
        #expect(decide(conf: 0.9, contrast: 4.5, quad: .inset(0.01), det: guess).isGuess)
        // not sheet-like
        #expect(decide(conf: 0.9, contrast: 4.5, quad: offRatio, det: guess).isGuess)
        // nothing at all
        #expect(PaperDecision.decide(document: nil, detector: guess, candidates: [], imageAspect: aspect)
                == PaperDetection(quad: .full, isGuess: true, method: .none))
    }
}

/// 12/11 round 7 (b2003df): a closed A5 brochure (orange/gold, a silver band) on an office desk, half on a dark mat.
/// A — 0.5×, no depth, ~5 % of the photo: no outline at all, Vision's foreground was the brochure → "objectNoSheet",
/// asked, whole photo. B — 1× with depth: the brightness detector's 7.8 % outline (det 0.42) was a strip of it → a
/// 2.7 : 1 strip, turned. Synthetic masks and quads only (the photos stay private); the same rules run in
/// tools/kind_port/paper.py (check.py).
enum Round7Masks {
    /// Vision's foreground mask on the 640 px copy of a portrait photo.
    static let w = 480, h = 640

    static func mask(_ inside: (Double, Double) -> Bool) -> [UInt8] {
        var a = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w where inside(Double(x) + 0.5, Double(y) + 0.5) { a[y * w + x] = 255 }
        }
        return a
    }

    /// A rectangle `long` × `short` px turned `deg`° about (`cx`, `cy`).
    static func rect(_ cx: Double, _ cy: Double, _ long: Double, _ short: Double, _ deg: Double) -> [UInt8] {
        let c = cos(deg * Double.pi / 180), s = sin(deg * Double.pi / 180)
        return mask { x, y in
            let u = (x - cx) * c + (y - cy) * s, v = -(x - cx) * s + (y - cy) * c
            return abs(u) < long / 2 && abs(v) < short / 2
        }
    }

    static func disc(_ cx: Double, _ cy: Double, _ r: Double) -> (Double, Double) -> Bool {
        { x, y in (x - cx) * (x - cx) + (y - cy) * (y - cy) < r * r }
    }

    static func polygon(_ q: Quad) -> [UInt8] {
        let p = q.points.map { (x: $0.x * Double(w), y: $0.y * Double(h)) }
        return mask { x, y in
            let s = (0..<4).map { i -> Double in
                let a = p[i], b = p[(i + 1) % 4]
                return (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
            }
            return s.allSatisfy { $0 >= 0 } || s.allSatisfy { $0 <= 0 }
        }
    }

    /// Card A's brochure as the photo shows it (0.5× from standing height, turned ~30°).
    static let brochureA = Quad(topLeft: .init(x: 0.548, y: 0.413), topRight: .init(x: 0.699, y: 0.5),
                                bottomRight: .init(x: 0.486, y: 0.655), bottomLeft: .init(x: 0.322, y: 0.519))
    /// The 0.5× lens (13 mm equivalent) in this mask's pixels.
    static var focal05x: Double { 13 * (Double(w * w + h * h)).squareRoot() / 43.27 }

    /// Card B (a 3 : 4 detection image): the brochure, the detector's outline on its orange part (the silver corner
    /// cut off), and the dark desk mat it half lies on.
    static let brochureB = Quad(topLeft: .init(x: 0.476, y: 0.382), topRight: .init(x: 0.747, y: 0.454),
                                bottomRight: .init(x: 0.555, y: 0.707), bottomLeft: .init(x: 0.203, y: 0.58))
    static let stripB = Quad(topLeft: .init(x: 0.36, y: 0.47), topRight: .init(x: 0.70, y: 0.50),
                             bottomRight: .init(x: 0.555, y: 0.707), bottomLeft: .init(x: 0.203, y: 0.58))
    static let deskMat = Quad(topLeft: .init(x: 0.0, y: 0.18), topRight: .init(x: 0.95, y: 0.12),
                              bottomRight: .init(x: 0.99, y: 0.62), bottomLeft: .init(x: 0.0, y: 0.78))
}

struct PaperRound7Tests {
    typealias M = Round7Masks

    /// The foreground mask's main piece as a sheet: an A5 sheet turned 30° fills its quad (fit ≈ 0.98, 1.414 : 1, the
    /// long side on top as the detector orders it); card A's brochure in perspective is A5 with the 0.5× lens (and
    /// still about A5 with the default one); a disc, a 3 : 1 strip, a snowman are no sheet.
    @Test func foregroundMaskSheet() throws {
        let sheet = try #require(PaperDetector.maskSheet(M.rect(240, 330, 150, 106, 30), width: M.w, height: M.h))
        #expect(sheet.fit > 0.95 && abs(sheet.aspect - 1.414) < 0.03 && PaperCandidateScoring.isSheet(sheet))
        let top = (sheet.quad.topRight.x - sheet.quad.topLeft.x) * Double(M.w)
        let side = (sheet.quad.bottomLeft.y - sheet.quad.topLeft.y) * Double(M.h)
        #expect(top > side)
        let brochure = try #require(PaperDetector.maskSheet(M.polygon(M.brochureA), width: M.w, height: M.h,
                                                            focalPixels: M.focal05x))
        #expect(brochure.fit > 0.95 && abs(brochure.aspect - 1.414) < 0.06 && brochure.area < 0.05)
        #expect(PaperCandidateScoring.isSheet(brochure))
        let disc = try #require(PaperDetector.maskSheet(M.mask(M.disc(240, 330, 60)), width: M.w, height: M.h))
        #expect(disc.fit < 0.7 && !PaperCandidateScoring.isSheet(disc))
        let strip = try #require(PaperDetector.maskSheet(M.rect(240, 330, 210, 70, 20), width: M.w, height: M.h))
        #expect(strip.fit > 0.95 && strip.aspect > 2.5 && !PaperCandidateScoring.isSheet(strip))
        let snowman = try #require(PaperDetector.maskSheet(M.mask { x, y in M.disc(240, 360, 55)(x, y) || M.disc(240, 280, 35)(x, y) },
                                                           width: M.w, height: M.h))
        #expect(!PaperCandidateScoring.isSheet(snowman))
        #expect(PaperDetector.maskSheet([UInt8](repeating: 0, count: M.w * M.h), width: M.w, height: M.h) == nil)
    }

    /// A: no outline, one foreground object that fills a quad and isn't a strip (`ForegroundCues.looksLikeASheet`) →
    /// no "objectNoSheet" question; a disc or a snowman still asks; without the measurement (older numbers) as before.
    @Test func flatRectangularForegroundIsNotAsked() throws {
        let guess = PaperDetection(quad: .full, isGuess: true, method: .none)
        let snowman = M.mask { x, y in M.disc(240, 360, 55)(x, y) || M.disc(240, 280, 35)(x, y) }
        let cases: [(String, [UInt8], Bool)] = [("sheet", M.rect(240, 330, 150, 106, 30), false),
                                                ("brochure", M.polygon(M.brochureA), false),
                                                ("disc", M.mask(M.disc(240, 330, 60)), true), ("snowman", snowman, true)]
        for (name, alpha, asks) in cases {
            let measured = try #require(ForegroundCues.measure(alpha: alpha, width: M.w, height: M.h, instances: 1, quad: nil))
            #expect(measured.looksLikeASheet == !asks, "\(name)")
            var fg = ForegroundCues(area: 0.046, fill: 0.50, touchedSides: 0, instances: 1, iouWithQuad: nil)
            fg.quadFit = measured.quadFit
            fg.quadAspect = measured.quadAspect
            let cue = KindClassifier.imageCues(current: .flat, paper: guess, foreground: fg)
            #expect(cue.reason == (asks ? "objectNoSheet" : "noCue"), "\(name)")
        }
        let card = ForegroundCues(area: 0.046, fill: 0.50, touchedSides: 0, instances: 1, iouWithQuad: nil)
        #expect(KindClassifier.imageCues(current: .flat, paper: guess, foreground: card).reason == "objectNoSheet")
        var line = KindScores()
        line.foreground = try #require(ForegroundCues.measure(alpha: M.rect(240, 330, 150, 106, 30), width: M.w, height: M.h,
                                                              instances: 1, quad: nil))
        #expect(line.lines.contains { $0.hasPrefix("fg area") && $0.contains(" quad 0.9") })
    }

    /// A: no outline → the foreground sheet is the paper (method `foreground`: untrusted, no photo-cue question).
    /// B: the detector's strip (det 0.42, 1.8 : 1) is doubtful → the foreground sheet around it, not the desk mat
    /// (> 4× it). A confident A4 detector outline, Vision's outlines: unchanged.
    @Test func foregroundSheetReplacesNothingOrAStrip() {
        let aspect = 3.0 / 4.0
        let fgA = PaperCandidate(quad: M.brochureA, source: .foreground, confidence: 0.97, edgeSupport: 9, fit: 0.97)
        let guess = PaperDetection(quad: .full, isGuess: true, method: .none)
        let a = PaperDecision.withSheets(guess, detectorScore: 0, foreground: fgA, candidates: [], imageAspect: aspect)
        #expect(a == PaperDetection(quad: M.brochureA, isGuess: false, method: .foreground))
        #expect(PaperDecision.withSheets(guess, detectorScore: 0, foreground: nil, candidates: [], imageAspect: aspect) == guess)

        let strip = PaperDetection(quad: M.stripB, isGuess: false, method: .detector)
        #expect(PaperDecision.detectorIsDoubtful(strip, score: 0.42, imageAspect: aspect))
        #expect(PaperDecision.detectorIsDoubtful(strip, score: 0.8, imageAspect: aspect))
        let fgB = PaperCandidate(quad: M.brochureB, source: .foreground, confidence: 0.96, edgeSupport: 9, fit: 0.96)
        let mat = PaperCandidate(quad: M.deskMat, source: .rectangles, confidence: 0.9, edgeSupport: 12)
        let b = PaperDecision.withSheets(strip, detectorScore: 0.42, foreground: fgB, candidates: [mat], imageAspect: aspect)
        #expect(b.quad == M.brochureB && b.method == .foreground && !b.isGuess)
        let matOnly = PaperDecision.withSheets(strip, detectorScore: 0.42, foreground: nil, candidates: [mat], imageAspect: aspect)
        #expect(matOnly == strip)

        let a4 = Quad(topLeft: .init(x: 0.2, y: 0.15), topRight: .init(x: 0.8, y: 0.15),
                      bottomRight: .init(x: 0.8, y: 0.786), bottomLeft: .init(x: 0.2, y: 0.786))
        let sure = PaperDetection(quad: a4, isGuess: false, method: .detector)
        #expect(!PaperDecision.detectorIsDoubtful(sure, score: 0.8, imageAspect: aspect))
        #expect(PaperDecision.withSheets(sure, detectorScore: 0.8, foreground: fgB, candidates: [], imageAspect: aspect) == sure)
        let vision = PaperDetection(quad: M.stripB, isGuess: false, method: .vision)
        #expect(!PaperDecision.detectorIsDoubtful(vision, score: 0, imageAspect: aspect))
    }

    /// Review of ac483f5: a correct A4 detector outline that is only weak (det 0.45, a sheet's shape) on an A3 place mat
    /// Vision boxed (2.56×) was swapped for the mat. A sheet-shaped outline may only be re-boxed (≤ 1.3×, ≥ 0.9×): the
    /// mat never wins, Vision's own box of the drawing (0.96×) does; a strip still grows to its sheet (above).
    @Test func weakA4OutlineIsNotSwappedForItsMat() {
        let aspect = 3.0 / 4.0
        let drawing = SyntheticDepth.quad(0.3, 0.3, 0.7, 0.7243)
        let mat = SyntheticDepth.quad(0.18, 0.1728, 0.82, 0.8517)
        let own = SyntheticDepth.quad(0.304, 0.304, 0.696, 0.7198)
        let detected = PaperDetection(quad: drawing, isGuess: false, method: .detector)
        #expect(PaperDecision.detectorIsDoubtful(detected, score: 0.45, imageAspect: aspect))
        #expect(abs(mat.area / drawing.area - 2.56) < 0.01 && abs(own.area / drawing.area - 0.96) < 0.01)
        let matBox = PaperCandidate(quad: mat, source: .rectangles, confidence: 0.9, edgeSupport: 12)
        let ownBox = PaperCandidate(quad: own, source: .document, confidence: 0.6, edgeSupport: 12)
        #expect(PaperDecision.sheetAroundDetector(drawing, alternatives: [matBox], imageAspect: aspect) == nil)
        #expect(PaperDecision.withSheets(detected, detectorScore: 0.45, foreground: nil, candidates: [matBox],
                                         imageAspect: aspect) == detected)
        let chosen = PaperDecision.withSheets(detected, detectorScore: 0.45, foreground: nil, candidates: [matBox, ownBox],
                                              imageAspect: aspect)
        #expect(chosen.quad == own && chosen.method == .vision)
    }
}
