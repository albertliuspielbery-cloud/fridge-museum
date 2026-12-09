import Foundation

/// Pixels clearly above the table plane in a depth map (1.5 craft cut-out help).
struct RaisedRegion: Sendable, Equatable {
    let width: Int
    let height: Int
    /// 1 = clearly above the table (opened, small holes filled, specks removed). Row 0 = top of the upright photo.
    var mask: [UInt8]
    var fit: PlaneFit
    /// The height line used, as a fraction of the distance.
    var threshold: Double
    /// The map's disparity on the same grid (12/9: raised pieces are split at depth steps and kept to the subject's own
    /// depth, `DepthCutout.union`).
    var disparity: [Float]
}

/// 1.5: depth helps the craft cut-out (recipes made by 1.5 or later, `ProcessingRecipe.usesDepthAssist`).
/// Whatever stands clearly above the table belongs to the craft even when it is the table's own colour (a white craft
/// on a white table), so raised pieces that lie on the Vision mask (or the colour method's) are added to it (`union`:
/// it never removes what the mask kept — the paper under clay, a flat part). Since 12/9 round 4, `trimBackground` runs
/// first and does remove from the mask what stands behind the craft (a wall socket, a lamp), never the craft's own
/// parts. Everything is deterministic, so re-rendering the same original gives the same mask.
///
/// 12/9 third round (an iPad in its case, a transparent cup, on the device): things standing further back on the same
/// table — a pouch, a wooden tray, a plant — were pasted into the cut-out: they touched the craft in the photo, so the
/// plain 4-connected raised region was one piece that came near the mask. Now raised pieces are split where the depth
/// jumps (`KindClassifier.linkedComponents`), nothing farther than the subject's own far side (+ `depthMargin`) is
/// added, a piece joins only when a good share of it (`minOverlapShare`) lies on the mask grown a little (`reach`), and
/// far background / readings past the table's horizon are never "raised".
enum DepthCutout {
    /// Long edge of the map the cut-out works on (the camera's map is ≈ 768 px).
    static let mapEdge = 512
    /// "Clearly above": max(2.5 %, 5 × table noise) of the distance (≈ 9 mm at 35 cm).
    static let raisedFloor = 0.025
    static let raisedNoiseFactor = 5.0
    /// The table is fitted on this border band of the photo (a craft is usually in the middle).
    static let border = 0.12
    /// A raised piece joins the mask when at least `minOverlapShare` of it lies on the mask grown by this (share of the
    /// long edge: Vision's soft edge, a thin rim it left out). Was "comes within 3 %" of it, whole, before 12/9.
    static let reach = 0.01
    static let minOverlapShare = 0.25
    /// Raised pieces are split where neighbouring readings differ by more than this share of the nearer one's disparity
    /// (finer than the classifier's 8 % on its 160 px map: steps are spread over more pixels here).
    static let linkJump: Float = 0.05
    /// The subject's far side is this quantile of the raised readings under the mask; nothing farther than it by more
    /// than `depthMargin` of its distance is added (≈ 3 cm at 35 cm: a pouch standing further back on the table).
    static let farQuantile = 0.1
    static let depthMargin = 0.08
    /// Fewer raised readings under the mask than this: nothing to complete.
    static let minSubjectReadings = 16
    /// `trimBackground` (12/9 round 4): the subject is the NEAREST raised piece that stays inside the photo, lies at
    /// least `minOverlapShare` on the mask and is at least `mainMinShare` of the map and `mainMinOfBiggest` of the
    /// biggest such piece. A piece on the mask is background when it runs off the photo — itself or joined to something
    /// that does, before the depth split — and stands `edgeBehind` farther (disparity) than the subject's far side (its
    /// 10th percentile; review: against its middle, two clay pieces or a big low craft cut by the frame beside a taller
    /// piece were removed), or when it stands `farBehind` farther than that far side. A subject whose
    /// surroundings (2 cells around it) are at least `ringRaised` raised sits on or in something raised (a pompom on a
    /// plate running off the photo): no change. Less than `minTrim` of the mask to remove: no change.
    static let mainMinShare = 0.003
    static let mainMinOfBiggest = 0.1
    static let farBehind = 0.2
    static let edgeBehind = 0.08
    static let ringRaised = 0.5
    static let minTrim = 0.005
    /// Never add more than this many times the mask's own area (a wrong table plane would add the table) …
    static let maxGrowth = 3.0
    /// … nor end up covering more of the photo than this.
    static let maxCoverage = 0.7

    /// The raised regions of a depth map, or nil when no trustworthy table plane was found.
    static func raisedRegion(_ depth: DepthMap) -> RaisedRegion? {
        let map = depth.downsampled(maxEdge: mapEdge)
        let w = map.width, h = map.height, n = w * h
        let mx = Int(Double(w) * border), my = Int(Double(h) * border)
        var ring: [Int] = []
        var ringValid = 0
        for y in 0..<h {
            for x in 0..<w where x < mx || x >= w - mx || y < my || y >= h - my {
                let i = y * w + x
                ring.append(i)
                if DepthMap.isValid(map.disparity[i]) { ringValid += 1 }
            }
        }
        let support = ringValid >= max(200, n / 12) ? ring : Array(0..<n)
        guard let fit = TablePlane.fit(map, points: support), fit.inlierFraction >= 0.4, fit.noise <= 0.025 else { return nil }
        let rel = TablePlane.relief(map, fit.plane)
        let t = Float(max(raisedFloor, raisedNoiseFactor * fit.noise))
        // Far background (a wall, the room, the floor past the table's edge) and readings past the table's horizon stand
        // "above" a receding plane but are no craft — the classifier's rules, against the table in the photo's middle.
        let middle = fit.plane.disparity(x: 0.5, y: 0.5)
        var m = [UInt8](repeating: 0, count: n)
        for i in 0..<n where rel[i].isFinite && rel[i] > t {
            if middle > 0 {
                let p = fit.plane.disparity(x: (Double(i % w) + 0.5) / Double(w), y: (Double(i / w) + 0.5) / Double(h))
                if Double(map.disparity[i]) < middle / KindClassifier.farFactor || p <= middle * KindClassifier.horizonShare {
                    continue
                }
            }
            m[i] = 1
        }
        m = ImageOps.morph(ImageOps.morph(m, w, h, 1, dilate: false), w, h, 1, dilate: true)
        m = fillSmallHoles(m, w, h, maxArea: max(1, n / 100))
        let cc = ImageOps.components(m, w, h)
        let minArea = max(4, n * 15 / 10_000)    // 0.15 % of the photo
        var any = false
        for i in 0..<n where cc.labels[i] != 0 {
            if cc.area[Int(cc.labels[i])] < minArea { m[i] = 0 } else { any = true }
        }
        guard any else { return nil }
        return RaisedRegion(width: w, height: h, mask: m, fit: fit, threshold: Double(t), disparity: map.disparity)
    }

    /// `alpha` (0…255 at W × H, row 0 = top) with the raised pieces that lie on it added: split at depth steps, no
    /// farther than the subject (`farQuantile`, `depthMargin`), at least `minOverlapShare` of each on the mask grown by
    /// `reach`. `labels`: Vision's low-resolution instance labels (0 = none), grown into the added pixels so a completed
    /// part stays one part (may be empty). nil = nothing to add, or adding would be implausible.
    static func union(alpha: [UInt8], width W: Int, height H: Int, labels: [UInt8], labelWidth lw: Int, labelHeight lh: Int,
                      region: RaisedRegion) -> (alpha: [UInt8], labels: [UInt8], addedFraction: Double)? {
        guard W > 0, H > 0, alpha.count == W * H else { return nil }
        let w = region.width, h = region.height, n = w * h
        guard region.mask.count == n, region.disparity.count == n else { return nil }
        var fg = [UInt8](repeating: 0, count: n)
        var fgCount = 0
        for y in 0..<h {
            let sy = min(H - 1, Int((Double(y) + 0.5) * Double(H) / Double(h)))
            for x in 0..<w {
                let sx = min(W - 1, Int((Double(x) + 0.5) * Double(W) / Double(w)))
                if alpha[sy * W + sx] > 128 {
                    fg[y * w + x] = 1
                    fgCount += 1
                }
            }
        }
        guard fgCount > 0 else { return nil }
        var under = [UInt8](repeating: 0, count: n)
        for i in 0..<n where fg[i] != 0 && region.mask[i] != 0 { under[i] = 1 }
        guard let far = farLimit(region, of: under) else { return nil }
        let cc = pieces(region, far: far)
        guard cc.count > 0 else { return nil }
        let r = max(1, Int((Double(max(w, h)) * reach).rounded()))
        let near = ImageOps.morph(fg, w, h, r, dilate: true)
        var onMask = [Int](repeating: 0, count: cc.count + 1)
        for i in 0..<n where cc.labels[i] != 0 && near[i] != 0 { onMask[Int(cc.labels[i])] += 1 }
        var joins = [Bool](repeating: false, count: cc.count + 1)
        for k in 1..<(cc.count + 1) where onMask[k] > 0 && Double(onMask[k]) >= minOverlapShare * Double(cc.area[k]) {
            joins[k] = true
        }
        var kept = [UInt8](repeating: 0, count: n)
        for i in 0..<n where cc.labels[i] != 0 && joins[Int(cc.labels[i])] { kept[i] = 1 }
        // Readings the split left out inside a joined piece (depth holes, the inside of a cup) stay part of it.
        kept = fillSmallHoles(kept, w, h, maxArea: max(1, n / 100))
        var keep = [Float](repeating: 0, count: n)
        var added = 0
        for i in 0..<n where kept[i] != 0 {
            keep[i] = 1
            if fg[i] == 0 { added += 1 }
        }
        guard added > 0 else { return nil }
        guard Double(added) <= Double(fgCount) * maxGrowth, Double(fgCount + added) <= Double(n) * maxCoverage else { return nil }
        let soft = ImageOps.boxBlur(keep, w, h, 1)
        var out = alpha
        paint(soft, w, h, into: &out, width: W, height: H)
        var grown = labels
        if lw > 0, lh > 0, labels.count == lw * lh {
            grown = growLabels(labels, lw, lh) { x, y in
                let fx = (Double(x) + 0.5) / Double(lw) * Double(w), fy = (Double(y) + 0.5) / Double(lh) * Double(h)
                return soft[min(h - 1, Int(fy)) * w + min(w - 1, Int(fx))] > 0.5
            }
        }
        return (out, grown, Double(added) / Double(n))
    }

    /// 12/9 round 4 (a MagSafe puck on a mat; its cut-out also held the wall socket and plug, the cable, a lamp's pole and
    /// base and part of the wall — Vision's mask itself had them, joined by the cable): with depth, the mask loses what
    /// stands behind the craft. The subject is the nearest raised piece inside the photo on the mask (see `mainMinShare`);
    /// raised pieces on the mask that run off the photo (or are joined to something that does) and stand behind its far
    /// side, or stand far behind it, and mask readings of the far background or past the table's horizon, are removed.
    /// What they leave glued to the subject only through thin parts (the cable on the mat, a lamp's flat base) goes too: a piece of
    /// the mask that touched the removed parts keeps only its non-background raised cells and what joins them more than
    /// one cell thick. The rest of the mask is untouched. nil = nothing to remove (no subject inside the photo — a craft
    /// filling the frame —, nothing behind it, or too little).
    static func trimBackground(alpha: [UInt8], width W: Int, height H: Int, region: RaisedRegion) -> [UInt8]? {
        guard W > 0, H > 0, alpha.count == W * H else { return nil }
        let w = region.width, h = region.height, n = w * h
        guard region.mask.count == n, region.disparity.count == n else { return nil }
        var fg = [UInt8](repeating: 0, count: n)
        var fgCount = 0
        for y in 0..<h {
            let sy = min(H - 1, Int((Double(y) + 0.5) * Double(H) / Double(h)))
            for x in 0..<w {
                let sx = min(W - 1, Int((Double(x) + 0.5) * Double(W) / Double(w)))
                if alpha[sy * W + sx] > 128 {
                    fg[y * w + x] = 1
                    fgCount += 1
                }
            }
        }
        guard fgCount > 0 else { return nil }
        let cc = pieces(region, far: 0)
        guard cc.count > 0 else { return nil }
        let d = region.disparity
        var bin = [UInt8](repeating: 0, count: n)
        for i in 0..<n where region.mask[i] != 0 && DepthMap.isValid(d[i]) { bin[i] = 1 }
        let plain = ImageOps.components(bin, w, h)
        func touchesEdge(_ c: Components, _ k: Int) -> Bool {
            c.x0[k] == 0 || c.y0[k] == 0 || c.x1[k] == w - 1 || c.y1[k] == h - 1
        }
        var over = [Int](repeating: 0, count: cc.count + 1)
        var sum = [Double](repeating: 0, count: cc.count + 1)
        var plainOf = [Int](repeating: 0, count: cc.count + 1)
        for i in 0..<n where cc.labels[i] != 0 {
            let k = Int(cc.labels[i])
            sum[k] += Double(d[i])
            plainOf[k] = Int(plain.labels[i])
            if fg[i] != 0 { over[k] += 1 }
        }
        var edge = [Bool](repeating: false, count: cc.count + 1)
        var edgeLinked = [Bool](repeating: false, count: cc.count + 1)
        var mean = [Double](repeating: 0, count: cc.count + 1)
        var candidates: [Int] = []
        var biggest = 0
        for k in 1..<(cc.count + 1) {
            edge[k] = touchesEdge(cc, k)
            edgeLinked[k] = edge[k] || touchesEdge(plain, plainOf[k])
            mean[k] = sum[k] / Double(cc.area[k])
            if !edge[k], Double(cc.area[k]) >= mainMinShare * Double(n),
               Double(over[k]) >= minOverlapShare * Double(cc.area[k]) {
                candidates.append(k)
                biggest = max(biggest, cc.area[k])
            }
        }
        // The nearest of the candidates that aren't specks next to the biggest (ties: the first in raster order).
        var main = 0
        for k in candidates where Double(cc.area[k]) >= mainMinOfBiggest * Double(biggest) {
            if main == 0 || mean[k] > mean[main] { main = k }
        }
        guard main > 0 else { return nil }
        var mainCells = [UInt8](repeating: 0, count: n)
        for i in 0..<n where Int(cc.labels[i]) == main { mainCells[i] = 1 }
        guard let far = farLimit(region, of: mainCells) else { return nil }
        // Sitting on or in something raised (its surroundings mostly raised): that is the craft's body — leave it all.
        let around = ImageOps.morph(mainCells, w, h, 2, dilate: true)
        var ring = 0, ringUp = 0
        for i in 0..<n where around[i] != 0 && mainCells[i] == 0 {
            ring += 1
            if bin[i] != 0 { ringUp += 1 }
        }
        guard Double(ringUp) < ringRaised * Double(max(1, ring)) else { return nil }
        let farSide = Double(far) / (1 - depthMargin)
        let edgeBehindLimit = farSide * (1 - edgeBehind), farBehindLimit = farSide * (1 - farBehind)
        var background = [Bool](repeating: false, count: cc.count + 1)
        for k in 1..<(cc.count + 1) where k != main && over[k] > 0 {
            background[k] = (edgeLinked[k] && mean[k] < edgeBehindLimit) || mean[k] < farBehindLimit
        }
        var back = [UInt8](repeating: 0, count: n)
        for i in 0..<n where cc.labels[i] != 0 && background[Int(cc.labels[i])] { back[i] = 1 }
        // Far background and readings past the table's horizon (as `raisedRegion` keeps them out of the raised mask).
        let middle = region.fit.plane.disparity(x: 0.5, y: 0.5)
        if middle > 0 {
            for i in 0..<n where fg[i] != 0 && DepthMap.isValid(d[i]) {
                let p = region.fit.plane.disparity(x: (Double(i % w) + 0.5) / Double(w), y: (Double(i / w) + 0.5) / Double(h))
                if Double(d[i]) < middle / KindClassifier.farFactor || p <= middle * KindClassifier.horizonShare { back[i] = 1 }
            }
        }
        var removed = 0
        for i in 0..<n where back[i] != 0 && fg[i] != 0 { removed += 1 }
        guard removed >= max(4, Int((minTrim * Double(fgCount)).rounded(.up))) else { return nil }

        var keepRaised = [UInt8](repeating: 0, count: n)
        var rest = [UInt8](repeating: 0, count: n)
        for i in 0..<n {
            if cc.labels[i] != 0 && !background[Int(cc.labels[i])] { keepRaised[i] = 1 }
            if fg[i] != 0 && back[i] == 0 { rest[i] = 1 }
        }
        // Pieces of what's left that touched the removed parts: keep their raised cells and what is thickly joined to
        // them (an erosion by one cell cuts a cable or a thin bridge), drop the rest.
        let nearBack = ImageOps.morph(back, w, h, 1, dilate: true)
        let rc = ImageOps.components(rest, w, h)
        var glued = [Bool](repeating: false, count: rc.count + 1)
        for i in 0..<n where rc.labels[i] != 0 && nearBack[i] != 0 { glued[Int(rc.labels[i])] = true }
        let eroded = ImageOps.morph(rest, w, h, 1, dilate: false)
        var keptRaisedRest = [UInt8](repeating: 0, count: n)
        for i in 0..<n where keepRaised[i] != 0 && rest[i] != 0 { keptRaisedRest[i] = 1 }
        let nearRaised = ImageOps.morph(keptRaisedRest, w, h, 1, dilate: true)
        var thick = [UInt8](repeating: 0, count: n)
        var stack: [Int] = []
        func push(_ j: Int) {
            guard eroded[j] != 0, rest[j] != 0, thick[j] == 0 else { return }
            thick[j] = 1
            stack.append(j)
        }
        for i in 0..<n where nearRaised[i] != 0 { push(i) }
        while let q = stack.popLast() {
            let x = q % w, y = q / w
            if x > 0 { push(q - 1) }
            if x < w - 1 { push(q + 1) }
            if y > 0 { push(q - w) }
            if y < h - 1 { push(q + w) }
        }
        let thickGrown = ImageOps.morph(thick, w, h, 1, dilate: true)
        var keep = [UInt8](repeating: 0, count: n)
        for i in 0..<n where rest[i] != 0 {
            if !glued[Int(rc.labels[i])] || keepRaised[i] != 0 || thickGrown[i] != 0 { keep[i] = 1 }
        }
        // Clear what was dropped (and its soft rim, one cell around it) at full resolution; kept cells stay as they were.
        var drop = [UInt8](repeating: 0, count: n)
        for i in 0..<n where fg[i] != 0 && keep[i] == 0 { drop[i] = 1 }
        let dropGrown = ImageOps.morph(drop, w, h, 1, dilate: true)
        var out = alpha
        var cx = [Int](repeating: 0, count: W)
        for x in 0..<W { cx[x] = min(w - 1, x * w / W) }
        for y in 0..<H {
            let row = min(h - 1, y * h / H) * w, o = y * W
            for x in 0..<W {
                let c = row + cx[x]
                if dropGrown[c] != 0 && keep[c] == 0 { out[o + x] = 0 }
            }
        }
        return out
    }

    /// No usable mask from Vision or the colour method: the raised pieces themselves (the largest, plus any at least
    /// 15 % of its size that doesn't stand further back than it), when they make a believable cut-out
    /// (`CraftMaskEstimator.check`).
    static func reliefAlpha(region: RaisedRegion, width W: Int, height H: Int) -> (alpha: [UInt8], touchesEdge: Bool)? {
        guard W > 0, H > 0 else { return nil }
        let w = region.width, h = region.height, n = w * h
        guard region.mask.count == n, region.disparity.count == n else { return nil }
        let cc = pieces(region, far: 0)
        guard cc.count > 0 else { return nil }
        var big = 1
        for k in 1..<(cc.count + 1) where cc.area[k] > cc.area[big] { big = k }
        var main = [UInt8](repeating: 0, count: n)
        for i in 0..<n where Int(cc.labels[i]) == big { main[i] = 1 }
        let far = farLimit(region, of: main) ?? 0
        var sum = [Double](repeating: 0, count: cc.count + 1)
        for i in 0..<n where cc.labels[i] != 0 { sum[Int(cc.labels[i])] += Double(region.disparity[i]) }
        var keep = [UInt8](repeating: 0, count: n)
        for i in 0..<n where cc.labels[i] != 0 {
            let k = Int(cc.labels[i])
            guard cc.area[k] * 100 >= cc.area[big] * 15, sum[k] / Double(cc.area[k]) >= Double(far) else { continue }
            keep[i] = 1
        }
        keep = fillSmallHoles(keep, w, h, maxArea: max(1, n / 100))
        let check = CraftMaskEstimator.check(keep, w, h)
        guard !check.bad else { return nil }
        let soft = ImageOps.boxBlur(keep.map { Float($0) }, w, h, 1)
        var out = [UInt8](repeating: 0, count: W * H)
        paint(soft, w, h, into: &out, width: W, height: H)
        return (out, check.touchedSides > 0)
    }

    /// The subject's far side less `depthMargin` (disparity): as far back as an added reading may stand. From the valid
    /// readings where `subject` ≠ 0; nil with fewer than `minSubjectReadings`.
    static func farLimit(_ region: RaisedRegion, of subject: [UInt8]) -> Float? {
        var readings: [Float] = []
        for i in 0..<min(subject.count, region.disparity.count) where subject[i] != 0 && DepthMap.isValid(region.disparity[i]) {
            readings.append(region.disparity[i])
        }
        guard readings.count >= minSubjectReadings else { return nil }
        readings.sort()
        return readings[min(readings.count - 1, Int(Double(readings.count) * farQuantile))] * Float(1 - depthMargin)
    }

    /// The raised pieces with a reading no farther than `far` (disparity ≥ it), split where the depth jumps.
    static func pieces(_ region: RaisedRegion, far: Float) -> Components {
        let n = region.width * region.height
        var bin = [UInt8](repeating: 0, count: n)
        for i in 0..<n where region.mask[i] != 0 {
            let d = region.disparity[i]
            if DepthMap.isValid(d) && d >= far { bin[i] = 1 }
        }
        return KindClassifier.linkedComponents(bin, disparity: region.disparity, region.width, region.height, jump: linkJump)
    }

    /// Bilinear upsampling of a soft 0…1 mask onto `out` (max), with a smoothstep edge. Only the mask's bounding box
    /// is visited.
    static func paint(_ soft: [Float], _ w: Int, _ h: Int, into out: inout [UInt8], width W: Int, height H: Int) {
        var bx0 = w, by0 = h, bx1 = -1, by1 = -1
        for y in 0..<h {
            for x in 0..<w where soft[y * w + x] > 0 {
                bx0 = min(bx0, x); bx1 = max(bx1, x); by0 = min(by0, y); by1 = max(by1, y)
            }
        }
        guard bx1 >= bx0 else { return }
        let kx = Double(w) / Double(W), ky = Double(h) / Double(H)
        let X0 = max(0, Int(Double(bx0 - 1) / kx)), X1 = min(W - 1, Int((Double(bx1 + 2) / kx).rounded(.up)))
        let Y0 = max(0, Int(Double(by0 - 1) / ky)), Y1 = min(H - 1, Int((Double(by1 + 2) / ky).rounded(.up)))
        guard X1 >= X0, Y1 >= Y0 else { return }
        var cx0 = [Int](repeating: 0, count: X1 - X0 + 1), cx1 = cx0
        var cwx = [Float](repeating: 0, count: X1 - X0 + 1)
        for X in X0...X1 {
            let fx = ((Double(X) + 0.5) * kx - 0.5).clamped(0, Double(w - 1))
            let x0 = Int(fx)
            cx0[X - X0] = x0
            cx1[X - X0] = min(x0 + 1, w - 1)
            cwx[X - X0] = Float(fx - Double(x0))
        }
        soft.withUnsafeBufferPointer { S in
            out.withUnsafeMutableBufferPointer { O in
                for Y in Y0...Y1 {
                    let fy = ((Double(Y) + 0.5) * ky - 0.5).clamped(0, Double(h - 1))
                    let y0 = Int(fy), y1 = min(y0 + 1, h - 1)
                    let wy = Float(fy - Double(y0))
                    let r0 = y0 * w, r1 = y1 * w, o = Y * W
                    for c in 0..<cx0.count {
                        let a = S[r0 + cx0[c]], b = S[r0 + cx1[c]], d = S[r1 + cx0[c]], e = S[r1 + cx1[c]]
                        if a == 0 && b == 0 && d == 0 && e == 0 { continue }
                        let wx = cwx[c]
                        let v = (a * (1 - wx) + b * wx) * (1 - wy) + (d * (1 - wx) + e * wx) * wy
                        guard v > 0.3 else { continue }
                        let value = UInt8((smoothStep(Float(0.3), Float(0.7), v) * 255).rounded().clamped(0, 255))
                        let i = o + X0 + c
                        if value > O[i] { O[i] = value }
                    }
                }
            }
        }
    }

    /// Fills enclosed holes no bigger than `maxArea` (the inside of a cup seen from above stays part of it; a big
    /// gap between parts stays open).
    static func fillSmallHoles(_ m: [UInt8], _ w: Int, _ h: Int, maxArea: Int) -> [UInt8] {
        let filled = ImageOps.fillHoles(m, w, h)
        var holes = [UInt8](repeating: 0, count: w * h)
        for i in 0..<(w * h) where filled[i] != 0 && m[i] == 0 { holes[i] = 1 }
        let cc = ImageOps.components(holes, w, h)
        guard cc.count > 0 else { return m }
        var out = m
        for i in 0..<(w * h) where cc.labels[i] != 0 && cc.area[Int(cc.labels[i])] <= maxArea { out[i] = 1 }
        return out
    }

    /// Breadth-first growth of instance labels into the added pixels (unlabelled ones that `isAdded`), so a part that
    /// depth completed keeps its id. Deterministic (index order).
    static func growLabels(_ labels: [UInt8], _ lw: Int, _ lh: Int, isAdded: (Int, Int) -> Bool) -> [UInt8] {
        let n = lw * lh
        var out = labels
        var open = [Bool](repeating: false, count: n)
        var queue: [Int] = []
        for i in 0..<n {
            if labels[i] != 0 {
                queue.append(i)
            } else if isAdded(i % lw, i / lw) {
                open[i] = true
            }
        }
        var head = 0
        while head < queue.count {
            let p = queue[head]
            head += 1
            let x = p % lw
            for q in [x > 0 ? p - 1 : -1, x < lw - 1 ? p + 1 : -1, p - lw, p + lw] where q >= 0 && q < n && open[q] {
                open[q] = false
                out[q] = out[p]
                queue.append(q)
            }
        }
        return out
    }
}
