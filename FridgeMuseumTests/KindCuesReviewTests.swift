import Foundation
import Testing
@testable import FridgeMuseum

/// fix/round4-kind: the review of fix/kind-labels, and the photo's cues together with the tables of fix/kind-tables. The same
/// cases run on the Python port in tools/kind_port/check_labels.py.
struct KindCuesReviewTests {
    private typealias K = KindClassifier

    private static func detector(_ area: Double) -> PaperDetection {
        PaperDetection(quad: .inset((1 - area.squareRoot()) / 2), isGuess: false, method: .detector)
    }

    private static let noSheet = PaperDetection(quad: .full, isGuess: true, method: .none)
    private static let toy = KindLabels(["toy": 0.88, "blocks": 0.86, "document": 0.03])
    private static let drawing = KindLabels(["art": 0.9, "illustrations": 0.9, "toy": 0.01])
    /// Nothing Vision has a name for.
    private static let unknown = KindLabels(["material": 0.15, "textile": 0.14, "toy": 0.06, "document": 0.02])
    /// Bricks on a table (`objectOnTable`), and the same thing in the middle of it (geometry doesn't ask).
    private static let bricks = ForegroundCues(area: 0.069, fill: 0.509, touchedSides: 0, instances: 1, iouWithQuad: 0.25,
                                               centralShare: 0.821, quadFit: 0.714, quadAspect: 1.381)

    private static func inTheMiddle(_ f: ForegroundCues) -> ForegroundCues {
        var m = f
        m.centralShare = 1
        return m
    }

    /// An argument that must not be looked at.
    private static func notAsked() -> Bool {
        Issue.record("asked for the photo's geometry")
        return true
    }

    private static func noAnswer() -> KindSuggestion {
        Issue.record("asked for the editor's answer")
        return .unsure("none", basis: .nothing, scores: KindScores())
    }

    // MARK: 1. The preview's outline

    /// Depth rejected the outline and has no (sure) verdict, and geometry sees a thing: the hairbrush and the globe of
    /// 12/10 round 6. A label that drops the question doesn't bring their warped strip back.
    @Test func labelsDontChooseThePreviewsOutline() {
        let cards: [(String, String, Double, ForegroundCues)] = [
            ("hairbrush", "noisy ring 80.3%", 0.239,
             ForegroundCues(area: 0.079, fill: 0.30, touchedSides: 0, instances: 1, iouWithQuad: 0.22, centralShare: 0.49)),
            ("globe", "noPlane ring 33.7%", 0.694,
             ForegroundCues(area: 0.201, fill: 0.77, touchedSides: 0, instances: 1, iouWithQuad: 0.27, centralShare: 0.79)),
        ]
        for (name, fallback, area, thing) in cards {
            let paper = Self.detector(area)
            let middle = Self.inTheMiddle(thing)
            #expect(K.looksLikeAThing(paper: paper, foreground: thing), "\(name)")
            #expect(!K.looksLikeAThing(paper: paper, foreground: middle) && !K.looksLikeAThing(paper: paper, foreground: nil), "\(name)")
            var scores = KindScores()
            scores.hasDepth = true
            scores.fallback = fallback
            // no verdict, and a flat one depth isn't sure of (the middle of the photo)
            let verdicts = [KindSuggestion.unsure("noPlane", basis: .depth, scores: scores),
                            KindSuggestion(kind: .flat, confidence: 0.6, basis: .depth, reason: "lowRelief", scores: scores)]
            for depth in verdicts {
                func answer(_ foreground: ForegroundCues, _ labels: KindLabels?) -> KindSuggestion {
                    K.combine(depth: depth, cues: K.imageCues(current: .flat, paper: paper, foreground: foreground, labels: labels,
                                                              scores: depth.scores))
                }
                func skips(_ foreground: ForegroundCues, _ labels: KindLabels?) -> Bool {
                    K.flatRenderSkipsOutline(depth: depth, thing: K.looksLikeAThing(paper: paper, foreground: foreground),
                                             answer: answer(foreground, labels))
                }
                let tag = "\(name) \(depth.short)"
                // the question is gone, the whole photo isn't
                #expect(answer(thing, Self.drawing).action(current: .flat) == .keep, "\(tag)")
                #expect(!K.flatRenderSkipsOutline(answer(thing, Self.drawing)), "\(tag)")
                #expect(skips(thing, Self.drawing) && skips(thing, nil) && skips(thing, Self.toy), "\(tag)")
                // geometry sees nothing: the question a label asks counts too; no question at all: straightened as before
                #expect(skips(middle, Self.toy) && skips(middle, Self.unknown), "\(tag)")
                #expect(!skips(middle, Self.drawing) && !skips(middle, nil), "\(tag)")
            }
            // depth is sure: nobody else is asked
            let tall = KindSuggestion(kind: .craft, confidence: 0.92, basis: .depth, reason: "tall", scores: scores)
            #expect(K.flatRenderSkipsOutline(depth: tall, thing: Self.notAsked(), answer: Self.noAnswer()), "\(name)")
            // nor about an outline depth didn't reject (a hand-held drawing: straightened)
            var kept = scores
            kept.fallback = ""
            let held = KindSuggestion.unsure("edgeObject", basis: .depth, scores: kept)
            #expect(!K.flatRenderSkipsOutline(depth: held, thing: Self.notAsked(), answer: Self.noAnswer()), "\(name)")
        }
    }

    // MARK: 2. A made thing on a printed sheet

    /// A toy car on a map, a clay figure on a newspaper: more a paper than a toy to Vision, and a toy all the same.
    /// Geometry's question stays.
    @Test func aMadeThingOnAPrintedSheetKeepsItsQuestion() {
        let onAMap = KindLabels(["toy": 0.48, "vehicle_toy": 0.48, "document": 0.93, "map": 0.93])
        #expect(!onAMap.showsPicture && !onAMap.showsObject && !onAMap.clearlyPicture)
        #expect(KindLabels(["toy": 0.19, "document": 0.93]).showsPicture && !KindLabels(["toy": 0.2, "document": 0.93]).showsPicture)
        func cues(_ current: ArtworkKind, _ foreground: ForegroundCues) -> KindSuggestion {
            K.imageCues(current: current, paper: Self.detector(0.275), foreground: foreground, labels: onAMap)
        }
        #expect(cues(.flat, Self.bricks).reason == "objectOnTable")
        // …but such labels ask nothing by themselves, about either kind
        #expect(cues(.flat, Self.inTheMiddle(Self.bricks)).kind == nil && cues(.craft, Self.bricks).kind == nil)
    }

    // MARK: 3. A whole table in the photo

    /// What Vision lifts out of a photo of a whole table: the table (a top with its legs, 10–50 % of the photo).
    private static let tableItself = ForegroundCues(area: 0.17, fill: 0.55, touchedSides: 0, instances: 1, quadFit: 0.72,
                                                    quadAspect: 1.4)

    /// A drawing on a children's table, all of the table in the photo (KindV17Tests), whatever the outline is: depth has no
    /// verdict, and knows why (`emptyTable`). No shape asks then, neither geometry nor "one plain thing" — only a label.
    @Test func nothingTallOnTheTableNoShapeAsks() {
        for t in KindV17Tests.tables {
            for standing in [true, false] {
                var room = KindV17Tests.room(standing: standing, over: t.top)
                room.table(t.wide, t.deep, top: t.top)
                let map = room.map()
                let outlines: [(String, Quad?)] = [
                    ("none", nil), ("its top", room.outline(0, 0, t.wide, t.deep, at: t.top, inset: 0.01)),
                    ("八開", room.outline(0, 0, 0.39, 0.27, at: t.top)), ("A4", room.outline(0, 0, 0.297, 0.21, at: t.top)),
                ]
                for (name, outline) in outlines {
                    let depth = KindV17Tests.judge(map, outline)
                    let tag = "\(t.wide)×\(t.deep)×\(t.top) \(standing ? "standing" : "crouching"), outline \(name): \(depth.short)"
                    #expect(depth.kind == nil && depth.scores.emptyTable, "\(tag)")
                    let paper = outline.map { PaperDetection(quad: $0, isGuess: false, method: .detector) } ?? Self.noSheet
                    func answer(_ labels: KindLabels?) -> KindSuggestion {
                        K.combine(depth: depth, cues: K.imageCues(current: .flat, paper: paper, foreground: Self.tableItself,
                                                                  labels: labels, scores: depth.scores))
                    }
                    let silent: [KindLabels?] = [nil, Self.unknown, Self.drawing]
                    for labels in silent {
                        let s = answer(labels)
                        #expect(s.action(current: .flat) == .keep && s.reason == "emptyTable", "\(tag)")
                    }
                    #expect(answer(Self.toy).reason == "objectLabels" && answer(Self.toy).action(current: .flat) == .suggest(.craft), "\(tag)")
                }
            }
        }
        // the same numbers without depth (an iPad): as before
        func plain(_ labels: KindLabels?) -> KindSuggestion {
            K.imageCues(current: .flat, paper: Self.noSheet, foreground: Self.tableItself, labels: labels)
        }
        #expect(plain(nil).reason == "objectNoSheet" && plain(Self.unknown).reason == "objectNoSheet" && plain(Self.drawing).kind == nil)
    }

    /// Something tall on that table — also beside the sheet the outline is on — and it is not empty: depth says so itself,
    /// or the photo's cues may.
    @Test func aThingOnTheTableIsNotAnEmptyTable() {
        let t = KindV17Tests.tables[2]
        for standing in [true, false] {
            for (what, radius, tall) in [("a 10 cm cup", 0.035, 0.10), ("a 20 cm puppet", 0.045, 0.20)] {
                var room = KindV17Tests.room(standing: standing, over: t.top)
                room.table(t.wide, t.deep, top: t.top)
                room.cylinder(0.25, 0.10, radius: radius, from: t.top, to: t.top + tall)
                let map = room.map()
                let outlines: [(String, Quad?)] = [
                    ("none", nil), ("its top", room.outline(0, 0, t.wide, t.deep, at: t.top, inset: 0.01)),
                    ("八開 beside it", room.outline(-0.09, -0.03, 0.39, 0.27, at: t.top)),
                ]
                for (name, outline) in outlines {
                    let s = KindV17Tests.judge(map, outline)
                    #expect(s.kind == .craft || !s.scores.emptyTable, "\(what), \(standing ? "standing" : "crouching"), outline \(name): \(s.short)")
                }
            }
        }
    }

    /// Round 6's coffee table, cut by the photo's edge (the detector's outline is its top): the same.
    @Test func aCoffeeTableCutByThePhotosEdge() {
        let empty = K.classify(depth: Round6Scene.livingRoom, paperQuad: Round6Scene.tableSheet, outlineTrusted: false)
        #expect(empty.scores.tableTopHeight != nil && empty.scores.emptyTable, "\(empty.short)")
    }

    /// The card says it, next to the table's size or to what the middle of the photo said.
    @Test func theCardSaysTheTableIsEmpty() {
        let t = KindV17Tests.tables[1]
        var room = KindV17Tests.room(standing: true, over: t.top)
        room.table(t.wide, t.deep, top: t.top)
        let none = KindV17Tests.judge(room.map(), nil)
        #expect(none.scores.lines.contains { $0.hasPrefix("table ~45cm high") && $0.contains("nothing tall on it") }, "\(none.scores.lines)")
        var crouching = KindV17Tests.room(standing: false, over: t.top)
        crouching.table(t.wide, t.deep, top: t.top)
        let sheet = KindV17Tests.judge(crouching.map(), crouching.outline(0, 0, 0.39, 0.27, at: t.top))
        #expect(sheet.scores.lines.contains { $0.hasPrefix("middle of photo says craft") && $0.contains("nothing tall on it") }, "\(sheet.scores.lines)")
    }
}
