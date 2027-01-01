import CoreGraphics
import Foundation
import Testing
@testable import FridgeMuseum

/// fix/kind-labels: Vision's labels as an extra cue of the check without depth (`KindLabels`, `KindClassifier.imageCues`).
/// The scores here are made up after what Vision says about public photos (tools/kind_eval); the geometry is the numbers of
/// the owner's first real batch (12/30, numbers only). Same cases in tools/kind_port/check_labels.py.
private enum LabelScene {
    static func detector(_ area: Double, document: Bool = false) -> PaperDetection {
        paper(area, .detector, document: document)
    }

    static func paper(_ area: Double, _ method: PaperDetection.Method, document: Bool = false) -> PaperDetection {
        let quad = Quad.inset((1 - area.squareRoot()) / 2)      // its area is `area`
        return PaperDetection(quad: quad, isGuess: false, method: method, document: document ? quad : nil)
    }

    static let noSheet = PaperDetection(quad: .full, isGuess: true, method: .none)

    /// Two things in the middle of a table the brightness detector took for the sheet, and one in four pieces: not asked
    /// by geometry (the first two are, number for number, a figure drawn in the middle of its sheet).
    static let middle1 = (paper: detector(0.397),
                          fg: ForegroundCues(area: 0.094, fill: 0.629, touchedSides: 0, instances: 1, iouWithQuad: 0.237,
                                             centralShare: 0.982, quadFit: 0.715, quadAspect: 1.184))
    static let middle2 = (paper: detector(0.371),
                          fg: ForegroundCues(area: 0.083, fill: 0.462, touchedSides: 0, instances: 1, iouWithQuad: 0.223,
                                             centralShare: 0.900, quadFit: 0.706, quadAspect: 1.297))
    static let pieces = (paper: noSheet,
                         fg: ForegroundCues(area: 0.258, fill: 0.352, touchedSides: 1, instances: 4, quadFit: 0.786,
                                            quadAspect: 1.852))
    static let missed = [middle1, middle2, pieces]
    /// The bricks on a table that geometry does ask about (`objectOnTable`).
    static let bricks = (paper: detector(0.275),
                         fg: ForegroundCues(area: 0.069, fill: 0.509, touchedSides: 0, instances: 1, iouWithQuad: 0.25,
                                            centralShare: 0.821, quadFit: 0.714, quadAspect: 1.381))

    static let toy = KindLabels(["toy": 0.88, "blocks": 0.86, "structure": 0.3, "wood_processed": 0.29, "document": 0.03])
    static let drawing = KindLabels(["art": 0.9, "illustrations": 0.9, "document": 0.44, "handwriting": 0.44, "toy": 0.01])
    /// Nothing Vision has a name for.
    static let unknown = KindLabels(["material": 0.15, "textile": 0.14, "structure": 0.1, "toy": 0.06, "document": 0.02])

    static func cues(_ current: ArtworkKind, _ scene: (paper: PaperDetection, fg: ForegroundCues), _ labels: KindLabels?)
        -> KindSuggestion {
        KindClassifier.imageCues(current: current, paper: scene.paper, foreground: scene.fg, labels: labels)
    }
}

struct KindLabelTests {
    private typealias S = LabelScene

    @Test func evidenceIsTheBestLabelOfEachKind() {
        #expect(S.toy.craft == 0.88 && S.toy.flat == 0.03)
        #expect(S.drawing.craft == 0.01 && S.drawing.flat == 0.9)
        let none = KindLabels([:])
        #expect(none.craft == 0 && none.flat == 0 && !none.showsObject && !none.showsPicture && none.showsNoPicture)
        // "art", and what lies under a drawing, say nothing either way
        let table = KindLabels(["art": 0.9, "wood_processed": 0.9, "structure": 0.9, "textile": 0.8, "furniture": 0.7])
        #expect(table.craft == 0 && table.flat == 0)
        // labels under 1 % are dropped
        #expect(KindLabels(["toy": 0.009]).scores.isEmpty)
    }

    /// Both lists were chosen and reviewed name by name (tools/kind_eval): a change here needs new numbers there. The
    /// Python port has its own copy (`check_labels.py` compares it with this file's source).
    @Test func theTwoListsOfLabels() {
        #expect(KindLabels.craftNames == ["toy", "origami", "statue", "jack_o_lantern", "pumpkin", "easter_egg",
                                          "christmas_decoration", "gingerbread", "snowman"])
        #expect(KindLabels.flatNames == ["illustrations", "painting", "graffiti", "document"])
    }

    @Test func thresholds() {
        #expect(KindLabels(["toy": 0.2]).showsObject && !KindLabels(["toy": 0.19]).showsObject)
        #expect(!KindLabels(["toy": 0.4, "illustrations": 0.4]).showsObject)          // as much a picture: no
        #expect(KindLabels(["jack_o_lantern": 0.98, "document": 0.71]).showsObject)     // on a newspaper: yes
        #expect(KindLabels(["document": 0.1]).showsPicture && !KindLabels(["document": 0.09]).showsPicture)
        #expect(!KindLabels(["document": 0.4, "origami": 0.4]).showsPicture)
        #expect(KindLabels(["painting": 0.5, "toy": 0.2]).clearlyPicture)
        #expect(!KindLabels(["painting": 0.49]).clearlyPicture && !KindLabels(["painting": 0.5, "toy": 0.25]).clearlyPicture)
        #expect(KindLabels(["illustrations": 0.04]).showsNoPicture && !KindLabels(["illustrations": 0.05]).showsNoPicture)
    }

    /// The point of it: things geometry can't tell from a drawn figure are asked about when Vision sees a toy — and a
    /// drawing with the same numbers still isn't. Always a question, never a switch.
    @Test func thingsInTheMiddleOfATableAreAsked() {
        for scene in S.missed {
            #expect(S.cues(.flat, scene, nil).kind == nil)            // as up to 1.6
            let s = S.cues(.flat, scene, S.toy)
            #expect(s.reason == "objectLabels" && s.basis == .imageCues && s.confidence < KindSuggestion.switchConfidence)
            #expect(s.action(current: .flat) == .suggest(.craft))
            #expect(S.cues(.flat, scene, S.drawing).action(current: .flat) == .keep)
        }
        // strong labels need no foreground mask (a toy landscape filling the photo: Vision lifts nothing out of it)
        #expect(KindClassifier.imageCues(current: .flat, paper: S.noSheet, foreground: nil, labels: S.toy).reason == "objectLabels")
    }

    /// A sheet Vision found is a sheet, whatever is drawn on it or lies beside it.
    @Test func noQuestionOnASheetVisionFound() {
        for labels in [S.toy, S.unknown, S.drawing] {
            let s = KindClassifier.imageCues(current: .flat, paper: S.paper(0.3, .vision), foreground: S.middle1.fg, labels: labels)
            #expect(s.kind == nil)
        }
        #expect(!KindClassifier.labelsMayAsk(current: .flat, paper: S.paper(0.3, .vision)))
        #expect(KindClassifier.labelsMayAsk(current: .craft, paper: S.paper(0.3, .vision)))
        #expect(KindClassifier.labelsMayAsk(current: .flat, paper: S.noSheet))
        // a "sheet" taken from the foreground mask is less sure than that: a square box of bricks seen from above
        #expect(KindClassifier.imageCues(current: .flat, paper: S.paper(0.3, .foreground), foreground: nil, labels: S.toy)
                    .reason == "objectLabels")
    }

    /// Geometry's own questions stay — bricks on a table, whatever Vision calls them — unless it is clearly a picture or a
    /// paper and no made thing in sight.
    @Test func picturesDropTheGeometrysQuestion() {
        for labels in [nil, S.toy, S.unknown, KindLabels(["document": 0.09]), KindLabels(["document": 0.8, "toy": 0.85])] {
            let s = S.cues(.flat, S.bricks, labels)
            #expect(s.reason == "objectOnTable" && s.action(current: .flat) == .suggest(.craft))
        }
        let dropped = S.cues(.flat, S.bricks, S.drawing)
        #expect(dropped.kind == nil && dropped.reason == "pictureLabels")
        // a scanned or photo-filling drawing: no sheet found, Vision lifts the drawn figure out
        let figure = (paper: S.noSheet, fg: ForegroundCues(area: 0.2, fill: 0.5, touchedSides: 0, instances: 1, quadFit: 0.6, quadAspect: 1.5))
        #expect(S.cues(.flat, figure, nil).reason == "objectNoSheet")
        #expect(S.cues(.flat, figure, S.drawing).kind == nil)
    }

    /// Nothing picture-like at all and one plain thing: asked, also when Vision has no name for it.
    @Test func aPlainThingWithoutAnyPictureLabelIsAsked() {
        for scene in S.missed {
            #expect(S.cues(.flat, scene, S.unknown).reason == "noPictureLabels")
            #expect(S.cues(.flat, scene, KindLabels(["structure": 0.9, "illustrations": 0.06])).kind == nil)
        }
        func plain(_ area: Double = 0.1, sides: Int = 0, n: Int = 1, fit: Double = 0.7) -> ForegroundCues {
            ForegroundCues(area: area, fill: 0.7, touchedSides: sides, instances: n, iouWithQuad: 0.25, centralShare: 1,
                           quadFit: fit, quadAspect: 1.4)
        }
        #expect(KindClassifier.looksLikeOneThing(plain()))
        for f in [plain(0.01), plain(0.8), plain(sides: 3), plain(n: 5), plain(fit: 0.95)] {
            #expect(!KindClassifier.looksLikeOneThing(f))
            #expect(S.cues(.flat, (S.middle1.paper, f), S.unknown).kind == nil)
        }
        #expect(KindClassifier.imageCues(current: .flat, paper: S.noSheet, foreground: nil, labels: S.unknown).kind == nil)
    }

    /// The other way round: a drawing captured as 勞作.
    @Test func drawingsCapturedAsCraftsAreAsked() {
        // no sheet found: only the labels can tell
        #expect(S.cues(.craft, S.pieces, nil).kind == nil)
        let s = S.cues(.craft, S.pieces, S.drawing)
        #expect(s.reason == "pictureLabels" && s.action(current: .craft) == .suggest(.flat))
        #expect(s.confidence < KindSuggestion.switchConfidence)
        for labels in [S.toy, S.unknown, KindLabels(["document": 0.49])] { #expect(S.cues(.craft, S.pieces, labels).kind == nil) }
        // the sheet rule stays, unless the photo shows a made thing (a building-brick picture on its board)
        let sheet = (paper: S.paper(0.3, .vision), fg: ForegroundCues(area: 0.3, fill: 0.95, touchedSides: 0, instances: 1, iouWithQuad: 0.95))
        #expect(S.cues(.craft, sheet, nil).reason == "sheetOnly")
        #expect(S.cues(.craft, sheet, S.unknown).reason == "sheetOnly")
        #expect(S.cues(.craft, sheet, S.toy).kind == nil)
    }

    /// Depth goes first: with a sure verdict the cues aren't asked; without one they answer, and only with a question.
    @Test func labelsOnlyAnswerWhenDepthHasNone() {
        let cues = S.cues(.flat, S.middle1, S.toy)
        let sure = KindSuggestion(kind: .flat, confidence: 0.9, basis: .depth, reason: "level", scores: KindScores())
        #expect(!KindClassifier.needsImageCues(sure))
        #expect(KindClassifier.combine(depth: sure, cues: cues) == sure)
        var scores = KindScores()
        scores.hasDepth = true
        let unsure = KindSuggestion.unsure("edgeObject", basis: .depth, scores: scores)
        let r = KindClassifier.combine(depth: unsure, cues: cues)
        #expect(r.reason == "objectLabels" && r.action(current: .flat) == .suggest(.craft))
        #expect(r.scores.depthVerdict == "unsure (edgeObject)")
    }

    /// The card and the export: the best 15, plus the ones the decision used.
    @Test func exportedLabels() throws {
        var scores: [String: Double] = ["toy": 0.02, "document": 0.05]
        for k in 0..<20 { scores["label\(String(format: "%02d", k))"] = 0.5 }
        let labels = KindLabels(scores)
        #expect(labels.exported.count == KindLabels.exportCount + 2)
        #expect(labels.exported.map(\.name).suffix(2) == ["document", "toy"])
        #expect(labels.ranked.first?.name == "label00")                // equal scores: by name
        // read back, the decision is the same
        let again = KindLabels(Dictionary(labels.exported.map { ($0.name, $0.score) }, uniquingKeysWith: max))
        #expect(again.craft == labels.craft && again.flat == labels.flat)

        let s = S.cues(.flat, S.middle1, S.toy)
        #expect(s.scores.labels?.first == KindLabels.Label(name: "toy", score: 0.88))
        #expect(s.scores.lines.contains { $0.hasPrefix("labels craft 0.88 flat 0.03 · toy 0.88, blocks 0.86") })
        #expect(!S.cues(.flat, S.middle1, nil).scores.lines.contains { $0.hasPrefix("labels") })
        let timed = S.cues(.flat, S.middle1, KindLabels(["toy": 0.9], milliseconds: 21.4))
        #expect(timed.scores.lines.contains("labels craft 0.90 flat 0.00 · 21 ms · toy 0.90"))

        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fm-labels-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let urls = try DiagnosticsExport.write(original: Data([0xFF, 0xD8, 0xFF, 0xE0]), artworkID: UUID(), kindNow: .flat,
                                               suggestion: s, capture: nil, detection: S.middle1.paper, device: "iPad16,1",
                                               app: "test", system: "iPadOS", directory: dir)
        let object = try JSONSerialization.jsonObject(with: Data(contentsOf: urls[1]))
        let json = try #require(object as? [String: Any])
        let listed = try #require((json["scores"] as? [String: Any])?["labels"] as? [[String: Any]])
        #expect(listed.first?["name"] as? String == "toy" && listed.first?["score"] as? Double == 0.88)
    }
}

/// Where there are no labels (the Simulator makes them up, so the app doesn't ask it), everything is as it was.
struct KindLabelProcessorTests {
    private func photo() throws -> Data {
        let ctx = try #require(CGContext(data: nil, width: 800, height: 600, bitsPerComponent: 8, bytesPerRow: 0,
                                         space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.setFillColor(CGColor(srgbRed: 0.5, green: 0.35, blue: 0.2, alpha: 1))
        ctx.fill(CGRect(x: 0, y: 0, width: 800, height: 600))
        ctx.setFillColor(CGColor(srgbRed: 0.9, green: 0.2, blue: 0.2, alpha: 1))
        ctx.fillEllipse(in: CGRect(x: 300, y: 200, width: 200, height: 180))
        let image = try #require(ctx.makeImage())
        return try #require(ImageEncoding.jpegData(image, quality: 0.9))
    }

    @Test func noLabelsInTheSimulator() async throws {
        let p = ImageProcessor()
        let id = UUID(), data = try photo()
        let labels = await p.imageLabels(id: id, originalData: data)
        #if targetEnvironment(simulator)
        #expect(labels == nil)
        #endif
        for kind in ArtworkKind.allCases {
            let s = await p.suggestKind(id: id, originalData: data, current: kind, imageCues: true)
            #expect(s.basis != .depth)
            if labels == nil { #expect(s.scores.labels == nil && !s.reason.hasSuffix("Labels")) }
            let full = await p.withAllCues(s.scores, id: id, originalData: data)
            #expect(full.labels == labels?.exported)
        }
        await p.evict(id: id)
    }
}
