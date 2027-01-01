import Foundation
import Testing
@testable import FridgeMuseum

/// fix/paper-hand: `PaperSides` on small drawn scenes. tools/paper_port/cases.py draws the same scenes with the same
/// arithmetic and runs the Python reference (tools/paper_port/sides.py) on them; `expected` are its numbers
/// (`cases.py --swift`). Hundreds of scenes, before / after: tools/paper_port/evaluate.py.
struct PaperSidesTests {
    /// A corner on the wrist, a side through the drawing, a corner under the hand, up to three wrong sides, a corner far
    /// off on the arm, a sheet bigger than the photo: each wrong side ends on the sheet's edge, the others stay.
    @Test(arguments: SheetScene.wrong) func putsWrongSidesRight(_ scene: SheetScene) throws {
        let planes = PaperDetector.Planes(scene.image())
        let r = PaperSides.refit(scene.start, planes: planes, hints: scene.hints)
        #expect(r.changed == scene.changed)
        #expect(!r.isUnsure)
        let want = try #require(SheetScene.expected[scene.name])
        for (i, p) in r.quad.points.enumerated() {
            #expect(abs(p.x - want[2 * i]) < 0.001 && abs(p.y - want[2 * i + 1]) < 0.001, "corner \(i): \(p)")
        }
        #expect(SheetScene.percentOff(scene.start, scene.sheet) > 8)
        #expect(SheetScene.percentOff(r.quad, scene.sheet) < 0.5)
        // what it makes is a right outline: nothing to do the second time
        let again = PaperSides.refit(r.quad, planes: planes, hints: scene.hints)
        #expect(again.changed.isEmpty && again.quad == r.quad && !again.isUnsure)
    }

    /// A hand over a side or a corner, a white desk, pale marble, wood, a play mat, a dark shadow across the sheet, a drawn
    /// black frame, paint up to the edge, coloured paper: a right outline stays bit for bit what it was.
    @Test(arguments: SheetScene.right) func leavesRightOutlinesAlone(_ scene: SheetScene) {
        let r = PaperSides.refit(scene.start, planes: PaperDetector.Planes(scene.image()), hints: [.inset(0.3), .inset(0.02)])
        #expect(r.quad == scene.start && r.changed.isEmpty && !r.isUnsure)
    }

    /// White paper on a white table without a visible edge: nothing clearly better is found, so the (wrong) outline stays
    /// and says that it is unsure.
    @Test func saysSoWhenNothingBetterIsFound() {
        let scene = SheetScene.whiteOnWhite
        let planes = PaperDetector.Planes(scene.image())
        let r = PaperSides.refit(scene.start, planes: planes)
        #expect(r.quad == scene.start && r.changed.isEmpty && r.isUnsure)
        #expect(PaperSides.isUnsure(scene.start, planes: planes))
    }

    /// The last step of the detection: only Vision's outline is refitted; the brightness detector's and the foreground
    /// mask's (often an object's top) keep their corners and are only marked; a guess stays a guess.
    @Test func lastStepOfTheDetection() throws {
        let scene = try #require(SheetScene.wrong.first { $0.name == "cornerOnTheWrist" })
        let planes = PaperDetector.Planes(scene.image())
        var found = PaperDetection(quad: scene.start, isGuess: false, method: .vision)
        found.detectorScore = 0.9
        let fixed = PaperDecision.checkSides(found, candidates: [], planes: planes)
        #expect(fixed.method == .vision && !fixed.isGuess && fixed.detectorScore == 0.9)
        #expect(fixed.refittedSides == [3] && fixed.beforeRefit == scene.start && !fixed.isUnsure)
        #expect(SheetScene.percentOff(fixed.quad, scene.sheet) < 0.5)

        for method in [PaperDetection.Method.detector, .foreground] {
            var d = PaperDetection(quad: scene.start, isGuess: false, method: method)
            let checked = PaperDecision.checkSides(d, candidates: [], planes: planes)
            d.isUnsure = true
            #expect(checked == d)
        }
        let guess = PaperDetection(quad: .full, isGuess: true, method: .none, suggestion: scene.start)
        #expect(PaperDecision.checkSides(guess, candidates: [], planes: planes) == guess)
        let right = PaperDetection(quad: fixed.quad, isGuess: false, method: .vision)
        #expect(PaperDecision.checkSides(right, candidates: [], planes: planes) == right)
    }

    /// Both corners of a side too far off to be found around it: another detector's outline is one more line to try.
    @Test func otherOutlinesOfferLines() throws {
        let scene = try #require(SheetScene.wrong.first { $0.name == "toldByTheOtherDetector" })
        let planes = PaperDetector.Planes(scene.image())
        let found = PaperDetection(quad: scene.start, isGuess: false, method: .vision)
        let alone = PaperDecision.checkSides(found, candidates: [], planes: planes)
        #expect(alone.quad == scene.start && alone.isUnsure)
        let told = PaperDecision.checkSides(found, candidates: [PaperCandidate(quad: scene.hints[0], source: .detector, confidence: 0.9)],
                                            planes: planes)
        #expect(told.refittedSides == [3] && !told.isUnsure && SheetScene.percentOff(told.quad, scene.sheet) < 0.5)
    }

    @Test func oddInputComesBackAsItIs() {
        let crossed = Quad(topLeft: .init(x: 0.1, y: 0.1), topRight: .init(x: 0.9, y: 0.9), bottomRight: .init(x: 0.9, y: 0.1),
                           bottomLeft: .init(x: 0.1, y: 0.9))
        let scene = PaperDetector.Planes(SheetScene.whiteOnWhite.image())
        let tiny = PaperDetector.Planes(RGBA8Image(width: 6, height: 6))
        for (quad, planes) in [(crossed, scene), (.inset(0.1), tiny)] {
            let r = PaperSides.refit(quad, planes: planes, hints: [crossed])
            #expect(r.quad == quad && r.changed.isEmpty && !r.isUnsure)
            #expect(!PaperSides.isUnsure(quad, planes: planes))
        }
        // the whole photo: every side on the frame's edge, nothing to measure
        let whole = PaperSides.refit(.full, planes: scene)
        #expect(whole.quad == .full && !whole.isUnsure && whole.before == [-1, -1, -1, -1])
    }

    /// capture.json (測試工具) tells what the check did.
    @Test func exportedWithTheCapture() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("fm-sides-test-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        func paper(_ d: PaperDetection) throws -> [String: Any] {
            let urls = try DiagnosticsExport.write(original: Data([1, 2, 3]), artworkID: UUID(), kindNow: .flat, suggestion: nil,
                                                   capture: nil, detection: d, device: "test", app: "1", system: "iOS", directory: dir)
            let json = try JSONSerialization.jsonObject(with: Data(contentsOf: #require(urls.last))) as? [String: Any]
            return try #require(json?["paper"] as? [String: Any])
        }
        var d = PaperDetection(quad: .inset(0.1), isGuess: false, method: .vision)
        let plain = try paper(d)
        #expect(plain["isUnsure"] as? Bool == false && plain["refittedSides"] == nil && plain["beforeRefit"] == nil)
        d.refittedSides = [3, 0]
        d.beforeRefit = .inset(0.2)
        d.isUnsure = true
        let refitted = try paper(d)
        #expect(refitted["refittedSides"] as? [Int] == [3, 0] && refitted["isUnsure"] as? Bool == true)
        #expect(refitted["beforeRefit"] is [String: Any])
    }
}

/// A sheet on a 270 × 360 picture: layers painted in order on a base colour. Coverage = the signed distance clamped to one
/// pixel; then a little light fall-off and ±2 noise. Keep in step with tools/paper_port/cases.py.
struct SheetScene: Sendable, CustomTestStringConvertible {
    typealias P = SIMD2<Double>
    typealias RGB = SIMD3<Double>

    enum Layer: Sendable {
        /// Convex polygon.
        case poly([P], RGB)
        /// Capsule: a stroke, a finger, an arm.
        case line(P, P, Double, RGB)
        /// Convex polygon that multiplies; its edge is `soft` px wide.
        case shade([P], Double, soft: Double)
        /// Every second band of `period` px along a direction gets the colour added.
        case stripes(P, Double, RGB)
    }

    static let width = 270, height = 360
    var name: String
    var back: RGB
    var layers: [Layer]
    /// Where the sheet is, and the outline to check.
    var sheet: Quad
    var start: Quad
    var changed: [Int] = []
    var hints: [Quad] = []
    var testDescription: String { name }

    init(_ name: String, _ back: RGB, _ layers: [Layer], _ sheet: [P], _ start: [P], _ changed: [Int] = [], hints: [[P]] = []) {
        self.name = name
        self.back = back
        self.layers = layers
        self.sheet = Self.quad(sheet)
        self.start = Self.quad(start)
        self.changed = changed
        self.hints = hints.map(Self.quad)
    }

    // MARK: Scenes

    static let paper = RGB(238, 235, 228), skin = RGB(196, 148, 122), knuckle = RGB(176, 128, 104)
    static let ink = RGB(40, 42, 50), red = RGB(204, 62, 58), blue = RGB(62, 104, 184), green = RGB(70, 150, 84)
    static let cloth = RGB(74, 82, 104), wood = RGB(168, 128, 92), desk = RGB(206, 203, 198)
    static let held: [P] = [P(70, 66), P(236, 48), P(250, 292), P(56, 284)]
    static let flat: [P] = [P(48, 70), P(224, 62), P(232, 300), P(40, 308)]
    static let tall: [P] = [P(150, 76), P(254, 66), P(260, 296), P(140, 306)]

    static let drawing: [Layer] = [
        .line(P(100, 190), P(100, 240), 2, ink), .line(P(100, 240), P(160, 242), 2, ink), .line(P(160, 242), P(162, 190), 2, ink),
        .line(P(94, 192), P(130, 150), 2.5, red), .line(P(130, 150), P(168, 190), 2.5, red),
        .line(P(196, 110), P(198, 112), 13, RGB(236, 186, 60)), .line(P(86, 262), P(214, 266), 2, green),
        .line(P(150, 100), P(100, 108), 1.5, blue), .line(P(180, 220), P(206, 240), 3, blue),
    ]
    static let flower: [Layer] = [
        .line(P(196, 190), P(200, 270), 2.5, green), .line(P(196, 176), P(197, 178), 15, red), .line(P(170, 110), P(230, 104), 2, blue),
        .line(P(200, 236), P(222, 220), 3, green), .line(P(168, 284), P(236, 280), 2, ink),
    ]
    static let handBehind: [Layer] = [
        .line(P(-10, 262), P(38, 196), 24, skin), .line(P(38, 196), P(62, 150), 20, skin), .line(P(52, 148), P(74, 128), 9, knuckle),
    ]
    static let thumb: [Layer] = [.line(P(40, 190), P(84, 172), 9, skin)]
    static let handOnCorner: [Layer] = [
        .line(P(-10, 372), P(40, 318), 26, skin), .line(P(40, 318), P(76, 284), 13, skin), .line(P(52, 322), P(92, 300), 9, knuckle),
    ]
    static let grain: [Layer] = [.stripes(P(0.08, 1), 7, RGB(-9, -8, -7)), .stripes(P(-0.05, 1), 23, RGB(-7, -7, -6))]
    static let veins: [Layer] = [
        .line(P(-20, 40), P(160, 380), 6, RGB(196, 195, 193)), .line(P(120, -20), P(300, 170), 4, RGB(190, 189, 188)),
        .line(P(-20, 210), P(290, 120), 3, RGB(194, 193, 191)),
    ]
    static let tiles: [Layer] = [.stripes(P(1, 0), 60, RGB(70, -20, -90)), .stripes(P(0, 1), 60, RGB(-60, 30, 40))]

    /// Vision's typical mistake is a corner that slid along the sheet's own edge onto the wrist or into the drawing.
    static let wrong: [SheetScene] = [
        SheetScene("cornerOnTheWrist", cloth, handBehind + [.poly(held, paper)] + drawing + thumb, held,
                   moved(held, a: P(-44, 4.8)), [3]),
        SheetScene("sideThroughTheDrawing", wood, grain + [.poly(held, paper)] + drawing + handOnCorner, held,
                   moved(held, d: P(46, 1.9)), [3]),
        SheetScene("cornerUnderTheHand", cloth, [.poly(held, paper)] + drawing + handOnCorner, held, moved(held, d: P(-34, 42)), [3, 2]),
        SheetScene("threeSides", cloth, handBehind + [.poly(held, paper)] + drawing + thumb, held,
                   moved(held, a: P(-40, 26), c: P(-4, -40)), [2, 0, 3]),
        SheetScene("farOffOnTheArm", cloth, [.line(P(-10, 20), P(150, 172), 24, skin), .poly(tall, paper)] + flower
                   + [.line(P(136, 176), P(168, 170), 8, skin)], tall, moved(tall, a: P(-112, 10)), [3]),
        SheetScene("toldByTheOtherDetector", cloth, [.line(P(-30, 150), P(110, 190), 40, skin), .poly(tall, paper)] + flower
                   + [.line(P(120, 196), P(168, 190), 8, skin)], tall, moved(tall, a: P(-112, 10), d: P(-106, 8)), [3], hints: [tall]),
        SheetScene("biggerThanThePhoto", wood, grain + [.poly([P(60, 50), P(330, 40), P(336, 330), P(48, 318)], paper)] + drawing,
                   [P(60, 50), P(270, 42.2), P(270, 327.3), P(48, 318)], [P(60, 50), P(236, 43.5), P(238, 326), P(48, 318)], [1]),
        SheetScene("drawnFrame", cloth, handBehind + [.poly(held, paper), .poly(inset(held, 14), ink), .poly(inset(held, 19), paper)]
                   + drawing + thumb, held, moved(held, a: P(-44, 4.8)), [3]),
    ]

    /// TL x, y, TR x, y, BR x, y, BL x, y from the Python reference.
    static let expected: [String: [Double]] = [
        "cornerOnTheWrist": [0.25738, 0.18195, 0.87396, 0.13179, 0.92583, 0.80979, 0.20580, 0.78751],
        "sideThroughTheDrawing": [0.25760, 0.18218, 0.87395, 0.13167, 0.92582, 0.80969, 0.20524, 0.78782],
        "cornerUnderTheHand": [0.25742, 0.18194, 0.87223, 0.13193, 0.92409, 0.80996, 0.20572, 0.78541],
        "threeSides": [0.25727, 0.18196, 0.87223, 0.13192, 0.92408, 0.80974, 0.20592, 0.78751],
        "farOffOnTheArm": [0.55352, 0.20970, 0.94069, 0.18182, 0.96291, 0.82076, 0.51665, 0.84861],
        "toldByTheOtherDetector": [0.55388, 0.20967, 0.94069, 0.18182, 0.96291, 0.82077, 0.51687, 0.84858],
        "biggerThanThePhoto": [0.22229, 0.13772, 1.00000, 0.11586, 1.00000, 0.90778, 0.17786, 0.88189],
        "drawnFrame": [0.25738, 0.18195, 0.87396, 0.13179, 0.92583, 0.80979, 0.20580, 0.78751],
    ]

    static let whiteOnWhite = SheetScene("whiteOnWhite", RGB(236, 234, 229), [.poly(flat, paper)] + drawing, flat,
                                         moved(flat, a: P(-30, 20)))

    static let right: [SheetScene] = [
        good("hand on the side", cloth, handBehind, held, paper, drawing + thumb),
        good("hand on a corner", wood, grain, held, paper, drawing + handOnCorner),
        good("white desk", desk, [.shade([P(40, 72), P(230, 64), P(240, 310), P(42, 316)], 0.93, soft: 8)], flat, paper, drawing),
        good("pale marble", RGB(222, 220, 216), veins, flat, paper, drawing),
        good("wooden table", wood, grain, flat, paper, drawing),
        good("play mat", RGB(120, 170, 190), tiles, flat, paper, drawing),
        good("dark shadow across", wood, grain, flat, paper,
             drawing + [.shade([P(-40, 180), P(300, 90), P(300, 420), P(-40, 420)], 0.55, soft: 2)]),
        good("drawn frame", wood, grain, flat, paper, [.poly(inset(flat, 9), ink), .poly(inset(flat, 14), paper)] + drawing),
        good("painted to the edge", wood, grain, flat, RGB(88, 140, 196), [
            .poly([P(43, 220), P(231, 214), P(232, 300), P(40, 308)], RGB(96, 160, 90)),
            .line(P(180, 110), P(182, 112), 18, RGB(240, 196, 70)), .line(P(70, 150), P(130, 146), 12, RGB(236, 238, 240)),
        ]),
        good("coloured paper", desk, [], flat, RGB(232, 178, 190), drawing),
    ]

    /// A right outline, half a pixel off.
    private static func good(_ name: String, _ back: RGB, _ under: [Layer], _ sheet: [P], _ colour: RGB, _ over: [Layer]) -> SheetScene {
        SheetScene(name, back, under + [.poly(sheet, colour)] + over, sheet, moved(sheet, a: P(0.5, 0.5), c: P(-0.5, 0.5)))
    }

    private static func moved(_ p: [P], a: P = .zero, c: P = .zero, d: P = .zero) -> [P] { [p[0] + a, p[1], p[2] + c, p[3] + d] }

    /// Each corner moved towards the middle along both axes.
    private static func inset(_ p: [P], _ d: Double) -> [P] {
        let c = (p[0] + p[1] + p[2] + p[3]) / 4
        return p.map { P($0.x + ($0.x < c.x ? d : -d), $0.y + ($0.y < c.y ? d : -d)) }
    }

    private static func quad(_ p: [P]) -> Quad {
        func n(_ q: P) -> NormPoint { NormPoint(x: q.x / Double(width), y: q.y / Double(height)) }
        return Quad(topLeft: n(p[0]), topRight: n(p[1]), bottomRight: n(p[2]), bottomLeft: n(p[3]))
    }

    /// The worst corner, in % of the long edge.
    static func percentOff(_ a: Quad, _ b: Quad) -> Double {
        zip(a.points, b.points).map { p, q in
            let dx = (p.x - q.x) * Double(width), dy = (p.y - q.y) * Double(height)
            return 100 * (dx * dx + dy * dy).squareRoot() / Double(height)
        }.max() ?? 0
    }

    // MARK: Painting

    func image() -> RGBA8Image {
        let W = Self.width, H = Self.height
        var px = [RGB](repeating: back, count: W * H)
        for layer in layers { Self.paint(layer, on: &px) }
        var img = RGBA8Image(width: W, height: H)
        var noise = 20261
        for y in 0..<H {
            for x in 0..<W {
                let fx: Double = 0.06 * (Double(x) + 0.5) / Double(W), fy: Double = 0.05 * (Double(y) + 0.5) / Double(H)
                let light: Double = 1 - fx - fy
                noise = (noise * 1_103_515_245 + 12345) % 2_147_483_648
                let n = Double(noise / 65536 % 5 - 2)
                let i = y * W + x
                for k in 0..<3 {
                    let v: Double = (px[i][k] * light + n + 0.5).rounded(.down)
                    img.pixels[i * 4 + k] = UInt8(min(255, max(0, v)))
                }
            }
        }
        return img
    }

    private static func paint(_ layer: Layer, on px: inout [RGB]) {
        switch layer {
        case let .stripes(d, period, c):
            for y in 0..<height {
                for x in 0..<width {
                    let along: Double = (Double(x) + 0.5) * d.x + (Double(y) + 0.5) * d.y
                    if Int((along / period).rounded(.down)) & 1 == 0 { px[y * width + x] += c }
                }
            }
        case let .line(a, b, r, c):
            let v = b - a, vv: Double = v.x * v.x + v.y * v.y
            each(pixelAround: [a, b], margin: r + 1) { x, y, i in
                let along: Double = (x - a.x) * v.x + (y - a.y) * v.y
                let t = min(1, max(0, along / vv))
                let dx: Double = x - (a.x + v.x * t), dy: Double = y - (a.y + v.y * t)
                let cover = min(1, max(0, 0.5 - ((dx * dx + dy * dy).squareRoot() - r)))
                if cover > 0 { px[i] = px[i] * (1 - cover) + c * cover }
            }
        case let .poly(p, c):
            let sides = edges(p)
            each(pixelAround: p, margin: 1) { x, y, i in
                let cover = min(1, max(0, 0.5 - distance(sides, x, y)))
                if cover > 0 { px[i] = px[i] * (1 - cover) + c * cover }
            }
        case let .shade(p, factor, soft):
            let sides = edges(p)
            each(pixelAround: p, margin: soft) { x, y, i in
                let cover = min(1, max(0, 0.5 - distance(sides, x, y) / soft))
                if cover > 0 { px[i] *= 1 - cover + cover * factor }
            }
        }
    }

    /// A point on each side and its outward unit normal.
    private static func edges(_ p: [P]) -> [(at: P, n: P)] {
        let c = (p[0] + p[1] + p[2] + p[3]) / 4
        return (0..<4).map { i in
            let a = p[i], b = p[(i + 1) % 4]
            var n = P(b.y - a.y, a.x - b.x)
            n /= (n.x * n.x + n.y * n.y).squareRoot()
            let inwards: Double = (c.x - a.x) * n.x + (c.y - a.y) * n.y
            return (a, inwards > 0 ? -n : n)
        }
    }

    /// Signed distance to a convex polygon, < 0 inside.
    private static func distance(_ sides: [(at: P, n: P)], _ x: Double, _ y: Double) -> Double {
        var out = -1e9
        for s in sides {
            let d: Double = (x - s.at.x) * s.n.x + (y - s.at.y) * s.n.y
            out = max(out, d)
        }
        return out
    }

    private static func each(pixelAround p: [P], margin: Double, _ body: (_ x: Double, _ y: Double, _ i: Int) -> Void) {
        let xs = p.map(\.x), ys = p.map(\.y)
        let x0 = max(0, Int(((xs.min() ?? 0) - margin).rounded(.down))), x1 = min(width - 1, Int(((xs.max() ?? 0) + margin).rounded(.up)))
        let y0 = max(0, Int(((ys.min() ?? 0) - margin).rounded(.down))), y1 = min(height - 1, Int(((ys.max() ?? 0) + margin).rounded(.up)))
        guard x0 <= x1, y0 <= y1 else { return }
        for y in y0...y1 { for x in x0...x1 { body(Double(x) + 0.5, Double(y) + 0.5, y * width + x) } }
    }
}
