import Foundation
import Testing
@testable import FridgeMuseum

/// fix/kind-tables: what a tilted pinhole camera (the 1× lens, `V16Scene.focal`) sees of a floor with boxes and cylinders
/// on it, so a table has legs and the floor shows under it, and a box has sides. Metres; x to the right, y away from the
/// camera, z up; the optical axis meets (0, 0, `aim`). The same rooms as `tools/kind_port/synth.py` (`Room`), used in
/// `check.py` ("fix/kind-tables").
struct Room {
    private enum Thing {
        case box(x: Double, y: Double, wide: Double, deep: Double, bottom: Double, top: Double)
        case cylinder(x: Double, y: Double, radius: Double, bottom: Double, top: Double)
    }

    let sin: Double
    let cos: Double
    let columns: Int
    let rows: Int
    private let eye: (x: Double, y: Double, z: Double)
    private var things: [Thing] = []

    /// `sin`: how steeply it looks down; `camera`: its height above the floor.
    init(sin: Double, camera: Double, aim: Double, columns: Int = 160, rows: Int = 120) {
        self.sin = sin
        cos = max(0, 1 - sin * sin).squareRoot()
        self.columns = columns
        self.rows = rows
        eye = (0, -(camera - aim) / sin * cos, camera)
    }

    mutating func box(_ x: Double, _ y: Double, _ wide: Double, _ deep: Double, from bottom: Double, to top: Double) {
        things.append(.box(x: x, y: y, wide: wide, deep: deep, bottom: bottom, top: top))
    }

    mutating func cylinder(_ x: Double, _ y: Double, radius: Double, from bottom: Double, to top: Double) {
        things.append(.cylinder(x: x, y: y, radius: radius, bottom: bottom, top: top))
    }

    /// A table in the middle: a 2.5 cm top, a 5 cm apron below it, four 3.5 cm legs.
    mutating func table(_ wide: Double, _ deep: Double, top: Double) {
        box(0, 0, wide, deep, from: top - 0.025, to: top)
        box(0, 0, wide - 0.06, deep - 0.06, from: top - 0.075, to: top - 0.025)
        for (i, j) in [(-1.0, -1.0), (-1, 1), (1, -1), (1, 1)] {
            box(i * (wide / 2 - 0.0475), j * (deep / 2 - 0.0475), 0.035, 0.035, from: 0, to: top - 0.025)
        }
    }

    /// A small chair: a 30 cm seat 28 cm high, its back (to 56 cm) on the side towards the camera.
    mutating func chair(_ x: Double, _ y: Double) {
        box(x, y, 0.30, 0.30, from: 0.26, to: 0.28)
        for (i, j) in [(-1.0, -1.0), (-1, 1), (1, -1), (1, 1)] { box(x + i * 0.13, y + j * 0.13, 0.03, 0.03, from: 0, to: 0.28) }
        box(x, y - 0.135, 0.30, 0.03, from: 0.28, to: 0.56)
    }

    /// Depth (Z) of what the ray through a normalized photo point meets first.
    private func depth(_ fx: Double, _ fy: Double) -> Double {
        let long = Double(max(columns, rows))
        let xn = (fx - 0.5) * (Double(columns) / long) / V16Scene.focal
        let yn = (fy - 0.5) * (Double(rows) / long) / V16Scene.focal
        // a ray is xn · right + yn · down + forward, so its parameter is the depth
        let dx = xn, dy = cos - yn * sin, dz = -sin - yn * cos
        var z = min(dz < -1e-6 ? -eye.z / dz : 40, 40)
        for thing in things {
            switch thing {
            case let .box(x, y, wide, deep, bottom, top):
                var near = 1e-3, far = 1e9
                for (o, d, lo, hi) in [(eye.x - x, dx, -wide / 2, wide / 2), (eye.y - y, dy, -deep / 2, deep / 2),
                                       (eye.z, dz, bottom, top)] {
                    let step = abs(d) < 1e-12 ? 1e-12 : d
                    let a = (lo - o) / step, b = (hi - o) / step
                    near = max(near, min(a, b))
                    far = min(far, max(a, b))
                }
                if far > near, near < z { z = near }
            case let .cylinder(x, y, radius, bottom, top):
                let ox = eye.x - x, oy = eye.y - y
                let a = dx * dx + dy * dy, b = 2 * (ox * dx + oy * dy), c = ox * ox + oy * oy - radius * radius
                let disc = b * b - 4 * a * c
                if disc > 0 {
                    let side = (-b - disc.squareRoot()) / (2 * a), h = eye.z + side * dz
                    if side > 0, h >= bottom, h <= top, side < z { z = side }
                }
                let lid = (top - eye.z) / (abs(dz) < 1e-12 ? 1e-12 : dz)
                let px = ox + lid * dx, py = oy + lid * dy
                if lid > 0, px * px + py * py <= radius * radius, lid < z { z = lid }
            }
        }
        return z
    }

    /// The depth map; `scale`: how long it reads (1.2 = 20 % long).
    func map(scale: Double = 1) -> DepthMap {
        SyntheticDepth.map(columns: columns, rows: rows, noise: 0.006, table: { x, y in 1 / (self.depth(x, y) * scale) })
    }

    /// A level rectangle's outline in the photo, cut at its edges.
    func outline(_ x: Double, _ y: Double, _ wide: Double, _ deep: Double, at z: Double, inset: Double = 0) -> Quad {
        func at(_ i: Double, _ j: Double) -> NormPoint {
            let vx = x + i * (wide / 2 - inset) - eye.x, vy = y + j * (deep / 2 - inset) - eye.y, vz = z - eye.z
            return V16Scene.project(vx, -vy * sin - vz * cos, vy * cos - vz * sin, columns, rows)
        }
        return Quad(topLeft: at(-1, 1), topRight: at(1, 1), bottomRight: at(1, -1), bottomLeft: at(-1, -1)).clampedToUnit()
    }
}

/// fix/kind-tables: a whole children's table in the photo is a table, whatever the outline.
struct KindV17Tests {
    typealias K = KindClassifier

    /// Children's tables, 42–52 cm high.
    static let tables: [(wide: Double, deep: Double, top: Double)] = [(0.55, 0.40, 0.42), (0.60, 0.40, 0.45), (0.63, 0.48, 0.52)]
    /// Standing (the camera 1.30 m up, 53° down) and crouching (60 cm above the top, 74° down); the whole table shows.
    static func room(standing: Bool, over top: Double) -> Room {
        standing ? Room(sin: 0.8, camera: 1.30, aim: top) : Room(sin: 0.96, camera: top + 0.60, aim: top)
    }

    static func judge(_ map: DepthMap, _ outline: Quad?, trusted: Bool = false) -> KindSuggestion {
        K.classify(depth: map, paperQuad: outline, outlineTrusted: trusted)
    }

    /// The bug: a drawing on a 55–63 cm table, all of the table in the photo. The detector's outline was the table top, or
    /// the drawing (an A4 sheet is under 5 % of the photo from standing height; the ring of an 八開 sheet is mostly the
    /// floor), or there was none — and the table read as a 45 cm tall craft: 勞作 0.92, switched (1.5 and 1.6.0). Depth
    /// has no verdict now, also when it reads 20 % short or long, and a 勞作 capture isn't switched to 畫作 either.
    @Test(arguments: [0.8, 1.0, 1.2])
    func drawingOnAWholeChildrensTable(scale: Double) {
        for t in Self.tables {
            for standing in [true, false] {
                var room = Self.room(standing: standing, over: t.top)
                room.table(t.wide, t.deep, top: t.top)
                let map = room.map(scale: scale)
                let top = room.outline(0, 0, t.wide, t.deep, at: t.top, inset: 0.01)
                let eightK = room.outline(0, 0, 0.39, 0.27, at: t.top)
                let a4 = room.outline(0, 0, 0.297, 0.21, at: t.top)
                for (name, outline, trusted) in [("table top", top, false), ("八開", eightK, false), ("八開 Vision", eightK, true),
                                                 ("A4", a4, false), ("none", nil, false)] as [(String, Quad?, Bool)] {
                    let s = Self.judge(map, outline, trusted: trusted)
                    let tag = "\(t.wide)×\(t.deep)×\(t.top) \(standing ? "standing" : "crouching") ×\(scale) \(name): \(s.short)"
                    #expect(s.action(current: .flat) == .keep, "\(tag)")
                    if !trusted { #expect(s.action(current: .craft) != .switchTo(.flat), "\(tag)") }
                    #expect(!K.flatRenderSkipsOutline(s), "\(tag)")
                }
            }
        }
    }

    /// What the card and the render see: the detector's outline on the table top is a table top (the render looks for the
    /// sheet on it, `ImageProcessor.sheetOnTable`); on the sheet it stays the sheet. The numbers are the port's.
    @Test func tableUnderTheOutlineOrInTheMiddle() {
        var room = Self.room(standing: true, over: 0.45)
        room.table(0.60, 0.40, top: 0.45)
        let map = room.map()
        let top = Self.judge(map, room.outline(0, 0, 0.60, 0.40, at: 0.45, inset: 0.01))
        #expect(top.kind == nil && top.reason == "outlineDisagrees")
        #expect(abs((top.scores.tableTopHeight ?? 0) - 0.5533) < 0.003)   // (along the ray)
        #expect(top.scores.tableTopBySize && !top.scores.tableInMiddle)
        #expect(top.scores.lines.contains { $0.contains("table ~45cm high, ~60×41cm") && $0.contains("under the outline") })
        for outline in [nil, room.outline(0, 0, 0.297, 0.21, at: 0.45)] {
            let s = Self.judge(map, outline)
            #expect(s.kind == nil && s.reason == "onTable" && s.scores.tableInMiddle && s.scores.tableTopHeight == nil)
            #expect(K.needsImageCues(s))
            #expect(s.scores.lines.contains { $0.contains("in the middle of the photo") })
        }
        for s in [top, Self.judge(map, nil)] {
            #expect(abs((s.scores.tableHeight ?? 0) - 0.450) < 0.002, "\(s.scores.tableHeight ?? 0)")
            #expect(abs((s.scores.tableLong ?? 0) - 0.599) < 0.004, "\(s.scores.tableLong ?? 0)")
            #expect(abs((s.scores.tableShort ?? 0) - 0.407) < 0.004, "\(s.scores.tableShort ?? 0)")
            #expect(abs((s.scores.tableSolid ?? 1) - 0.157) < 0.02, "\(s.scores.tableSolid ?? 1)")
        }
        // an 八開 sheet on a smaller, higher table: 6 % of the photo, its ring mostly the floor
        var small = Self.room(standing: true, over: 0.52)
        small.table(0.55, 0.40, top: 0.52)
        let eightK = small.outline(0, 0, 0.39, 0.27, at: 0.52)
        #expect(eightK.area >= 0.05)
        let sheet = Self.judge(small.map(), eightK)
        #expect(sheet.kind == nil && !sheet.scores.tableInMiddle && sheet.scores.tableTopHeight == nil)
        #expect(abs((sheet.scores.tableHeight ?? 0) - 0.52) < 0.005 && abs((sheet.scores.tableLong ?? 0) - 0.55) < 0.01)
        #expect(!sheet.scores.lines.contains { $0.contains("no table") })
    }

    /// A 70 × 45 cm coffee table: 1.6.0 knew it only when the detector's outline was the table top itself (and read right).
    @Test func coffeeTableWhateverTheOutline() {
        var room = Room(sin: 0.8, camera: 1.30, aim: 0.42)
        room.table(0.70, 0.45, top: 0.42)
        for scale in [0.8, 1.2] {
            let map = room.map(scale: scale)
            for outline in [room.outline(0, 0, 0.70, 0.45, at: 0.42, inset: 0.01), room.outline(0, 0, 0.297, 0.21, at: 0.42), nil] {
                let s = Self.judge(map, outline)
                #expect(s.action(current: .flat) == .keep && s.action(current: .craft) != .switchTo(.flat), "×\(scale): \(s.short)")
            }
        }
    }

    /// The height is straight up from the floor: along the ray (`objectTopHeight`) a 25 cm box seen at 45° floats as far
    /// as a 42 cm table from above read 20 % short. And what shows below its near side tells a box from a table.
    @Test func levelSurfaceMeasuresStraightUp() throws {
        for sin in [0.7071, 0.8] {
            for (isBox, height) in [(true, 0.25), (false, 0.42)] {
                var room = Room(sin: sin, camera: 1.30, aim: height)
                if isBox { room.box(0, 0, 0.60, 0.45, from: 0, to: height) } else { room.table(0.60, 0.45, top: height) }
                let map = room.map(), q = room.outline(0, 0, 0.60, 0.45, at: height, inset: 0.01)
                let all = Array(0..<(map.width * map.height))
                func at(_ i: Int) -> (Double, Double) {
                    ((Double(i % map.width) + 0.5) / Double(map.width), (Double(i / map.width) + 0.5) / Double(map.height))
                }
                let margin = all.filter { let (x, y) = at($0); return x < 0.12 || x > 0.88 || y < 0.12 || y > 0.88 }
                let inside = all.filter { let (x, y) = at($0); return q.containsNormalized(x: x, y: y) }
                let floor = try #require(TablePlane.fit(map, points: margin)).plane
                let s = try #require(K.levelSurface(map, points: inside, floor: floor, focal: K.assumedFocal))
                #expect(abs(s.height - height) < 0.005, "\(sin) \(s.height)")
                #expect(abs(s.long - 0.60) < 0.02 && abs(s.short - 0.45) < 0.03, "\(sin) \(s.long)×\(s.short)")
                let solid = try #require(s.solid)
                #expect(isBox ? solid > 0.95 : solid < 0.35, "\(sin) \(solid)")
                #expect(K.isTable(s) == !isBox)
            }
        }
    }

    /// Cardboard-box crafts of a table's size stay crafts, depth reading 20 % short to 20 % long: 勞作 0.92, switched as in
    /// 1.5 (the 60 × 45 × 25 cm one read 20 % long was a table in 1.6.0), from straight above and from standing height.
    @Test(arguments: [0.8, 1.0, 1.2])
    func boxCraftsStayCrafts(scale: Double) {
        func scaled(_ m: DepthMap) -> DepthMap {
            DepthMap(width: m.width, height: m.height, disparity: m.disparity.map { $0 > 0 ? Float(Double($0) / scale) : 0 })
        }
        for (w, l, tall, dist) in [(0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80), (0.30, 0.30, 0.18, 0.35), (0.35, 0.35, 0.20, 0.40)] {
            let b = V16Scene.boxFromAbove(width: w, length: l, tall: tall, top: dist)
            let s = Self.judge(scaled(b.map), b.outline)
            #expect(s.kind == .craft && s.reason == "tall" && abs(s.confidence - 0.92) < 1e-9, "\(w)×\(l) ×\(scale): \(s.short)")
            #expect(s.action(current: .flat) == .switchTo(.craft) && s.scores.tableHeight == nil, "\(w)×\(l) ×\(scale)")
        }
        for (w, l, tall) in [(0.55, 0.40, 0.20), (0.60, 0.45, 0.25), (0.35, 0.35, 0.25)] {
            var room = Self.room(standing: true, over: tall)
            room.box(0, 0, w, l, from: 0, to: tall)
            let map = room.map(scale: scale)
            for outline in [room.outline(0, 0, w, l, at: tall, inset: 0.01), nil] {
                let s = Self.judge(map, outline)
                #expect(s.kind == .craft && s.action(current: .flat) == .switchTo(.craft), "\(w)×\(l)×\(tall) ×\(scale): \(s.short)")
                #expect(s.scores.tableHeight == nil)
            }
        }
    }

    /// A box craft as high and as big as a table (≥ 32 cm, ≥ 38 cm) isn't switched any more, but asked about: its sides are
    /// solid down to the floor. From straight above they don't show and nobody can tell it from a table: no verdict.
    @Test func bigBoxesAreAskedAbout() {
        for (w, l, tall) in [(0.55, 0.40, 0.35), (0.60, 0.45, 0.40)] {
            var room = Self.room(standing: true, over: tall)
            room.box(0, 0, w, l, from: 0, to: tall)
            let map = room.map()
            for outline in [room.outline(0, 0, w, l, at: tall, inset: 0.01), nil] {
                let s = Self.judge(map, outline)
                #expect(s.kind == .craft && s.reason == "boxOrTable" && s.action(current: .flat) == .suggest(.craft), "\(s.short)")
                #expect(s.action(current: .craft) == .keep && (s.scores.tableSolid ?? 0) >= K.solidSides)
            }
            var above = Room(sin: 0.999, camera: 1.45, aim: tall)
            above.box(0, 0, w, l, from: 0, to: tall)
            let s = Self.judge(above.map(), nil)
            #expect(s.kind == nil && s.reason == "onTable" && s.scores.tableSolid == nil, "\(s.short)")
        }
        // a lower top of 65–75 cm is a table only when it is seen to be open underneath…
        var low = Room(sin: 0.8, camera: 1.30, aim: 0.30)
        low.table(0.70, 0.45, top: 0.30)
        #expect(Self.judge(low.map(), low.outline(0, 0, 0.70, 0.45, at: 0.30, inset: 0.01)).action(current: .flat) == .keep)
        var block = Room(sin: 0.8, camera: 1.30, aim: 0.30)
        block.box(0, 0, 0.70, 0.45, from: 0, to: 0.30)
        #expect(Self.judge(block.map(), block.outline(0, 0, 0.70, 0.45, at: 0.30, inset: 0.01)).action(current: .flat) == .switchTo(.craft))
        // …and a low folding table (a box craft's size and height, the floor shows under it) is asked about, not switched
        for (w, l, tall) in [(0.60, 0.40, 0.27), (0.60, 0.45, 0.30)] {
            var folding = Room(sin: 0.8, camera: 1.30, aim: tall)
            folding.table(w, l, top: tall)
            let map = folding.map()
            for (outline, trusted, want) in [(folding.outline(0, 0, w, l, at: tall, inset: 0.01), false, KindAction.suggest(.craft)),
                                             (nil, false, .suggest(.craft)), (folding.outline(0, 0, 0.297, 0.21, at: tall), true, .keep)]
                as [(Quad?, Bool, KindAction)] {
                let s = Self.judge(map, outline, trusted: trusted)
                #expect(s.action(current: .flat) == want, "\(w)×\(l)×\(tall) \(trusted): \(s.short)")
            }
        }
        // …and so is one too narrow for a table as high as that (a high stool; or a doll's house open to the front)
        var stool = Room(sin: 0.8, camera: 1.45, aim: 0.70)
        stool.table(0.40, 0.40, top: 0.70)
        let narrow = Self.judge(stool.map(), nil)
        #expect(narrow.reason == "boxOrTable" && narrow.action(current: .flat) == .suggest(.craft), "stool: \(narrow.short)")
    }

    /// A craft really standing on a children's table still switches — on its own verdict now, not the table's.
    @Test func craftsOnAChildrensTableStillSwitch() {
        let puts: [(String, (inout Room, Double) -> Void)] = [
            ("15 cm puppet", { $0.cylinder(0.05, 0.03, radius: 0.035, from: $1, to: $1 + 0.15) }),
            ("25 cm puppet", { $0.cylinder(0.05, 0.03, radius: 0.045, from: $1, to: $1 + 0.25) }),
            ("bricks", { $0.box(0.03, 0, 0.20, 0.15, from: $1, to: $1 + 0.15) }),
        ]
        for (name, put) in puts {
            for t in Self.tables.prefix(2) {
                var room = Self.room(standing: true, over: t.top)
                room.table(t.wide, t.deep, top: t.top)
                put(&room, t.top)
                let map = room.map()
                for outline in [room.outline(0, 0, t.wide, t.deep, at: t.top, inset: 0.01), nil] {
                    let s = Self.judge(map, outline)
                    #expect(s.kind == .craft && s.reason == "tall" && s.action(current: .flat) == .switchTo(.craft),
                            "\(name) on \(t.wide)×\(t.deep): \(s.short)")
                    #expect(s.scores.tableHeight != nil && s.action(current: .craft) == .keep, "\(name)")
                }
            }
        }
        // a cardboard castle almost as big as the table: its own flat top (38 cm) isn't taken for the table
        var castle = Self.room(standing: true, over: 0.42)
        castle.table(0.55, 0.40, top: 0.42)
        castle.box(0, 0, 0.38, 0.30, from: 0.42, to: 0.67)
        for outline in [castle.outline(0, 0, 0.55, 0.40, at: 0.42, inset: 0.01), nil] {
            let s = Self.judge(castle.map(), outline)
            #expect(s.action(current: .flat) == .switchTo(.craft), "castle: \(s.short)")
        }
        // a big block on the near corner hides that corner and half the top: it may as well stand beside the table — asked
        var corner = Self.room(standing: true, over: 0.42)
        corner.table(0.55, 0.40, top: 0.42)
        corner.box(-0.15, -0.08, 0.25, 0.25, from: 0.42, to: 0.62)
        for outline in [corner.outline(0, 0, 0.55, 0.40, at: 0.42, inset: 0.01), nil] {
            let s = Self.judge(corner.map(), outline)
            #expect(s.action(current: .flat) == .suggest(.craft) && s.scores.besideTable >= K.besideShare, "corner: \(s.short)")
        }
        // crouching, the table fills the middle: 1.6.0 only asked (`slab`), and knowing the table never makes it surer
        var near = Self.room(standing: false, over: 0.45)
        near.table(0.60, 0.40, top: 0.45)
        near.cylinder(0.05, 0.03, radius: 0.035, from: 0.45, to: 0.60)
        #expect(Self.judge(near.map(), nil).action(current: .flat) == .suggest(.craft))
    }

    /// A table that high is longer: the flat top of a cardboard castle that hides its table (seen from above: 67 cm up, 38 cm
    /// long) is none, nor is a 40 × 30 × 60 cm cardboard robot on the floor — both switch as in 1.6.0, depth reading 20 %
    /// short to 20 % long. A 60 × 40 cm desk 70 cm high is a table.
    @Test(arguments: [0.8, 1.0, 1.2])
    func narrowForItsHeightIsNoTable(scale: Double) {
        var castle = Room(sin: 0.999, camera: 1.45, aim: 0.42)
        castle.table(0.55, 0.40, top: 0.42)
        castle.box(0, 0, 0.38, 0.30, from: 0.42, to: 0.67)
        var robot = Room(sin: 0.8, camera: 1.30, aim: 0.60)
        robot.box(0, 0, 0.40, 0.30, from: 0, to: 0.60)
        let crafts: [(name: String, map: DepthMap, outline: Quad)] = [
            ("castle", castle.map(scale: scale), castle.outline(0, 0, 0.55, 0.40, at: 0.42, inset: 0.01)),
            ("robot", robot.map(scale: scale), robot.outline(0, 0, 0.40, 0.30, at: 0.60, inset: 0.01)),
        ]
        for craft in crafts {
            for outline in [craft.outline, nil] {
                let s = Self.judge(craft.map, outline)
                #expect(s.kind == .craft && s.action(current: .flat) == .switchTo(.craft), "\(craft.name) ×\(scale): \(s.short)")
                #expect(s.scores.tableHeight == nil, "\(craft.name) ×\(scale)")
            }
        }
        var desk = Room(sin: 0.8, camera: 1.45, aim: 0.70)
        desk.table(0.60, 0.40, top: 0.70)
        let map = desk.map(scale: scale)
        for outline in [desk.outline(0, 0, 0.60, 0.40, at: 0.70, inset: 0.01), desk.outline(0, 0, 0.297, 0.21, at: 0.70), nil] {
            let s = Self.judge(map, outline)
            #expect(s.kind == nil && s.scores.tableHeight != nil, "desk ×\(scale): \(s.short)")
        }
    }

    /// Things beside the table (a chair's back, a child) don't stand on it; something tall beside the drawing on it (a cup)
    /// only asks, when an outline says where the drawing is; a box craft on it under its own outline still switches.
    @Test func whatStandsBesideTheTableOrTheDrawing() {
        let t = Self.tables[1]
        let puts: [(String, (inout Room) -> Void)] = [
            ("chair in front", { $0.chair(0, -t.deep / 2 - 0.12) }),
            ("chairs at the sides", { $0.chair(-t.wide / 2 - 0.16, 0); $0.chair(t.wide / 2 + 0.16, 0.05) }),
            ("child", { $0.cylinder(t.wide / 2 + 0.16, 0.02, radius: 0.13, from: 0, to: 0.95) }),
        ]
        for (name, put) in puts {
            var room = Self.room(standing: true, over: t.top)
            room.table(t.wide, t.deep, top: t.top)
            put(&room)
            let map = room.map()
            for outline in [room.outline(0, 0, t.wide, t.deep, at: t.top, inset: 0.01), room.outline(0, 0, 0.297, 0.21, at: t.top), nil] {
                let s = Self.judge(map, outline)
                #expect(s.action(current: .flat) != .switchTo(.craft), "\(name): \(s.short)")
            }
        }
        var cup = Self.room(standing: true, over: t.top)
        cup.table(t.wide, t.deep, top: t.top)
        cup.cylinder(0.20, 0.06, radius: 0.035, from: t.top, to: t.top + 0.10)
        var craft = Self.room(standing: true, over: t.top)
        craft.table(t.wide, t.deep, top: t.top)
        craft.box(0, 0, 0.25, 0.20, from: t.top, to: t.top + 0.15)
        let cupMap = cup.map(), craftMap = craft.map()
        for trusted in [false, true] {
            let drawing = Self.judge(cupMap, cup.outline(-0.06, 0, 0.297, 0.21, at: t.top), trusted: trusted)
            #expect(drawing.action(current: .flat) == .suggest(.craft), "cup, \(trusted): \(drawing.short)")
            let box = Self.judge(craftMap, craft.outline(0, 0, 0.23, 0.18, at: t.top + 0.15), trusted: trusted)
            #expect(box.action(current: .flat) == .switchTo(.craft), "box craft, \(trusted): \(box.short)")
        }
    }
}
