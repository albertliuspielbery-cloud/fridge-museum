import Foundation
import Testing
@testable import FridgeMuseum

/// 1.6 (fix/v16-kind): scenes built through a pinhole camera, so an outline's real size is known. The lens is
/// `KindClassifier.assumedFocal` (focal length / long side of the frame: the 1× camera, 24 mm equivalent), the one the
/// classifier assumes when the photo doesn't say. Same scenes as `tools/kind_port/synth.py` (`box_from_above`,
/// `coffee_table`) and `check.py` ("1.6").
enum V16Scene {
    typealias S = SyntheticDepth
    static let focal = KindClassifier.assumedFocal

    /// Normalized photo point → the ray's X/Z, Y/Z (principal point in the middle, square pixels).
    static func ray(_ x: Double, _ y: Double, _ w: Int, _ h: Int) -> (Double, Double) {
        let L = Double(max(w, h))
        return ((x - 0.5) * (Double(w) / L) / focal, (y - 0.5) * (Double(h) / L) / focal)
    }

    static func project(_ X: Double, _ Y: Double, _ Z: Double, _ w: Int, _ h: Int) -> NormPoint {
        let L = Double(max(w, h))
        return NormPoint(x: 0.5 + X / Z * focal / (Double(w) / L), y: 0.5 + Y / Z * focal / (Double(h) / L))
    }

    /// A cardboard-box craft `width` × `length` (across x, along y), `tall` metres, seen from straight above: its top
    /// `top` metres from the camera, the table `top + tall`, its centre `shift` metres left of the optical axis. The
    /// detector's outline sits on its top, 1 cm in from the edges, cut at the photo's edges.
    static func boxFromAbove(width: Double, length: Double, tall: Double, top: Double, shift: Double = 0,
                             columns: Int = 120, rows: Int = 160) -> (map: DepthMap, outline: Quad) {
        let map = S.map(columns: columns, rows: rows, noise: 0.004, table: { _, _ in 1 / (top + tall) }, height: { x, y in
            let (xn, yn) = V16Scene.ray(x, y, columns, rows)
            return abs(xn * top + shift) <= width / 2 && abs(yn * top) <= length / 2 ? tall : 0
        })
        let hx = width / 2 - 0.01, hy = length / 2 - 0.01
        let q = Quad(topLeft: project(-hx - shift, -hy, top, columns, rows),
                     topRight: project(hx - shift, -hy, top, columns, rows),
                     bottomRight: project(hx - shift, hy, top, columns, rows),
                     bottomLeft: project(-hx - shift, hy, top, columns, rows))
        return (map, q.clampedToUnit())
    }

    /// A `long` × `deep` table top `legs` high, the camera `camera` above the floor pitched down (`sin`, `cos`), the
    /// table centred on the optical axis, its long side across the (landscape) photo. `things(u, v)`: extra height on
    /// the top (u across, v away from the camera, metres from its centre). Returns the map, the detector's outline on
    /// the top (1 cm in) and where a rectangle (u0, v0, u1, v1) of the top lands in the photo.
    static func coffeeTable(sin: Double, cos: Double, camera: Double, legs: Double = 0.42, long: Double = 0.70,
                            deep: Double = 0.45, columns: Int = 160, rows: Int = 120,
                            things: @escaping (Double, Double) -> Double = { _, _ in 0 },
                            floorThings: ((Double, Double) -> Double)? = nil)
        -> (map: DepthMap, outline: Quad, place: (Double, Double, Double, Double) -> Quad) {
        let ht = camera - legs
        let z0 = ht / sin
        let zf0 = camera / sin
        func floorDisparity(_ x: Double, _ y: Double) -> Double {
            let (_, yn) = V16Scene.ray(x, y, columns, rows)
            return (cos * yn + sin) / camera
        }
        let map = S.map(columns: columns, rows: rows, noise: 0.006, table: floorDisparity, height: { x, y in
            let (xn, yn) = V16Scene.ray(x, y, columns, rows)
            let den = cos * yn + sin
            guard den > 0 else { return 0 }
            let z = ht / den
            let u = z * xn
            let v = -z * yn * sin + (z - z0) * cos
            guard abs(u) <= long / 2, abs(v) <= deep / 2 else {
                guard let floorThings else { return 0 }
                let zf = camera / den
                return floorThings(zf * xn, -zf * yn * sin + (zf - zf0) * cos)
            }
            return 1 / floorDisparity(x, y) - z + things(u, v)
        })
        func place(_ u0: Double, _ v0: Double, _ u1: Double, _ v1: Double) -> Quad {
            func at(_ u: Double, _ v: Double) -> NormPoint { V16Scene.project(u, -v * sin, z0 + v * cos, columns, rows) }
            return Quad(topLeft: at(u0, v1), topRight: at(u1, v1), bottomRight: at(u1, v0), bottomLeft: at(u0, v0))
        }
        return (map, place(-long / 2 + 0.01, -deep / 2 + 0.01, long / 2 - 0.01, deep / 2 - 0.01).clampedToUnit(), place)
    }

    /// A dome craft standing on the floor (for `floorThings`), as the 1.6 review's scenes model it.
    static func floorDome(_ fu: Double, _ fv: Double, r: Double = 0.12, top: Double = 0.25, sin: Double)
        -> (Double, Double) -> Double {
        { u, v in
            let rr = ((u - fu) * (u - fu) + (v - fv) * (v - fv)).squareRoot() / r
            return rr < 1 ? top * (1 - rr * rr).squareRoot() / max(0.3, sin) : 0
        }
    }

    /// A dome on the table top (for `things`).
    static func tableDome(_ cu: Double, _ cv: Double, r: Double, top: Double) -> (Double, Double) -> Double {
        { u, v in
            let rr = ((u - cu) * (u - cu) + (v - cv) * (v - cv)).squareRoot() / r
            return rr < 1 ? top * (1 - rr * rr).squareRoot() : 0
        }
    }

    /// 2 cm of magazines at the table's right end.
    static func magazines(_ u: Double, _ v: Double) -> Double { (0.22...0.33).contains(u) && (-0.12...0.1).contains(v) ? 0.02 : 0 }

    /// …and a 12 cm craft standing next to the middle.
    static func craftAndMagazines(_ u: Double, _ v: Double) -> Double {
        let rr = ((u - 0.08) * (u - 0.08) + v * v).squareRoot() / 0.1
        return magazines(u, v) + (rr < 1 ? 0.12 * (1 - rr * rr).squareRoot() : 0)
    }

    /// Standing (camera 1.30 m, 53° down) and crouching (1.02 m, 74° down).
    static let views: [(name: String, sin: Double, cos: Double, camera: Double)] = [
        ("standing", 0.8, 0.6, 1.30), ("crouching", 0.96, 0.28, 1.02),
    ]
}

struct KindV16Tests {
    typealias S = SyntheticDepth

    /// The 12/10 round-6 trade-off: a 16–20 cm cardboard-box craft (~30 cm across) seen from straight above, its top
    /// under the detector's outline and filling ≥ 40 % of the photo, was "furniture-sized" — a table top — and judged
    /// on its own (flat) top; the middle of the photo disagreed: no switch, no question. Its real size is ~30 cm now
    /// (the outline 1 cm in: 28 cm): an object's top, so it switches, and the flat preview doesn't warp to it.
    @Test func bigBoxFromAboveSwitches() {
        for (w, l, tall, top) in [(0.30, 0.30, 0.18, 0.35), (0.30, 0.30, 0.16, 0.35), (0.30, 0.30, 0.20, 0.35),
                                  (0.30, 0.40, 0.18, 0.40)] {
            let scene = V16Scene.boxFromAbove(width: w, length: l, tall: tall, top: top)
            let tag = "\(w)×\(l) \(tall)"
            #expect(scene.outline.area >= KindClassifier.tableTopArea, "\(tag)")
            let s = KindClassifier.classify(depth: scene.map, paperQuad: scene.outline, outlineTrusted: false)
            #expect(s.scores.tableTopHeight == nil && s.scores.outlineOnObject, "\(tag)")
            #expect(s.kind == .craft && s.reason == "tall" && s.action(current: .flat) == .switchTo(.craft), "\(tag)")
            #expect(abs((s.scores.outlineLong ?? 0) - (max(w, l) - 0.02)) < 0.02, "\(tag)")
            #expect(abs((s.scores.outlineShort ?? 0) - (min(w, l) - 0.02)) < 0.02, "\(tag)")
            #expect(s.scores.lines.contains { $0.contains("no table") }, "\(tag)")
            #expect(KindClassifier.flatRenderSkipsOutline(s), "\(tag)")
        }
    }

    /// Known trade-off, as in 1.5: a box running off the photo's edge shows only part of itself (here ~28 × 21 cm),
    /// and so does a coffee table cut by the edge — such an outline stays a table top.
    @Test func boxRunningOffThePhotoIsStillATableTop() {
        let scene = V16Scene.boxFromAbove(width: 0.30, length: 0.30, tall: 0.18, top: 0.35, shift: 0.12)
        let s = KindClassifier.classify(depth: scene.map, paperQuad: scene.outline, outlineTrusted: false)
        #expect(s.scores.tableTopHeight != nil)
        #expect((s.scores.outlineLong ?? 1) < KindClassifier.tableTopSpan)
        #expect(s.action(current: .flat) == .keep)
    }

    /// A 70 × 45 cm coffee table, all of it in the photo, ~68 × 43 cm: a table top. From standing height it covers
    /// 13 % of the photo — a table top by its size alone (`tableTopBySize`, ≥ `tableTopBigSpan`; 1.5: an object's top,
    /// switched to 勞作); crouching (47 %) by round 6's rule. Both keep the middle-of-photo cross-check (coordinator's
    /// call): the middle sees the table → no verdict, nothing switched or asked by depth, the photo's cues decide. A
    /// craft standing on it still switches; the A4 drawing's own outline lies flat on it (the render straightens that
    /// one: `ImageProcessor.sheetOnTable`).
    @Test func coffeeTableIsATableTop() {
        for view in V16Scene.views {
            let scene = V16Scene.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera, things: V16Scene.magazines)
            let s = KindClassifier.classify(depth: scene.map, paperQuad: scene.outline, outlineTrusted: false)
            let bySize = scene.outline.area < KindClassifier.tableTopArea
            #expect(s.scores.tableTopBySize == bySize, "\(view.name)")
            #expect(s.kind == nil && s.reason == "outlineDisagrees" && s.scores.planeSource == "top", "\(view.name)")
            #expect(!s.scores.crossCheck.isEmpty, "\(view.name)")
            #expect(s.action(current: .flat) == .keep && s.action(current: .craft) == .keep, "\(view.name)")
            #expect((s.scores.tableTopHeight ?? 0) >= KindClassifier.tableTopHeight, "\(view.name)")
            #expect(!s.scores.outlineOnObject, "\(view.name)")
            #expect(abs((s.scores.outlineLong ?? 0) - 0.68) < 0.03 && abs((s.scores.outlineShort ?? 0) - 0.43) < 0.03,
                    "\(view.name)")
            #expect(s.scores.lines.contains { $0.contains("a table top") && $0.contains("×") }, "\(view.name)")
            #expect(!KindClassifier.flatRenderSkipsOutline(s), "\(view.name)")

            let drawing = scene.place(-0.20, -0.105, 0.097, 0.105)
            if drawing.area >= 0.05 {   // (from standing the A4 is under 5 % of the photo: no outline the check uses)
                let sheet = KindClassifier.classify(depth: scene.map, paperQuad: drawing, outlineTrusted: false)
                #expect(sheet.kind != .craft && KindClassifier.floatBand(sheet.scores) == nil, "\(view.name)")
                #expect(sheet.scores.fallback.isEmpty && sheet.scores.tableTopHeight == nil, "\(view.name)")
            }

            let withCraft = V16Scene.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera,
                                                 things: V16Scene.craftAndMagazines)
            let c = KindClassifier.classify(depth: withCraft.map, paperQuad: withCraft.outline, outlineTrusted: false)
            #expect(c.kind == .craft && c.action(current: .flat) == .switchTo(.craft), "\(view.name)")
            #expect(c.scores.tableTopHeight != nil, "\(view.name)")
        }
    }

    /// Round 6's coffee table (card 2, off the photo's edge) is a table top by its size too (~95 cm), and stays flat.
    @Test func round6CoffeeTableBySize() {
        let s = KindClassifier.classify(depth: Round6Scene.livingRoom, paperQuad: Round6Scene.tableSheet, outlineTrusted: false)
        #expect(s.kind == .flat && s.action(current: .flat) == .keep)
        #expect((s.scores.outlineLong ?? 0) >= KindClassifier.tableTopSpan)
    }

    /// The lens: the photo's EXIF (24 mm here, the same as the assumed 1× camera) gives the same answer; the size needs
    /// a metric plane at the corners — depth in other units has none (and no floating height either: no table rule).
    @Test func outlineSizeNeedsTheLensAndMetricDepth() {
        let scene = V16Scene.coffeeTable(sin: 0.8, cos: 0.6, camera: 1.30)
        let photo = PhotoInfo(pixelWidth: 4032, pixelHeight: 3024, focal35mm: 24)
        let a = KindClassifier.classify(depth: scene.map, paperQuad: scene.outline, outlineTrusted: false, photo: photo)
        let b = KindClassifier.classify(depth: scene.map, paperQuad: scene.outline, outlineTrusted: false)
        #expect(a.scores.outlineLong == b.scores.outlineLong && a.scores.tableTopHeight != nil)
        let all = Array(0..<(scene.map.width * scene.map.height))
        let size = KindClassifier.outlineSize(scene.map, quad: scene.outline, points: all, focal: KindClassifier.assumedFocal)
        #expect(size != nil)
        let scaled = DepthMap(width: scene.map.width, height: scene.map.height, disparity: scene.map.disparity.map { $0 * 100 })
        #expect(KindClassifier.outlineSize(scaled, quad: scene.outline, points: all, focal: KindClassifier.assumedFocal) == nil)
        #expect(KindClassifier.outlineSize(scene.map, quad: scene.outline, points: all, focal: 0) == nil)
    }

    /// A lens twice as long — the photo's EXIF says 48 mm, or (no EXIF) the depth calibration says so — halves the size
    /// of the same box seen from straight above (its corners at one distance).
    @Test func outlineSizeFollowsTheLens() {
        var box = V16Scene.boxFromAbove(width: 0.30, length: 0.30, tall: 0.18, top: 0.35)
        let base = KindClassifier.classify(depth: box.map, paperQuad: box.outline, outlineTrusted: false)
        let tele = PhotoInfo(pixelWidth: 4032, pixelHeight: 3024, focal35mm: 48)
        let byPhoto = KindClassifier.classify(depth: box.map, paperQuad: box.outline, outlineTrusted: false, photo: tele)
        box.map.focalOverLongSide = KindClassifier.assumedFocal * 2
        let byMap = KindClassifier.classify(depth: box.map, paperQuad: box.outline, outlineTrusted: false)
        let long = base.scores.outlineLong ?? 0
        #expect(long > 0.25)
        for s in [byPhoto, byMap] {
            #expect(abs((s.scores.outlineLong ?? 0) - long / 2) < 0.002)
            #expect(abs((s.scores.outlineShort ?? 0) - (base.scores.outlineShort ?? 0) / 2) < 0.002)
        }
    }

    /// Re-review of 1.6: depth can read 6–20 % short. A drawing on a 55–63 cm children's table filling ≥ 40 % of the
    /// photo then measured under 50 cm and was switched to 勞作 (1.5 left it); with `tableTopSpan` 40 cm it isn't. The
    /// 30 × 30 and 35 × 35 box crafts still switch with depth reading 20 % short to 20 % long.
    @Test func depthScaleErrorsKeepTablesAndBoxes() {
        func scaled(_ m: DepthMap, _ k: Double) -> DepthMap {
            DepthMap(width: m.width, height: m.height, disparity: m.disparity.map { $0 > 0 ? Float(Double($0) / k) : 0 })
        }
        for (long, deep, legs, camera) in [(0.55, 0.40, 0.45, 0.90), (0.60, 0.40, 0.46, 0.95), (0.63, 0.46, 0.50, 1.02)] {
            let t = V16Scene.coffeeTable(sin: 0.96, cos: 0.28, camera: camera, legs: legs, long: long, deep: deep)
            #expect(t.outline.area >= KindClassifier.tableTopArea, "\(long)")
            let s = KindClassifier.classify(depth: scaled(t.map, 0.8), paperQuad: t.outline, outlineTrusted: false)
            #expect(s.action(current: .flat) != .switchTo(.craft), "\(long)×\(deep): \(s.short)")
        }
        for (w, l) in [(0.30, 0.30), (0.35, 0.35)] {
            let b = V16Scene.boxFromAbove(width: w, length: l, tall: 0.18, top: 0.35)
            for k in [0.8, 0.9, 1.0, 1.1, 1.2] {
                let s = KindClassifier.classify(depth: scaled(b.map, k), paperQuad: b.outline, outlineTrusted: false)
                #expect(s.kind == .craft && s.action(current: .flat) == .switchTo(.craft), "\(w)×\(l) ×\(k): \(s.short)")
            }
        }
    }

    /// Review of 1.6 (NO-GO): with the middle-of-photo cross-check gone on every table top, a flat 0.80–0.90 there
    /// switched 勞作 captures to 畫作 — a craft standing on the floor beside a whole coffee table, a 2–5 cm dome on it, a
    /// table running off the photo with a craft on the floor in front, 55–60 cm box crafts taken for tables. A 勞作
    /// capture is never switched to 畫作 by a table top now, and the 55–60 cm boxes (25–26 % of the photo, inside it)
    /// are crafts again, exactly as in 1.5.
    @Test func reviewCounterexamplesNeverSwitchACraftToFlat() {
        typealias V = V16Scene
        var scenes: [(String, DepthMap, Quad)] = []
        for view in V.views {
            for (fu, fv) in [(0.55, 0.0), (0.0, -0.45), (0.45, -0.35)] {
                let c = V.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera,
                                      floorThings: V.floorDome(fu, fv, sin: view.sin))
                scenes.append(("floor craft \(view.name) \(fu),\(fv)", c.map, c.outline))
            }
            for (top, r) in [(0.02, 0.05), (0.03, 0.05), (0.05, 0.08)] {
                let c = V.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera, things: V.tableDome(0, 0, r: r, top: top))
                scenes.append(("dome \(top) \(view.name)", c.map, c.outline))
            }
            let off = V.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera, long: 3.0,
                                    floorThings: V.floorDome(0, -0.5, sin: view.sin))
            scenes.append(("off the sides \(view.name)", off.map, off.outline))
        }
        for (w, l, tall, top) in [(0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80), (0.55, 0.40, 0.20, 0.50)] {
            let b = V.boxFromAbove(width: w, length: l, tall: tall, top: top)
            scenes.append(("box \(w)×\(l)×\(tall) @\(top)", b.map, b.outline))
        }
        for (name, map, outline) in scenes {
            let s = KindClassifier.classify(depth: map, paperQuad: outline, outlineTrusted: false)
            #expect(s.action(current: .craft) != .switchTo(.flat), "\(name): \(s.short)")
        }
        // the 55–60 cm boxes under 40 % of the photo: as in 1.5 (an object's top, craft 0.92, switched)
        for (w, l, tall, top) in [(0.55, 0.40, 0.20, 0.70), (0.60, 0.45, 0.25, 0.80)] {
            let b = V.boxFromAbove(width: w, length: l, tall: tall, top: top)
            #expect(b.outline.area < KindClassifier.tableTopArea)
            let s = KindClassifier.classify(depth: b.map, paperQuad: b.outline, outlineTrusted: false)
            #expect(s.kind == .craft && s.reason == "tall" && abs(s.confidence - 0.92) < 1e-9, "\(w)")
            #expect(s.scores.tableTopHeight == nil && s.scores.outlineOnObject, "\(w)")
            #expect(s.action(current: .flat) == .switchTo(.craft), "\(w)")
            #expect((s.scores.outlineLong ?? 0) >= KindClassifier.tableTopSpan
                    && (s.scores.outlineLong ?? 1) < KindClassifier.tableTopBigSpan, "\(w)")
        }
        // coordinator's call: a whole coffee table with a 2–5 cm dome on it, captured as 畫作, is never a sure flat
        for view in V.views {
            for (top, r) in [(0.02, 0.05), (0.03, 0.05), (0.05, 0.08)] {
                let c = V.coffeeTable(sin: view.sin, cos: view.cos, camera: view.camera, things: V.tableDome(0, 0, r: r, top: top))
                let s = KindClassifier.classify(depth: c.map, paperQuad: c.outline, outlineTrusted: false)
                #expect(!(s.kind == .flat && s.confidence >= KindSuggestion.switchConfidence), "\(view.name) \(top): \(s.short)")
                #expect(s.action(current: .craft) != .switchTo(.flat))
            }
        }
        // a round-6 table top (off the photo's sides) with nothing on it: flat, but a 勞作 capture is only asked
        let bare = V.coffeeTable(sin: 0.96, cos: 0.28, camera: 1.02, long: 3.0)
        let t = KindClassifier.classify(depth: bare.map, paperQuad: bare.outline, outlineTrusted: false)
        #expect(t.kind == .flat && t.scores.tableTopHeight != nil && !t.scores.tableTopBySize)
        #expect(t.action(current: .craft) == .suggest(.flat) && t.action(current: .flat) == .keep)
    }
}
