import Foundation

/// fix/paper-hand: checks a found paper outline side by side and refits a side that does not lie on the sheet's edge.
///
/// With the sheet in one hand, Vision's document outline is often right on three corners and wrong on one — it slid onto
/// the wrist (that side leaves the sheet) or into the drawing (the side cuts through it) — and its confidence does not
/// tell.
///
/// 1. Every side is unrolled (`Strip`: 48 scanlines on the 360 px planes). An edge *piece* is a step that runs along the
///    side over ±3 scanlines with one sign and is a narrow local maximum. A side's `quality`: the share of it with a
///    piece under it (paper inside, something else or a clear step outside), averaged with its longest unbroken run.
/// 2. A side with pieces under ≥ 80 % of its length, or of quality ≥ 0.6, is never touched, so a good outline stays bit
///    for bit what it was.
/// 3. Otherwise straight lines are collected: the pieces' own votes up to 30 % of the side's length / 32° away, lines
///    through a good corner turned by up to 42° (the other corner may be far off, on an arm), and the matching sides of
///    the other detectors' outlines (`hints`). Each is scored by its own quality, the old side's, whether what lies
///    beyond it still is paper (a line of text, a drawn frame, a shadow's edge), whether the neighbours' edges run
///    exactly to the new corners, its distance and the sheet's proportions.
/// 4. The best line over all sides replaces its side when it is clearly better (`Candidate.isAcceptable`); then
///    everything is checked again (at most once per side). A hand hides part of an edge: the rest still gives the line.
///
/// Pure and deterministic. Reference with the same steps and numbers: tools/paper_port/sides.py (before / after table:
/// tools/paper_port/evaluate.py).
enum PaperSides {
    typealias P = SIMD2<Double>
    typealias Colour = SIMD3<Double>

    struct Result: Sendable, Equatable {
        var quad: Quad
        /// Replaced sides in the order they were replaced (0 top, 1 right, 2 bottom, 3 left).
        var changed: [Int] = []
        /// A side is still not on an edge (nothing clearly better was found): the corners may be off.
        var isUnsure = false
        /// Quality of each side before / after; -1: on the frame's edge, not measured.
        var before: [Double] = []
        var after: [Double] = []
    }

    // MARK: Constants (tools/paper_port/sides.py `P`)

    /// Scanlines per side, over the part of it between `low` and `high` (its ends belong to the neighbours too).
    static let scanlines = 48
    static let low = 0.04, high = 0.96
    /// An edge piece spans ± this many scanlines.
    static let halfPiece = 3
    /// Columns beyond a strip's search range, and the range of a check.
    static let margin = 6, near = 9
    static let checkSlopes: [Double] = [-0.12, -0.06, 0, 0.06, 0.12]
    static let voteSlopes = 6
    /// A side turned about its good end: ± steps of 0.1 (42°); px that end may still move.
    static let turnSlopes = 9, hinge = 12

    /// Smallest step of a piece (sum of the three channels; a shadowless white-on-white paper edge ≈ 5–9).
    static let minStep = 3.0
    /// |mean step| / mean |step| over the piece; and how far it stands above what is 4 px further (a shading doesn't).
    static let coherent = 0.72, peak = 1.4
    /// Pixels from the line that still count as under it (a sheet held in the air is bent).
    static let shift = 3
    /// Same paint / paper: chroma within `chroma`, brightness −55 % … +35 %.
    static let chroma = 11.0, darker = 0.55, brighter = 0.35
    /// Pieces under this much of a side: never touched / trusted as a neighbour / teaches the colours.
    static let keep = 0.8, trusted = 0.6, teach = 0.5
    /// Nor is a side of this quality touched: only what clearly is not on an edge. A side that stays below it makes the
    /// outline unsure.
    static let bad = 0.6
    /// A side with fewer visible scanlines lies on the frame's edge.
    static let visibleShare = 0.3
    /// Search: share of the longer of the side and the next one (at most that share of the image's long edge); degrees.
    static let range = 0.3, angle = 32.0
    /// A line is taken when its score is ≥ `accept`, its quality `gain` above the old side's, and not when the neighbours
    /// agree with it less than `veto` while more than `vetoBeyond` of what lies behind it still looks like paper; beyond
    /// a distance of `farAway` (share of the search range) the neighbours must not disagree at all (≥ 0.5).
    static let accept = 0.0, gain = 0.3, veto = 0.25, vetoBeyond = 0.35, farAway = 0.7
    /// A side of at least this quality (nearly on an edge) goes to an acceptable line closer than `close`, if there is one.
    static let almost = 0.45, close = 0.1
    /// Score = constant + Σ weight × (new quality, old quality, paper beyond, neighbours, proportions, distance): logistic
    /// fit on the outlines Vision really gives for 1200 synthetic photos (tools/paper_port, paper-eval on a Mac runner).
    static let scoreConstant = -0.41
    static let weightNew = 0.73, weightOld = -0.36, weightBeyond = -0.42, weightNeighbours = 0.09
    static let weightProportions = 0.13, weightDistance = -0.155

    @inline(__always) static func along(_ j: Int) -> Double {
        low + (high - low) * (Double(j) + 0.5) / Double(scanlines)
    }
    @inline(__always) static func iround(_ x: Double) -> Int { Int((x + 0.5).rounded(.down)) }
    @inline(__always) static func ramp(_ x: Double, _ a: Double, _ b: Double) -> Double { ((x - a) / (b - a)).clamped(0, 1) }
    @inline(__always) static func size(_ c: Colour) -> Double { abs(c.x) + abs(c.y) + abs(c.z) }
    @inline(__always) static func dist(_ a: P, _ b: P) -> Double { PaperDetector.dist(a, b) }

    /// Unit normal of a → b that points away from `centre`.
    static func outwards(_ a: P, _ b: P, _ centre: P) -> P {
        var n = P(b.y - a.y, a.x - b.x)
        let length = dist(n, .zero)
        n /= (length > 0 ? length : 1)
        return (((a + b) / 2 - centre) * n).sum() < 0 ? -n : n
    }

    /// ImageOps.feature in Double: brightness and two chroma axes scaled up in the dark.
    @inline(__always) static func feature(_ c: Colour) -> Colour {
        let L: Double = (c.x + c.y + c.z) / 3
        let s: Double = 90 / (L + 25)
        let yb: Double = ((c.x + c.y) / 2 - c.z) * s
        return Colour(L * 0.35, (c.x - c.y) * s, yb)
    }

    // MARK: Entry point

    /// `quad`: TL, TR, BR, BL normalized; `planes`: of the 360 px detection image; `hints`: the other detectors' outlines
    /// (each of their sides is only one more line to try).
    static func refit(_ quad: Quad, planes: PaperDetector.Planes, hints: [Quad] = []) -> Result {
        let w = planes.w, h = planes.h
        guard w > 8, h > 8, quad.isConvex else { return Result(quad: quad) }
        func pixels(_ quad: Quad) -> [P] { quad.points.map { P($0.x * Double(w), $0.y * Double(h)) } }
        var q = pixels(quad)
        let told = hints.filter(\.isConvex).map(pixels)
        let area0 = PaperDetector.polyArea(q)
        var (sides, colours) = measure(q, planes)
        var result = Result(quad: quad)
        result.before = sides.map { $0.isMeasured ? $0.quality : -1 }
        while result.changed.count < 4, colours.paper != nil {
            var best: (side: Int, candidate: Candidate, quad: [P])?
            for k in 0..<4 where !result.changed.contains(k) && sides[k].isMeasured && sides[k].share < keep && sides[k].quality < bad {
                var found = candidates(q, k, sides, colours, planes, told)
                if let border = frameLine(q, k, sides, colours, planes) { found.append(border) }
                for c in choices(found, old: sides[k].quality) where best == nil || c.score > best!.candidate.score {
                    var nq = q
                    nq[k] = c.corners.0
                    nq[(k + 1) % 4] = c.corners.1
                    let ratio = PaperDetector.polyArea(nq) / max(1, area0)
                    if PaperDetector.normalize(nq, w, h, shrink: 1).isConvex, ratio > 0.4, ratio < 1.8 { best = (k, c, nq) }
                }
            }
            guard let b = best else { break }
            result.changed.append(b.side)
            // never seen, but the fine adjustment must not leave a twisted outline
            let settled = settle(b.quad, b.side, planes)
            q = PaperDetector.normalize(settled, w, h, shrink: 1).isConvex ? settled : b.quad
            (sides, colours) = measure(q, planes)
        }
        result.after = sides.map { $0.isMeasured ? $0.quality : -1 }
        result.isUnsure = sides.contains { $0.isMeasured && $0.quality < bad }
        if !result.changed.isEmpty { result.quad = PaperDetector.normalize(q, w, h, shrink: 1) }
        return result
    }

    /// The check alone: does a side of the outline lie on no edge?
    static func isUnsure(_ quad: Quad, planes: PaperDetector.Planes) -> Bool {
        guard planes.w > 8, planes.h > 8, quad.isConvex else { return false }
        let q = quad.points.map { P($0.x * Double(planes.w), $0.y * Double(planes.h)) }
        return measure(q, planes).sides.contains { $0.isMeasured && $0.quality < bad }
    }

    /// The four sides' evidence, and the colours of the paper and of what surrounds it.
    static func measure(_ q: [P], _ planes: PaperDetector.Planes) -> (sides: [Evidence], colours: Colours) {
        let c = q.reduce(P.zero, +) / 4
        let strips = (0..<4).map { Strip(planes, q[$0], q[($0 + 1) % 4], centre: c, reach: near) }
        let checks = strips.map { $0.check() }
        let colours = Colours(strips, checks)
        return (zip(strips, checks).map { Evidence($0, $1, colours) }, colours)
    }

    // MARK: Strip

    /// The surroundings of the line a → b unrolled: `colour[j · width + i]` at scanline j, i − i0 px outwards.
    struct Strip {
        let a: P, b: P, n: P
        let length: Double
        /// Pixels between two scanlines.
        let spacing: Double
        let reach: Int, i0: Int, width: Int
        var colour: [Colour]
        var inFrame: [Bool]
        /// Outer − inner side of a column (0 where one of them lies outside the frame: `seen` = 0), and its size.
        var step: [Colour], energy: [Double], seen: [Double]

        /// Mean of the two samples 2–3 px inside / outside cell k.
        @inline(__always) func inner(_ k: Int) -> Colour { (colour[k - 2] + colour[k - 3]) / 2 }
        @inline(__always) func outer(_ k: Int) -> Colour { (colour[k + 2] + colour[k + 3]) / 2 }

        init(_ pl: PaperDetector.Planes, _ a: P, _ b: P, centre: P, reach: Int) {
            self.a = a
            self.b = b
            self.reach = reach
            let outwards = PaperSides.outwards(a, b, centre)
            n = outwards
            length = PaperSides.dist(a, b)
            spacing = length * (PaperSides.high - PaperSides.low) / Double(PaperSides.scanlines)
            let middle = reach + PaperSides.margin, W = 2 * middle + 1, N = PaperSides.scanlines
            i0 = middle
            width = W
            let w = pl.w, h = pl.h
            let maxX = Double(w) - 1.001, maxY = Double(h) - 1.001, right = Double(w) - 1.5, bottom = Double(h) - 1.5
            var inFrame = [Bool](repeating: false, count: N * W)
            colour = [Colour](unsafeUninitializedCapacity: N * W) { colour, count in
                count = N * W
                inFrame.withUnsafeMutableBufferPointer { inFrame in
                    pl.R.withUnsafeBufferPointer { R in
                        pl.G.withUnsafeBufferPointer { G in
                            pl.B.withUnsafeBufferPointer { B in
                                for j in 0..<N {
                                    let p0 = a + (b - a) * PaperSides.along(j)
                                    for i in 0..<W {
                                        let p = p0 + outwards * Double(i - middle)
                                        inFrame[j * W + i] = p.x >= 0.5 && p.y >= 0.5 && p.x <= right && p.y <= bottom
                                        let x = min(maxX, max(0, p.x)), y = min(maxY, max(0, p.y))
                                        let xi = Int(x), yi = Int(y), fx = x - Double(xi), fy = y - Double(yi), k = yi * w + xi
                                        let c00 = Colour(Double(R[k]), Double(G[k]), Double(B[k]))
                                        let c10 = Colour(Double(R[k + 1]), Double(G[k + 1]), Double(B[k + 1]))
                                        let c01 = Colour(Double(R[k + w]), Double(G[k + w]), Double(B[k + w]))
                                        let c11 = Colour(Double(R[k + w + 1]), Double(G[k + w + 1]), Double(B[k + w + 1]))
                                        let above = c00 * (1 - fx) + c10 * fx
                                        let below = c01 * (1 - fx) + c11 * fx
                                        colour[j * W + i] = above * (1 - fy) + below * fy
                                    }
                                }
                            }
                        }
                    }
                }
            }
            self.inFrame = inFrame
            step = [Colour](repeating: .zero, count: N * W)
            energy = [Double](repeating: 0, count: N * W)
            seen = energy
            for j in 0..<N {
                for k in (j * W + 3)..<(j * W + W - 3) where inFrame[k - 3] && inFrame[k + 3] {
                    let d = outer(k) - inner(k)
                    step[k] = d
                    energy[k] = PaperSides.size(d)
                    seen[k] = 1
                }
            }
        }

        /// Edge pieces along `slope` (px / px against the side) in some columns of every scanline: `strength` = size of the
        /// mean signed step over ±3 scanlines, `isEdge` = a narrow, coherent local maximum of it.
        struct Pieces {
            /// First column of each scanline, and cells per scanline.
            var first: [Int], count: Int
            var isEdge: [Bool]
            var strength: [Double]
            @inline(__always) func edge(_ j: Int, _ i: Int) -> Bool { isEdge[j * count + i - first[j]] }
            @inline(__always) func at(_ j: Int, _ i: Int) -> Double { strength[j * count + i - first[j]] }
        }

        /// `columns`: the first and last column wanted per scanline (inside the strip).
        func pieces(slope: Double, columns: [ClosedRange<Int>]) -> Pieces {
            let N = PaperSides.scanlines, W = width, half = PaperSides.halfPiece
            let drift = (-half...half).map { PaperSides.iround(slope * Double($0) * spacing) }
            let C = columns.reduce(0) { max($0, $1.count) }
            var isEdge = [Bool](repeating: false, count: N * C), strength = [Double](repeating: 0, count: N * C)
            // one scanline at a time, 4 columns of padding for the comparisons beyond the strip's ends
            withUnsafeTemporaryAllocation(of: Colour.self, capacity: W) { sum in
                withUnsafeTemporaryAllocation(of: Double.self, capacity: 3 * W + 8) { buffer in
                    let size = UnsafeMutableBufferPointer(rebasing: buffer[0..<W])
                    let hits = UnsafeMutableBufferPointer(rebasing: buffer[W..<(2 * W)])
                    let value = UnsafeMutableBufferPointer(rebasing: buffer[(2 * W)...])
                    step.withUnsafeBufferPointer { step in
                        energy.withUnsafeBufferPointer { energy in
                            seen.withUnsafeBufferPointer { seen in
                                for j in 0..<N {
                                    let want = columns[j]
                                    let lo = max(0, want.lowerBound - 4), hi = min(W - 1, want.upperBound + 4)
                                    for i in lo...hi {
                                        sum[i] = .zero
                                        size[i] = 0
                                        hits[i] = 0
                                    }
                                    for t in 0...(2 * half) where j + t >= half && j + t - half < N {
                                        let d = drift[t], row = (j + t - half) * W + d
                                        let from = max(lo, -d), to = min(hi, W - 1 - d)
                                        guard from <= to else { continue }
                                        for i in from...to {
                                            sum[i] += step[row + i]
                                            size[i] += energy[row + i]
                                            hits[i] += seen[row + i]
                                        }
                                    }
                                    for i in max(-4, want.lowerBound - 4)...min(W + 3, want.upperBound + 4) { value[i + 4] = 0 }
                                    for i in lo...hi where hits[i] >= 4 && seen[j * W + i] > 0 {
                                        value[i + 4] = PaperSides.size(sum[i] / hits[i])
                                        size[i] /= hits[i]
                                    }
                                    let row = j * C - want.lowerBound
                                    for i in want {
                                        let m = value[i + 4]
                                        strength[row + i] = m
                                        isEdge[row + i] = m >= PaperSides.minStep && m >= PaperSides.coherent * size[i]
                                            && m >= value[i + 3] && m >= value[i + 5] && m >= value[i + 2] && m >= value[i + 6]
                                            && m >= PaperSides.peak * min(value[i], value[i + 8])
                                    }
                                }
                            }
                        }
                    }
                }
            }
            return Pieces(first: columns.map(\.lowerBound), count: C, isEdge: isEdge, strength: strength)
        }

        /// Per scanline: an edge piece ≤ `shift` px from the line, its strength, and whether the scanline is visible.
        struct Check {
            var on: [Bool], strength: [Double], visible: [Bool]
            var visibleCount: Int
            var share: Double
        }

        func check() -> Check {
            let N = PaperSides.scanlines, sh = PaperSides.shift
            var on = [Bool](repeating: false, count: N), strength = [Double](repeating: 0, count: N)
            let columns = [ClosedRange<Int>](repeating: (i0 - sh)...(i0 + sh), count: N)
            for slope in PaperSides.checkSlopes {
                let p = pieces(slope: slope, columns: columns)
                for j in 0..<N {
                    for i in (i0 - sh)...(i0 + sh) where p.edge(j, i) {
                        on[j] = true
                        strength[j] = max(strength[j], p.at(j, i))
                    }
                }
            }
            let visible = (0..<N).map { self.seen[$0 * width + i0] > 0 }
            var seen = 0, hits = 0
            for j in 0..<N {
                on[j] = on[j] && visible[j]
                if visible[j] { seen += 1 }
                if on[j] { hits += 1 }
            }
            return Check(on: on, strength: strength, visible: visible, visibleCount: seen,
                         share: Double(hits) / Double(max(1, seen)))
        }
    }

    // MARK: Colours

    /// < 1: the same paint / paper.
    @inline(__always) static func difference(_ f: Colour, _ c: Colour) -> Double {
        let dx = f.y - c.y, dy = f.z - c.z
        let hue = (dx * dx + dy * dy).squareRoot() / chroma
        let r = f.x / max(1, c.x)
        return max(hue, r < 1 ? (1 - r) / darker : (r - 1) / brighter)
    }

    /// Colours covering most of the samples, the densest first until 88 % are covered: white paper needs one or two (a
    /// finger on its edge stays out), paint up to the edge up to six.
    struct Palette {
        var colours: [Colour] = []
        var share = 0.0

        init(_ f: [Colour]) {
            var left = [Bool](repeating: true, count: f.count)
            var open = f.count
            let stride = max(1, f.count / 64)
            while colours.count < 6, Double(open) > 0.12 * Double(f.count) {
                var best = 0, centre = -1
                var i = 0
                while i < f.count {
                    if left[i] {
                        var k = 0
                        for m in 0..<f.count where left[m] && PaperSides.difference(f[m], f[i]) < 0.6 { k += 1 }
                        if k > best { best = k; centre = i }
                    }
                    i += stride
                }
                if best == 0 || Double(best) < 0.06 * Double(f.count) { break }
                var sum = Colour.zero
                for m in 0..<f.count where left[m] && PaperSides.difference(f[m], f[centre]) < 0.6 { sum += f[m] }
                let c = sum / Double(best)
                colours.append(c)
                for m in 0..<f.count where left[m] && PaperSides.difference(f[m], c) < 1 {
                    left[m] = false
                    open -= 1
                }
            }
            share = 1 - Double(open) / Double(max(1, f.count))
        }

        func distance(_ f: Colour) -> Double {
            var m = 1e9
            for c in colours { m = min(m, PaperSides.difference(f, c)) }
            return m
        }
    }

    /// What the sides with an edge under them teach: the paper (just inside them) and the background (just outside).
    struct Colours {
        var paper: Palette?
        var back: Palette?
        /// Weight of a colour neither knows: some when much of the sheet's margin is painted, none on white paper.
        var unknown = 0.0

        init(_ strips: [Strip], _ checks: [Strip.Check]) {
            var inside: [Colour] = [], outside: [Colour] = []
            for (s, c) in zip(strips, checks) {
                guard Double(c.visibleCount) >= PaperSides.visibleShare * Double(PaperSides.scanlines), c.share >= PaperSides.teach
                else { continue }
                for d in [-3, -5, -8] {
                    for j in 0..<PaperSides.scanlines where c.on[j] { inside.append(PaperSides.feature(s.colour[j * s.width + s.i0 + d])) }
                }
                for d in [3, 6, 9] {
                    for j in 0..<PaperSides.scanlines where c.on[j] && s.inFrame[j * s.width + s.i0 + d] {
                        outside.append(PaperSides.feature(s.colour[j * s.width + s.i0 + d]))
                    }
                }
            }
            if inside.count >= 20 {
                let p = Palette(inside)
                if !p.colours.isEmpty { paper = p }
            }
            if outside.count >= 20 { back = Palette(outside) }
            if let p = paper { unknown = 0.7 * ((0.95 - p.share) / 0.35).clamped(0, 1) }
        }

        /// 0…1: how well a strip fits the inside of a side (`f`: its colour; `d`: its distance to the paper's colours).
        func inside(_ f: Colour, _ d: Double) -> Double {
            var k = 1 - PaperSides.ramp(d, 1, 2.5)
            if unknown > 0, k < unknown, let back, back.distance(f) >= 1 { k = unknown }
            return k
        }
    }

    // MARK: Evidence

    struct Evidence {
        /// Share of the visible side with an edge piece under it.
        var share: Double
        /// The same, each scanline weighted by what lies inside (paper) and outside (something else, or a clear step).
        var good: Double
        /// Longest run of pieces (gaps of ≤ 2 scanlines allowed) as a share of the visible side.
        var run: Double
        var quality: Double { (good + run) / 2 }
        /// false: (mostly) on the frame's edge.
        var isMeasured: Bool
        var isTrusted: Bool { isMeasured && share >= PaperSides.trusted }
        /// Per scanline: a piece under it, a piece with paper inside (0…1), and is it visible.
        var on: [Bool]
        var paperEdge: [Double]
        var visible: [Bool]

        init(_ s: Strip, _ c: Strip.Check, _ colours: Colours) {
            let N = PaperSides.scanlines
            share = c.share
            on = c.on
            visible = c.visible
            isMeasured = Double(c.visibleCount) >= PaperSides.visibleShare * Double(N)
            paperEdge = [Double](repeating: 0, count: N)
            var sum = 0.0
            for j in 0..<N where c.on[j] {
                guard let paper = colours.paper else {
                    paperEdge[j] = 1
                    sum += 1
                    continue
                }
                let k = j * s.width + s.i0
                let fi = PaperSides.feature(s.inner(k)), fo = PaperSides.feature(s.outer(k))
                let di = min(paper.distance(fi), paper.distance(PaperSides.feature(s.colour[k - 5])),
                             paper.distance(PaperSides.feature(s.colour[k - 6])))
                let dq = max(paper.distance(fo), paper.distance(PaperSides.feature(s.colour[k + 5])))
                paperEdge[j] = colours.inside(fi, di)
                sum += paperEdge[j] * max(PaperSides.ramp(dq, 0.6, 1.2), PaperSides.ramp(c.strength[j], 8, 32))
            }
            let n = Double(max(1, c.visibleCount))
            good = sum / n
            var best = 0, current = 0, gap = 0
            for j in 0..<N where c.visible[j] {
                if c.on[j] {
                    current += 1 + gap
                    gap = 0
                    best = max(best, current)
                } else if current > 0 {
                    gap += 1
                    if gap > 2 { current = 0; gap = 0 }
                }
            }
            run = Double(best) / n
        }
    }

    // MARK: Candidates

    struct Candidate {
        var score: Double
        /// The side's two new corners (px).
        var corners: (P, P)
        var new: Double, old: Double
        var beyond: Double?, neighbours: Double?
        var distance: Double, proportions: Double

        init(corners: (P, P), new: Double, old: Double, beyond: Double?, neighbours: Double?, distance: Double,
             proportions: Double) {
            self.corners = corners
            self.new = new
            self.old = old
            self.beyond = beyond
            self.neighbours = neighbours
            self.distance = distance
            self.proportions = proportions
            var s: Double = PaperSides.scoreConstant + PaperSides.weightNew * new + PaperSides.weightOld * old
            s += PaperSides.weightBeyond * (beyond ?? 0.3) + PaperSides.weightNeighbours * (neighbours ?? 0.5)
            s += PaperSides.weightProportions * proportions + PaperSides.weightDistance * distance
            score = s
        }

        var isAcceptable: Bool {
            let agree = neighbours ?? 0.5
            return score >= PaperSides.accept && new - old >= PaperSides.gain
                && !(agree < PaperSides.veto && (beyond ?? 0.3) > PaperSides.vetoBeyond)
                && !(agree < 0.5 && distance > PaperSides.farAway)
        }
    }

    /// The lines that may replace a side of quality `old`.
    static func choices(_ found: [Candidate], old: Double) -> [Candidate] {
        let all = found.filter(\.isAcceptable)
        let beside = old >= almost ? all.filter { $0.distance < close } : []
        return beside.isEmpty ? all : beside
    }

    /// How sheet-like the outline is (`aspectScore`), 0 when it is not convex.
    static func proportions(_ q: [P], _ w: Int, _ h: Int) -> Double {
        let n = PaperDetector.normalize(q, w, h, shrink: 1)
        guard n.isConvex else { return 0 }
        return PaperCandidateScoring.aspectScore(PaperCandidateScoring.sheetAspect(n, imageAspect: Double(w) / Double(h)))
    }

    /// Scored lines for side k (q[k] → q[k+1]).
    static func candidates(_ q: [P], _ k: Int, _ sides: [Evidence], _ colours: Colours, _ pl: PaperDetector.Planes,
                           _ hints: [[P]]) -> [Candidate] {
        guard let paper = colours.paper else { return [] }
        let L = Double(max(pl.w, pl.h)), c = q.reduce(P.zero, +) / 4
        let prev = (k + 3) % 4, next = (k + 1) % 4, far = (k + 2) % 4
        let a = q[k], b = q[next]
        let R = iround(min(range * L, max(10, range * max(dist(a, b), dist(q[next], q[far])))))
        let s = Strip(pl, a, b, centre: c, reach: R)
        var lines = vote(s, paper, colours).map { (strip: s, line: $0) }
        let told = hintLines(s, hints)
        if !told.isEmpty || sides[prev].isTrusted || sides[next].isTrusted {
            let reach = Int(((Double(turnSlopes) + 0.5) * 0.1 * s.length).rounded(.up)) + hinge
            let wide = Strip(pl, a, b, centre: c, reach: reach)
            if sides[prev].isTrusted { lines += turned(wide, aboutEnd: false, paper, colours).map { (wide, $0) } }
            if sides[next].isTrusted { lines += turned(wide, aboutEnd: true, paper, colours).map { (wide, $0) } }
            lines += told.filter { abs($0.0) + abs($0.1) > 8 }.map { (wide, $0) }
        }
        let here = proportions(q, pl.w, pl.h), limit = max(2.2 * Double(R), s.length)
        var out: [Candidate] = [], tried: [(Double, Double)] = []
        for (strip, line) in lines {
            let (x, y) = polish(strip, line.0, line.1)
            // two starting lines often end on the same edge
            guard !tried.contains(where: { abs(x - $0.0) + abs(y - $0.1) < 0.5 }) else { continue }
            tried.append((x, y))
            let na = a + s.n * x, nb = b + s.n * y
            guard let ca = PaperDetector.lineIntersection(na, nb, q[prev], q[k]),
                  let cb = PaperDetector.lineIntersection(na, nb, q[next], q[far]),
                  dist(ca, a) <= limit, dist(cb, b) <= limit, dist(ca, cb) >= 20,
                  // the neighbours keep their direction and ≥ 40 % of their length (not the sheet's other side)
                  ((ca - q[prev]) * (a - q[prev])).sum() >= 0.4 * ((a - q[prev]) * (a - q[prev])).sum(),
                  ((cb - q[far]) * (b - q[far])).sum() >= 0.4 * ((b - q[far]) * (b - q[far])).sum() else { continue }
            let t = Strip(pl, ca, cb, centre: c, reach: near)
            let e = Evidence(t, t.check(), colours)
            guard e.isMeasured, e.good >= 0.45, e.quality - sides[k].quality >= gain else { continue }
            var nq = q
            nq[k] = ca
            nq[next] = cb
            out.append(Candidate(corners: (ca, cb), new: e.quality, old: sides[k].quality, beyond: beyond(t, e, paper, colours.back),
                                 neighbours: neighbours(q, k, ca, cb, c, sides, colours, pl),
                                 distance: (abs(x) + abs(y)) / 2 / Double(R), proportions: proportions(nq, pl.w, pl.h) - here))
        }
        return out
    }

    /// The pieces along one direction as votes, per scanline and column of the strip: full within ±1 px of a piece, 0.6 at
    /// ±2 px, each weighted by how well what lies inside of it fits the sheet (looked up once per cell: `known`, −1 = not
    /// yet). Writes `columns` of `map` only, and knows no pieces outside them.
    static func votes(_ s: Strip, slope: Double, columns: [ClosedRange<Int>], _ paper: Palette, _ colours: Colours,
                      known: inout [Double], into map: inout [Double]) {
        let W = s.width
        let p = s.pieces(slope: slope, columns: columns)
        for j in 0..<scanlines {
            let want = columns[j], row = j * W
            for i in want { map[row + i] = 0 }
            for i in want where p.edge(j, i) {
                let k = row + i
                if known[k] < 0 {
                    let f = feature(s.inner(k)), deeper = i >= 5 ? feature(s.colour[k - 5]) : .zero
                    known[k] = colours.inside(f, min(paper.distance(f), paper.distance(deeper)))
                }
                let v = known[k]
                for d in max(-2, want.lowerBound - i)...min(2, want.upperBound - i) {
                    map[k + d] = max(map[k + d], abs(d) == 2 ? 0.6 * v : v)
                }
            }
        }
    }

    struct Line {
        var da: Double, db: Double, score: Double
    }

    /// The most voted lines first, > 6 px apart.
    static func strongest(_ all: [Line], _ count: Int) -> [(Double, Double)] {
        var lines = all.filter { $0.score >= 0.35 }, out: [(Double, Double)] = []
        while out.count < count {
            var best = -1
            for (i, l) in lines.enumerated() where l.score > 0 && (best < 0 || l.score > lines[best].score) { best = i }
            guard best >= 0 else { break }
            let b = lines[best]
            out.append((b.da, b.db))
            for i in lines.indices where abs(lines[i].da - b.da) + abs(lines[i].db - b.db) <= 6 { lines[i].score = 0 }
        }
        return out
    }

    /// The pieces' votes for lines (px moved outwards at a and at b), at most 8.
    static func vote(_ s: Strip, _ paper: Palette, _ colours: Colours) -> [(Double, Double)] {
        let N = scanlines, R = s.reach, W = s.width, i0 = s.i0
        var known = [Double](repeating: -1, count: N * W)
        let columns = [ClosedRange<Int>](repeating: (i0 - R)...(i0 + R), count: N)
        var maps = [[Double]](repeating: [Double](repeating: 0, count: N * W), count: 2 * voteSlopes + 1)
        for t in -voteSlopes...voteSlopes {
            votes(s, slope: Double(t) * 0.1, columns: columns, paper, colours, known: &known, into: &maps[t + voteSlopes])
        }
        let u = (0..<N).map { along($0) }
        let stride = R > 30 ? 2 : 1, limit = tan(angle * Double.pi / 180)
        var lines: [Line] = []
        for da in Swift.stride(from: -(R / stride) * stride, through: R, by: stride) {
            for db in Swift.stride(from: -(R / stride) * stride, through: R, by: stride) {
                let k = Double(db - da) / s.length
                guard abs(k) <= limit else { continue }
                let t = iround(k / 0.1).clamped(-voteSlopes, voteSlopes) + voteSlopes
                var sum = 0.0, seen = 0.0
                maps[t].withUnsafeBufferPointer { map in
                    s.seen.withUnsafeBufferPointer { visible in
                        for j in 0..<N {
                            let i = j * W + iround(Double(da) + Double(db - da) * u[j]) + i0
                            sum += map[i]
                            seen += visible[i]
                        }
                    }
                }
                guard seen >= 0.35 * Double(N) else { continue }
                lines.append(Line(da: Double(da), db: Double(db), score: sum / max(seen, 0.6 * Double(N))))
            }
        }
        return strongest(lines, 8)
    }

    /// The same for a side with a good corner (`aboutEnd`: b, else a): lines through it (± `hinge` px), turned by up to 42°,
    /// at most 4.
    static func turned(_ s: Strip, aboutEnd: Bool, _ paper: Palette, _ colours: Colours) -> [(Double, Double)] {
        let N = scanlines, W = s.width, i0 = s.i0
        let v = (0..<N).map { aboutEnd ? 1 - along($0) : along($0) }        // 0 at the good corner
        var known = [Double](repeating: -1, count: N * W), map = [Double](repeating: 0, count: N * W)
        var lines: [Line] = []
        for t in -turnSlopes...turnSlopes {
            let slopes = [-1.0, 0, 1].map { Double(t) * 0.1 + $0 / 30 }
            let columns = (0..<N).map { j -> ClosedRange<Int> in
                let lo = iround(Double(-hinge) + slopes[0] * s.length * v[j]) + i0 - 2
                let hi = iround(Double(hinge) + slopes[2] * s.length * v[j]) + i0 + 2
                return min(W - 1, max(0, lo))...min(W - 1, max(0, hi))
            }
            votes(s, slope: Double(aboutEnd ? -t : t) * 0.1, columns: columns, paper, colours, known: &known, into: &map)
            for k in slopes {
                for d in Swift.stride(from: -hinge, through: hinge, by: 2) {
                    var sum = 0.0, seen = 0.0
                    for j in 0..<N {
                        let i = iround(Double(d) + k * s.length * v[j]) + i0
                        guard i >= 3, i < W - 3 else { continue }
                        sum += map[j * W + i]
                        seen += s.seen[j * W + i]
                    }
                    guard seen >= 0.35 * Double(N) else { continue }
                    lines.append(Line(da: Double(d), db: Double(d) + k * s.length, score: sum / max(seen, 0.6 * Double(N))))
                }
            }
        }
        return strongest(lines, 4).map { aboutEnd ? ($0.1, $0.0) : $0 }
    }

    /// The sides of the other detectors' outlines that face the same way (≤ 45° off), at most one side length away.
    static func hintLines(_ s: Strip, _ hints: [[P]]) -> [(Double, Double)] {
        var out: [(Double, Double)] = []
        for q in hints {
            let centre = q.reduce(P.zero, +) / 4
            for i in 0..<4 {
                let p = q[i], r = q[(i + 1) % 4]
                guard (outwards(p, r, centre) * s.n).sum() >= 0.7,
                      let x = PaperDetector.lineIntersection(p, r, s.a, s.a + s.n),
                      let y = PaperDetector.lineIntersection(p, r, s.b, s.b + s.n) else { continue }
                let da = ((x - s.a) * s.n).sum(), db = ((y - s.b) * s.n).sum()
                if abs(db - da) <= s.length, max(abs(da), abs(db)) <= s.length { out.append((da, db)) }
            }
        }
        return out
    }

    /// The line through the pieces within ~3 px of it (least squares, three rounds). A bent edge gets the straight line
    /// that is equally far from its middle and its ends.
    static func polish(_ s: Strip, _ da0: Double, _ db0: Double) -> (Double, Double) {
        let N = scanlines, W = s.width, i0 = s.i0
        var da = da0, db = db0, bend = 0.0
        for round in 0..<3 {
            let t = (0..<N).map { da + (db - da) * along($0) }
            let p = s.pieces(slope: (db - da) / s.length, columns: t.map {
                let c = iround($0) + i0
                return min(W - 1, max(0, c - 4))...min(W - 1, max(0, c + 4))
            })
            var xs: [Double] = [], ys: [Double] = []
            for j in 0..<N {
                let c = iround(t[j]) + i0
                var best = -1
                for o in max(4, c - 3)..<max(max(4, c - 3), min(W - 4, c + 4)) where p.edge(j, o) {
                    if best < 0 || p.at(j, o) > p.at(j, best) { best = o }
                }
                guard best >= 0 else { continue }
                let l = p.at(j, best - 1), m = p.at(j, best), r = p.at(j, best + 1)
                let den: Double = l - 2 * m + r
                let sub = abs(den) < 1e-9 ? 0 : (0.5 * (l - r) / den).clamped(-0.5, 0.5)
                let o = Double(best - i0) + sub
                if abs(o - t[j]) <= 3.5 - 0.5 * Double(round) {
                    xs.append(along(j))
                    ys.append(o)
                }
            }
            guard xs.count >= 8 else { break }
            let n = Double(xs.count), mx = xs.reduce(0, +) / n, my = ys.reduce(0, +) / n
            var vx = 0.0, vxy = 0.0
            for i in xs.indices {
                vx += (xs[i] - mx) * (xs[i] - mx)
                vxy += (xs[i] - mx) * (ys[i] - my)
            }
            guard vx >= 0.02 else { break }
            let k = vxy / vx
            da = my - k * mx
            db = my + k * (1 - mx)
            bend = n >= 0.6 * Double(N) && xs[xs.count - 1] - xs[0] >= 0.7 ? sagitta(xs, ys) : 0
        }
        // least squares leaves a parabola's ends 2/3 of its height away, its middle 1/3: meet half-way
        return (da - bend / 6, db - bend / 6)
    }

    /// Height of the least-squares parabola over its chord (u = 0…1), at most ±8 px; 0 when it is flat (< 1 px).
    static func sagitta(_ xs: [Double], _ ys: [Double]) -> Double {
        var m = [Double](repeating: 0, count: 5), v = [Double](repeating: 0, count: 3)
        for (x, y) in zip(xs, ys) {
            var p = 1.0
            for i in 0..<5 {
                m[i] += p
                if i < 3 { v[i] += p * y }
                p *= x
            }
        }
        // Cramer's rule for the coefficient of x²
        func det(_ a: Colour, _ b: Colour, _ c: Colour) -> Double {
            let u: Double = a.x * (b.y * c.z - b.z * c.y)
            let t: Double = a.y * (b.x * c.z - b.z * c.x)
            let r: Double = a.z * (b.x * c.y - b.y * c.x)
            return u - t + r
        }
        let d = det(Colour(m[0], m[1], m[2]), Colour(m[1], m[2], m[3]), Colour(m[2], m[3], m[4]))
        guard abs(d) > 1e-12 else { return 0 }
        let c2 = det(Colour(m[0], m[1], v[0]), Colour(m[1], m[2], v[1]), Colour(m[2], m[3], v[2])) / d
        let height = -c2 / 4
        return abs(height) < 1 ? 0 : height.clamped(-8, 8)
    }

    /// 1 = paper, 0 = background, in between when it could be both or is neither.
    static func likeness(_ c: Colour, _ paper: Palette, _ back: Palette?) -> Double {
        let f = feature(c)
        let p = paper.distance(f) < 1, b = (back?.distance(f) ?? 1e9) < 1
        return p ? (b ? 0.5 : 1) : (b ? 0 : 0.25)
    }

    /// 0…1: how much the strip 7–11 px outside a line still looks like paper (a line of text, a drawn frame, a crease, the
    /// edge of a shadow: the sheet goes on behind it). nil: not visible.
    static func beyond(_ s: Strip, _ e: Evidence, _ paper: Palette, _ back: Palette?) -> Double? {
        var sum = 0.0, n = 0
        for j in 0..<scanlines where e.on[j] {
            for o in [7, 9, 11] where s.inFrame[j * s.width + s.i0 + o] {
                sum += likeness(s.colour[j * s.width + s.i0 + o], paper, back)
                n += 1
            }
        }
        return n >= 12 ? sum / Double(n) : nil
    }

    /// 0…1: the area between the old side and the new line looks as it should — paper where the line moves out, not paper
    /// where it moves in. nil: hardly any area.
    static func swept(_ s: Strip, _ paper: Palette, _ back: Palette?, _ da: Double, _ db: Double) -> Double? {
        var good = 0.0, total = 0.0
        for j in 0..<scanlines {
            let o = da + (db - da) * along(j)
            guard abs(o) >= 4 else { continue }
            let from = o > 0 ? 2 : -Int(-o) + 2, to = o > 0 ? Int(o) - 2 : -2
            guard from <= to else { continue }
            for x in from...to {
                let i = s.i0 + x
                guard i >= 0, i < s.width, s.inFrame[j * s.width + i] else { continue }
                let like = likeness(s.colour[j * s.width + i], paper, back)
                total += 1
                good += o > 0 ? like : 1 - like
            }
        }
        return total >= 12 ? good / total : nil
    }

    /// Do the (trusted) neighbours' edges agree with side k's new corners? 0…1, weighted by how far each corner moves.
    static func neighbours(_ q: [P], _ k: Int, _ ca: P, _ cb: P, _ centre: P, _ sides: [Evidence], _ colours: Colours,
                           _ pl: PaperDetector.Planes) -> Double? {
        let prev = (k + 3) % 4, next = (k + 1) % 4
        var sum = 0.0, weight = 0.0
        if sides[prev].isTrusted, let e = neighbour(from: q[prev], to: q[k], new: ca, centre, colours, pl) {
            sum += e.agreement * e.moved
            weight += e.moved
        }
        if sides[next].isTrusted, let e = neighbour(from: q[(k + 2) % 4], to: q[next], new: cb, centre, colours, pl) {
            sum += e.agreement * e.moved
            weight += e.moved
        }
        return weight > 0 ? sum / weight : nil
    }

    /// The neighbour's edge (paper inside) must run on to its new end when the corner moves out, and must not run on past
    /// it when it moves in. nil: a small move, or not visible.
    static func neighbour(from far: P, to old: P, new: P, _ centre: P, _ colours: Colours, _ pl: PaperDetector.Planes)
        -> (agreement: Double, moved: Double)? {
        let length = dist(far, old)
        guard length >= 20 else { return nil }
        let v = (old - far) / length
        let t = ((new - far) * v).sum()
        let lo = min(t, length), hi = max(t, length)
        guard hi - lo >= 7, t >= 0.3 * length else { return nil }
        let top = hi + 10
        let s = Strip(pl, far, far + v * (top / high), centre: centre, reach: near)
        let e = Evidence(s, s.check(), colours)
        var sum = 0.0, n = 0
        for j in 0..<scanlines where e.visible[j] {
            let p = along(j) * top / high
            if p >= lo + 2, p <= hi - 1 {
                sum += e.paperEdge[j]
                n += 1
            }
        }
        guard n >= 2 else { return nil }
        let x = sum / Double(n)
        return (t > length ? x : 1 - x, hi - lo)
    }

    /// The sheet is bigger than the photo on side k: nothing but paper between the side and the frame's border, and the
    /// neighbours' edges run on to the border.
    static func frameLine(_ q: [P], _ k: Int, _ sides: [Evidence], _ colours: Colours, _ pl: PaperDetector.Planes) -> Candidate? {
        guard let paper = colours.paper else { return nil }
        let w = Double(pl.w), h = Double(pl.h), c = q.reduce(P.zero, +) / 4
        let prev = (k + 3) % 4, next = (k + 1) % 4, far = (k + 2) % 4
        let a = q[k], b = q[next]
        let n = outwards(a, b, c)
        let border: (P, P)
        if abs(n.x) >= abs(n.y) {
            let x = n.x > 0 ? w : 0
            border = (P(x, 0), P(x, h))
        } else {
            let y = n.y > 0 ? h : 0
            border = (P(0, y), P(w, y))
        }
        guard let ca = PaperDetector.lineIntersection(border.0, border.1, q[prev], q[k]),
              let cb = PaperDetector.lineIntersection(border.0, border.1, q[next], q[far]) else { return nil }
        let x = ((ca - a) * n).sum(), y = ((cb - b) * n).sum(), R = range * max(w, h)
        guard min(x, y) >= -1, max(x, y) >= 5, max(x, y) <= R else { return nil }
        let s = Strip(pl, a, b, centre: c, reach: Int(max(x, y).rounded(.up)))
        guard let area = swept(s, paper, colours.back, x, y), area >= 0.85,
              let agree = neighbours(q, k, ca, cb, c, sides, colours, pl) else { return nil }
        var nq = q
        nq[k] = ca
        nq[next] = cb
        return Candidate(corners: (ca, cb), new: area, old: sides[k].quality, beyond: nil, neighbours: agree,
                         distance: (abs(x) + abs(y)) / 2 / R,
                         proportions: proportions(nq, pl.w, pl.h) - proportions(q, pl.w, pl.h))
    }

    /// After side k moved: its neighbours' lines through their own pieces (≤ 4 px away), so that the two new corners are
    /// as good as the new side.
    static func settle(_ q: [P], _ k: Int, _ pl: PaperDetector.Planes) -> [P] {
        let c = q.reduce(P.zero, +) / 4
        var lines = (0..<4).map { (q[$0], q[($0 + 1) % 4]) }
        for i in [(k + 3) % 4, (k + 1) % 4] {
            let s = Strip(pl, lines[i].0, lines[i].1, centre: c, reach: near)
            let check = s.check()
            guard Double(check.visibleCount) >= visibleShare * Double(scanlines), check.share >= keep else { continue }
            let (x, y) = polish(s, 0, 0)
            if abs(x) <= 4, abs(y) <= 4 { lines[i] = (s.a + s.n * x, s.b + s.n * y) }
        }
        return (0..<4).map { i in
            let l0 = lines[(i + 3) % 4], l1 = lines[i]
            guard let p = PaperDetector.lineIntersection(l0.0, l0.1, l1.0, l1.1), dist(p, q[i]) <= 12 else { return q[i] }
            return p
        }
    }
}
