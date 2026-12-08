import Foundation

// 1.5 自動判斷畫作／勞作 (flat drawing vs 3-D craft).
//
// With depth (the camera embeds it where the device supports it; Portrait photos have it): fit the table plane
// robustly, then look at how high things stand above it inside the subject region (the paper outline when one was
// found, else the middle of the photo). Without depth: the photo's own cues (paper outline, Vision's foreground mask)
// — conservative, and only ever a suggestion the parent taps; it never switches by itself.
// All heights are fractions of the distance to the table (≈ 3.5 mm per 1 % at 35 cm), measured along the ray.

/// What the editor should do with a suggestion.
enum KindAction: Sendable, Equatable {
    /// Nothing (same kind, or not sure enough).
    case keep
    /// Switch now and show 「已切換成…」 with a one-tap 改回 (depth only, confident).
    case switchTo(ArtworkKind)
    /// Ask gently (「這張像是…嗎？」); switching is the parent's tap.
    case suggest(ArtworkKind)
}

/// Numbers behind a suggestion, for the TestFlight diagnostics card (Diagnostics) and the unit tests.
struct KindScores: Sendable, Equatable {
    var hasDepth = false
    /// "160×120 (768×576)".
    var depthSize = ""
    var depthAbsolute = false
    var depthFiltered = true
    var depthLowQuality = false
    /// "quad" (paper outline) / "center" (middle of the photo).
    var region = ""
    /// "ring" (around the subject) / "all".
    var planeSource = ""
    /// Share of the subject region with a reading.
    var valid = 0.0
    var planeInliers = 0.0
    /// Table noise, fraction of the distance.
    var noise = 0.0
    /// Metres, when the disparity looks metric.
    var distance: Double?
    /// Relief quantiles in the subject region (fraction of the distance).
    var p50 = 0.0
    var p90 = 0.0
    var p98 = 0.0
    /// Share of the subject above the "raised" / "high" lines.
    var raised = 0.0
    var high = 0.0
    /// High pixels belonging to objects that run off the photo's edge (a hand, other things on the table).
    var highAtEdge = 0.0
    /// Largest high object that stays inside the photo: share of the subject, its peak, how long and thin it is.
    var largestHigh = 0.0
    var peak = 0.0
    var elongation = 0.0
    /// Share of the raised pixels in the outer band of the subject (curled sheet edges).
    var edgeShare = 0.0
    /// Paper outline only: relief left after a smooth (quadratic) sheet surface is taken out.
    var sheetP98: Double?
    var sheetRaised: Double?
    /// "vision" / "detector" / "guess" and the outline's share of the photo (its AREA, not a confidence).
    var paper = ""
    var paperArea = 0.0
    /// The brightness detector's own score (0…1), when it produced an outline.
    var paperScore: Double?
    var foreground: ForegroundCues?

    /// The diagnostics card's lines (plain ASCII-ish, no localization: owner's test tool).
    var lines: [String] {
        func pct(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
        var out: [String] = []
        if hasDepth {
            var head = "depth \(depthSize) \(depthAbsolute ? "abs" : "rel")"
            if !depthFiltered { head += " raw" }
            if depthLowQuality { head += " lowQ" }
            if let distance { head += String(format: " ~%.2fm", distance) }
            out.append(head)
            out.append("region \(region) · plane \(planeSource) \(pct(planeInliers)) · noise \(pct(noise)) · valid \(pct(valid))")
            out.append("relief p50 \(pct(p50)) p90 \(pct(p90)) p98 \(pct(p98))")
            out.append("raised \(pct(raised)) high \(pct(high)) edgeObj \(pct(highAtEdge)) · obj \(pct(largestHigh)) peak \(pct(peak)) elong \(String(format: "%.1f", elongation)) · rim \(pct(edgeShare))")
            if let sheetP98, let sheetRaised { out.append("sheet p98 \(pct(sheetP98)) raised \(pct(sheetRaised))") }
        } else {
            out.append("depth none")
        }
        if !paper.isEmpty {
            var line = "paper \(paper) area \(pct(paperArea))"
            if let paperScore { line += String(format: " det %.2f", paperScore) }
            out.append(line)
        }
        if let f = foreground {
            var line = "fg area \(pct(f.area)) fill \(String(format: "%.2f", f.fill)) sides \(f.touchedSides) n \(f.instances)"
            if let iou = f.iouWithQuad { line += String(format: " iou %.2f", iou) }
            if let mid = f.centralShare { line += String(format: " mid %.2f", mid) }
            if let doc = f.iouWithDocument { line += String(format: " doc %.2f", doc) }
            out.append(line)
        }
        return out
    }
}

/// The automatic check's opinion.
struct KindSuggestion: Sendable, Equatable {
    enum Basis: String, Sendable {
        case depth
        case imageCues
        /// No check could be made (no depth, no image cues asked for).
        case nothing
    }

    /// The kind it believes; nil = no opinion.
    var kind: ArtworkKind?
    /// 0…1.
    var confidence: Double
    var basis: Basis
    /// Short code for the diagnostics card ("level", "tall", "lowRelief", "bentSheet", …).
    var reason: String
    var scores: KindScores

    /// Depth only: switch by itself at this confidence or more.
    static let switchConfidence = 0.75
    /// Ask the parent at this confidence or more.
    static let suggestConfidence = 0.55

    static func unsure(_ reason: String, basis: Basis, scores: KindScores) -> KindSuggestion {
        KindSuggestion(kind: nil, confidence: 0, basis: basis, reason: reason, scores: scores)
    }

    /// Never switches without depth; never asks below `suggestConfidence`; nothing when it agrees.
    func action(current: ArtworkKind) -> KindAction {
        guard let kind, kind != current else { return .keep }
        if basis == .depth && confidence >= Self.switchConfidence { return .switchTo(kind) }
        if confidence >= Self.suggestConfidence { return .suggest(kind) }
        return .keep
    }

    /// One line for the diagnostics card.
    var verdict: String {
        let k = kind.map(\.rawValue) ?? "unsure"
        return String(format: "→ %@ %.2f (%@) · %@", k, confidence, reason, basis.rawValue)
    }
}

/// Shape of Vision's foreground mask (no depth): how much of the photo, how box-like, whether it is the sheet.
struct ForegroundCues: Sendable, Equatable {
    /// Share of the photo.
    var area: Double
    /// Mask area / its bounding box area (a sheet seen from above ≈ 0.8–1, a figure or a cup much less).
    var fill: Double
    /// Photo sides the mask runs into (more than 8 % of that side).
    var touchedSides: Int
    /// Vision instances.
    var instances: Int
    /// Overlap with the paper outline (intersection / union), when there is one.
    var iouWithQuad: Double?
    /// Share of the mask inside the middle of the paper outline (the outline shrunk to `centralScale` about its
    /// centre), when there is one: a drawing on its sheet ≈ 1; an object near the outline's border or beyond it, less.
    var centralShare: Double? = nil
    /// Overlap with Vision's document outline (`PaperDetection.document`), when there is one.
    var iouWithDocument: Double? = nil

    /// The paper outline's "middle" for `centralShare`.
    static let centralScale = 0.75

    /// From a soft mask (0…255, row 0 = top) of any size; measured on a ≤ 200 px grid. nil when the mask is empty.
    static func measure(alpha: [UInt8], width W: Int, height H: Int, instances: Int, quad: Quad?,
                        document: Quad? = nil) -> ForegroundCues? {
        guard W > 0, H > 0, alpha.count == W * H else { return nil }
        let k = max(1, max(W, H) / 200)
        let w = (W + k - 1) / k, h = (H + k - 1) / k
        var on = [UInt8](repeating: 0, count: w * h)
        var count = 0, x0 = w, y0 = h, x1 = -1, y1 = -1
        for y in 0..<h {
            let sy = min(H - 1, y * k + k / 2)
            for x in 0..<w {
                let sx = min(W - 1, x * k + k / 2)
                guard alpha[sy * W + sx] > 128 else { continue }
                on[y * w + x] = 1
                count += 1
                x0 = min(x0, x); x1 = max(x1, x); y0 = min(y0, y); y1 = max(y1, y)
            }
        }
        guard count > 0 else { return nil }
        var side = [0, 0, 0, 0]
        for x in 0..<w { side[0] += Int(on[x]); side[2] += Int(on[(h - 1) * w + x]) }
        for y in 0..<h { side[3] += Int(on[y * w]); side[1] += Int(on[y * w + w - 1]) }
        var touched = 0
        for i in 0..<4 where Double(side[i]) > Double(i % 2 == 1 ? h : w) * 0.08 { touched += 1 }
        /// Intersection / union of the mask with an outline.
        func overlap(_ q: Quad) -> Double {
            var inter = 0, union = 0
            for y in 0..<h {
                let fy = (Double(y) + 0.5) / Double(h)
                for x in 0..<w {
                    let inQuad = q.containsNormalized(x: (Double(x) + 0.5) / Double(w), y: fy)
                    let m = on[y * w + x] != 0
                    if inQuad && m { inter += 1 }
                    if inQuad || m { union += 1 }
                }
            }
            return union > 0 ? Double(inter) / Double(union) : 0
        }
        var iou: Double?
        var central: Double?
        if let quad {
            iou = overlap(quad)
            let middle = quad.scaledAboutCenter(centralScale)
            var inside = 0
            for y in 0..<h {
                let fy = (Double(y) + 0.5) / Double(h)
                for x in 0..<w where on[y * w + x] != 0 {
                    if middle.containsNormalized(x: (Double(x) + 0.5) / Double(w), y: fy) { inside += 1 }
                }
            }
            central = Double(inside) / Double(count)
        }
        let box = Double((x1 - x0 + 1) * (y1 - y0 + 1))
        return ForegroundCues(area: Double(count) / Double(w * h), fill: Double(count) / max(1, box),
                              touchedSides: touched, instances: instances, iouWithQuad: iou,
                              centralShare: central, iouWithDocument: document.map(overlap))
    }
}

enum KindClassifier {
    /// Long edge of the map the classifier works on.
    static let mapEdge = 160
    /// "Raised": above max(2 %, 4 × noise) of the distance (≈ 7 mm at 35 cm) — cotton, thick paint, low clay.
    static let raisedFloor = 0.02
    static let raisedNoiseFactor = 4.0
    /// "High": above max(4.5 %, 6 × noise) (≈ 1.6 cm at 35 cm) — clearly a 3-D object, not a collage on paper.
    static let highFloor = 0.045
    static let highNoiseFactor = 6.0
    /// "Level": the subject's 98th percentile under max(1.2 %, 3 × noise) (≈ 4 mm) — nothing stands up.
    static let levelP98 = 0.012
    /// Depth too unreliable above this table noise (2 % ≈ 7 mm), below these shares of readings / plane fit.
    static let maxNoise = 0.02
    /// Above this table noise (1 % ≈ 3.5 mm), or on a low-quality map, a verdict is capped at `uncertainCap`: a
    /// question, never a switch.
    static let confidentNoise = 0.01
    static let uncertainCap = 0.7
    static let minValid = 0.5
    static let minPlaneInliers = 0.45
    /// Without a paper outline the subject is the photo minus this margin; the margin is where the table is fitted.
    static let centerMargin = 0.12
    /// Readings this far behind the table (the floor beyond its edge, a far wall) are not part of the subject.
    static let behindTable: Float = -0.25

    /// The depth-based verdict. `paperQuad`: the paper outline when one was found (nil = not found / guessed).
    static func classify(depth: DepthMap, paperQuad: Quad?) -> KindSuggestion {
        let map = depth.downsampled(maxEdge: mapEdge)
        let w = map.width, h = map.height, n = w * h
        var s = KindScores()
        s.hasDepth = true
        s.depthSize = "\(w)×\(h) (\(map.sourceWidth)×\(map.sourceHeight))"
        s.depthAbsolute = map.isAbsolute
        s.depthFiltered = map.isFiltered
        s.depthLowQuality = map.isLowQuality

        // Subject region: the sheet, or the middle of the photo.
        let quad = paperQuad.flatMap { q -> Quad? in q.isConvex && q.area >= 0.05 && q.area <= 0.97 ? q : nil }
        var subject = [UInt8](repeating: 0, count: n)
        for y in 0..<h {
            let fy = (Double(y) + 0.5) / Double(h)
            for x in 0..<w {
                let fx = (Double(x) + 0.5) / Double(w)
                let inside: Bool
                if let quad {
                    inside = quad.containsNormalized(x: fx, y: fy)
                } else {
                    inside = fx >= centerMargin && fx <= 1 - centerMargin && fy >= centerMargin && fy <= 1 - centerMargin
                }
                if inside { subject[y * w + x] = 1 }
            }
        }
        s.region = quad == nil ? "center" : "quad"
        var subjectCount = 0
        for v in subject where v != 0 { subjectCount += 1 }
        guard subjectCount >= 40 else { return .unsure("noSubject", basis: .depth, scores: s) }

        // The table: readings around the subject (a ring), or everything when the ring is too thin to trust.
        var ring: [Int] = []
        if quad != nil {
            let r = max(2, Int((Double(max(w, h)) * 0.10).rounded()))
            let grown = ImageOps.morph(subject, w, h, r, dilate: true)
            for i in 0..<n where grown[i] != 0 && subject[i] == 0 { ring.append(i) }
        } else {
            for i in 0..<n where subject[i] == 0 { ring.append(i) }
        }
        var ringValid = 0
        for i in ring where DepthMap.isValid(map.disparity[i]) { ringValid += 1 }
        let useRing = ringValid >= max(120, n / 12)
        s.planeSource = useRing ? "ring" : "all"
        guard let fit = TablePlane.fit(map, points: useRing ? ring : Array(0..<n)) else {
            return .unsure("noPlane", basis: .depth, scores: s)
        }
        s.planeInliers = fit.inlierFraction
        s.noise = fit.noise
        s.distance = fit.plausibleDistance

        let rel = TablePlane.relief(map, fit.plane)
        var hs: [Float] = []
        hs.reserveCapacity(subjectCount)
        var valid = 0
        for i in 0..<n where subject[i] != 0 {
            let v = rel[i]
            guard v.isFinite else { continue }
            valid += 1
            if v > behindTable { hs.append(v) }
        }
        s.valid = Double(valid) / Double(subjectCount)
        guard s.valid >= minValid, hs.count >= 40 else { return .unsure("holes", basis: .depth, scores: s) }
        guard fit.inlierFraction >= minPlaneInliers else { return .unsure("noPlane", basis: .depth, scores: s) }
        guard fit.noise <= maxNoise else { return .unsure("noisy", basis: .depth, scores: s) }

        let tRaised = Float(max(raisedFloor, raisedNoiseFactor * fit.noise))
        let tHigh = Float(max(highFloor, highNoiseFactor * fit.noise))
        let sorted = hs.sorted()
        func q(_ f: Double) -> Double { Double(sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count) * f)))]) }
        s.p50 = q(0.5)
        s.p90 = q(0.9)
        s.p98 = q(0.98)
        let total = Double(hs.count)

        // High objects over the whole photo, so one that runs off the edge (a hand holding the sheet, a bag) is
        // recognised as such; only their pixels inside the subject count.
        var highAll = [UInt8](repeating: 0, count: n)
        var raisedCount = 0
        for i in 0..<n {
            let v = rel[i]
            guard v.isFinite else { continue }
            if v > tHigh { highAll[i] = 1 }
            if subject[i] != 0 && v > tRaised { raisedCount += 1 }
        }
        s.raised = Double(raisedCount) / total
        let cc = ImageOps.components(highAll, w, h)
        var atEdge = [Bool](repeating: false, count: cc.count + 1)
        for k in 1..<(cc.count + 1) {
            atEdge[k] = cc.x0[k] == 0 || cc.y0[k] == 0 || cc.x1[k] == w - 1 || cc.y1[k] == h - 1
        }
        var inSubject = [Int](repeating: 0, count: cc.count + 1)
        var peakOf = [Float](repeating: 0, count: cc.count + 1)
        var highCount = 0, edgeCount = 0
        for i in 0..<n where subject[i] != 0 && highAll[i] != 0 {
            let L = Int(cc.labels[i])
            highCount += 1
            if atEdge[L] { edgeCount += 1 }
            inSubject[L] += 1
            peakOf[L] = max(peakOf[L], rel[i])
        }
        s.high = Double(highCount) / total
        s.highAtEdge = Double(edgeCount) / total
        var largest = 0
        for k in 1..<(cc.count + 1) where !atEdge[k] && inSubject[k] > (largest == 0 ? 0 : inSubject[largest]) { largest = k }
        if largest > 0 {
            s.largestHigh = Double(inSubject[largest]) / total
            s.peak = Double(peakOf[largest])
            s.elongation = elongation(of: largest, labels: cc.labels, w: w, h: h)
        }
        let ownHigh = s.high - s.highAtEdge

        // Where the raised pixels are: the sheet's outer band (curled edges) or its interior.
        if raisedCount > 0 {
            let band = max(1, Int((Double(subjectCount).squareRoot() * 0.12).rounded()))
            let interior = ImageOps.morph(subject, w, h, band, dilate: false)
            var rim = 0
            for i in 0..<n where subject[i] != 0 && interior[i] == 0 {
                let v = rel[i]
                if v.isFinite && v > tRaised { rim += 1 }
            }
            s.edgeShare = Double(rim) / Double(raisedCount)
        }
        // A sheet that is bent, curled or lies on a book is a smooth surface: what a quadratic surface leaves over is
        // what stands up. Two starts — the table, and the sheet's own dominant plane — and the better fit counts.
        if quad != nil, s.raised > 0.02 {
            var starts = [fit.plane]
            var subjectIndices: [Int] = []
            subjectIndices.reserveCapacity(subjectCount)
            for i in 0..<n where subject[i] != 0 { subjectIndices.append(i) }
            if let own = TablePlane.fit(map, points: subjectIndices) { starts.append(own.plane) }
            for start in starts {
                guard let sheet = sheetSurface(map, subject: subject, start: start, noise: fit.noise) else { continue }
                var r2: [Float] = []
                r2.reserveCapacity(subjectCount)
                var up = 0
                for i in subjectIndices {
                    let d = map.disparity[i], v = rel[i]
                    guard DepthMap.isValid(d), v.isFinite, v > behindTable else { continue }
                    let x = (Double(i % w) + 0.5) / Double(w), y = (Double(i / w) + 0.5) / Double(h)
                    let r = Float((Double(d) - sheet.disparity(x: x, y: y)) / Double(d))
                    r2.append(r)
                    if r > tRaised { up += 1 }
                }
                guard !r2.isEmpty else { continue }
                let raisedShare = Double(up) / Double(r2.count)
                if let best = s.sheetRaised, best <= raisedShare { continue }
                let sr = r2.sorted()
                s.sheetP98 = Double(sr[min(sr.count - 1, Int(Double(sr.count) * 0.98))])
                s.sheetRaised = raisedShare
            }
        }

        // Noisy or low-quality depth: at most a question.
        let cap = fit.noise <= confidentNoise && !map.isLowQuality ? 1.0 : uncertainCap
        func verdict(_ k: ArtworkKind, _ c: Double, _ why: String) -> KindSuggestion {
            KindSuggestion(kind: k, confidence: min(c, cap), basis: .depth, reason: why, scores: s)
        }
        // 1. Nothing stands up from the table (drawings, stickers, flat collage).
        if s.p98 < max(levelP98, 3 * fit.noise), s.raised < 0.02, s.largestHigh < 0.003, s.highAtEdge < 0.02 {
            return verdict(.flat, 0.9, "level")
        }
        // 2. Something clearly stands up inside the photo.
        let tallArea = ownHigh >= 0.04 && s.largestHigh >= 0.02
        let tallPeak = s.peak >= 0.10 && s.largestHigh >= 0.008
        if tallArea || tallPeak {
            if quad != nil {
                // The sheet's own surface explains the height: bent paper, or a whole sheet lying on a book (or a box
                // top that looks like a sheet — hence only a question).
                if let sr = s.sheetRaised, let sp = s.sheetP98, sr < 0.01, sp < Double(tRaised) {
                    return s.raised <= 0.85 ? verdict(.flat, 0.65, "bentSheet") : verdict(.flat, 0.6, "raisedSheet")
                }
                if s.edgeShare >= 0.8 && s.raised * (1 - s.edgeShare) < 0.01 {
                    return verdict(.flat, 0.65, "curledEdges")
                }
                if s.elongation >= 4 && s.peak < 0.10 {
                    return verdict(.flat, 0.6, "fold")
                }
            } else if s.largestHigh >= 0.3, slabShare(map, labels: cc.labels, label: largest, noise: fit.noise) >= 0.9 {
                // No sheet outline and one big flat-topped block: a box craft — or a drawing on a book whose paper
                // edge wasn't found. Ask instead of switching.
                return verdict(.craft, 0.7, "slab")
            }
            let strong = ownHigh >= 0.10 || s.peak >= 0.10
            return verdict(.craft, strong ? 0.92 : 0.8, "tall")
        }
        // 3. Something tall only comes in from the photo's edge (a hand, another object): no opinion.
        if s.highAtEdge >= 0.02 {
            return .unsure("edgeObject", basis: .depth, scores: s)
        }
        // 4. Only low relief: stickers, cotton, thick paint — a collage on a sheet is a drawing.
        if s.high < 0.01, s.largestHigh < 0.003, s.raised < 0.25 {
            return verdict(.flat, quad != nil ? 0.8 : 0.6, "lowRelief")
        }
        // 5. In between: a gentle question at most.
        return verdict(.craft, 0.6, "someRelief")
    }

    /// No depth (or depth had no opinion): the photo's own cues. Capped below `KindSuggestion.switchConfidence`, so
    /// it only ever asks. Flat capture: no sheet found, and Vision sees a compact, clearly non-rectangular object; or
    /// the "sheet" is an outline only the brightness detector saw and the foreground is an object on it, not it
    /// (`looksLikeObjectOnTable`). Craft capture: Vision's document outline found a sheet, and the foreground is that sheet.
    static func imageCues(current: ArtworkKind, paper: PaperDetection?, foreground: ForegroundCues?,
                          scores: KindScores = KindScores()) -> KindSuggestion {
        var s = scores
        s.foreground = foreground
        if let paper {
            s.paper = paper.isGuess ? "guess" : paper.method.rawValue
            s.paperArea = paper.isGuess ? 0 : paper.quad.area
            if s.paperScore == nil { s.paperScore = paper.detectorScore }
        }
        switch current {
        case .flat:
            guard let paper, let f = foreground else { return .unsure("noCue", basis: .imageCues, scores: s) }
            if paper.isGuess {
                if f.area >= 0.03, f.area <= 0.6, f.touchedSides <= 1, f.fill < 0.62, f.instances <= 3 {
                    return KindSuggestion(kind: .craft, confidence: 0.6, basis: .imageCues, reason: "objectNoSheet", scores: s)
                }
            } else if looksLikeObjectOnTable(paper: paper, foreground: f) {
                return KindSuggestion(kind: .craft, confidence: 0.6, basis: .imageCues, reason: "objectOnTable", scores: s)
            }
        case .craft:
            guard let paper, !paper.isGuess, paper.method == .vision, paper.quad.area >= 0.2 else {
                return .unsure("noCue", basis: .imageCues, scores: s)
            }
            if foreground == nil || (foreground?.iouWithQuad ?? 0) >= 0.8 {
                return KindSuggestion(kind: .flat, confidence: 0.6, basis: .imageCues, reason: "sheetOnly", scores: s)
            }
        }
        return .unsure("noCue", basis: .imageCues, scores: s)
    }

    /// `looksLikeObjectOnTable`: Vision's foreground is at least this share of the photo (a small box seen at 0.5×)…
    static let tableObjectMinArea = 0.01
    /// …and at most this (a minority of the frame, not a sheet filling it).
    static let tableObjectMaxArea = 0.35
    /// It overlaps the outline less than this (the outline is not the object's own top)…
    static let tableObjectMaxIoU = 0.3
    /// …and the outline is at least this many times bigger.
    static let tableObjectAreaRatio = 3.0
    /// A foreground this much inside the outline's middle sits on it like a drawing on its sheet: no question.
    static let tableObjectMaxCentral = 0.9
    /// A 1.2.1-grade Vision document outline matching the foreground this well means it IS a sheet (white on white).
    static let sheetDocumentIoU = 0.5

    /// No depth, flat capture: the "paper" is probably the table under a 3-D object (a box on a white marble table:
    /// the brightness detector took the bright tabletop for the sheet, and the box sits in one corner of it). Only
    /// when every sign agrees, so drawings aren't asked about:
    /// - the outline came from the brightness detector alone — Vision's document outline, which finds real sheets
    ///   (busy colouring books and sticker books included), did not give it;
    /// - Vision's foreground is one compact thing (≤ 3 instances, ≤ 1 photo side) covering 1–35 % of the photo;
    /// - it is not the outline (IoU < 0.3) and the outline is ≥ 3× its size;
    /// - it is not in the outline's middle (a drawn figure on its sheet is): < 90 % of it inside the outline shrunk to
    ///   75 % about its centre — it reaches the outline's border band or beyond;
    /// - no 1.2.1-grade Vision document outline matches it (that is a sheet whose edge was too faint: white on white).
    /// A box in the very middle of a bright table is therefore not asked about either (conservative).
    static func looksLikeObjectOnTable(paper: PaperDetection, foreground f: ForegroundCues) -> Bool {
        guard !paper.isGuess, paper.method == .detector else { return false }
        guard f.instances <= 3, f.touchedSides <= 1, f.area >= tableObjectMinArea, f.area <= tableObjectMaxArea else {
            return false
        }
        guard let iou = f.iouWithQuad, iou < tableObjectMaxIoU, paper.quad.area >= tableObjectAreaRatio * f.area else {
            return false
        }
        guard let central = f.centralShare, central < tableObjectMaxCentral else { return false }
        if let doc = f.iouWithDocument, doc >= sheetDocumentIoU { return false }
        return true
    }

    /// Share of a component's readings within max(1.2 %, 3 × noise) of its own best plane (a flat-topped block ≈ 1).
    private static func slabShare(_ map: DepthMap, labels: [Int32], label: Int, noise: Double) -> Double {
        var idx: [Int] = []
        for i in 0..<labels.count where Int(labels[i]) == label { idx.append(i) }
        guard let top = TablePlane.fit(map, points: idx) else { return 0 }
        let r = TablePlane.relief(map, top.plane)
        let band = Float(max(TablePlane.ransacTolerance, 3 * noise))
        var on = 0, all = 0
        for i in idx where r[i].isFinite {
            all += 1
            if abs(r[i]) < band { on += 1 }
        }
        return Double(on) / Double(max(1, all))
    }

    /// How long and thin a component is: √(λ₁/λ₂) of its pixel covariance (1 = round; a crease line ≫ 4).
    private static func elongation(of label: Int, labels: [Int32], w: Int, h: Int) -> Double {
        var n = 0.0, mx = 0.0, my = 0.0
        for i in 0..<(w * h) where Int(labels[i]) == label {
            n += 1; mx += Double(i % w); my += Double(i / w)
        }
        guard n >= 3 else { return 0 }
        mx /= n; my /= n
        var xx = 0.0, xy = 0.0, yy = 0.0
        for i in 0..<(w * h) where Int(labels[i]) == label {
            let dx = Double(i % w) - mx, dy = Double(i / w) - my
            xx += dx * dx; xy += dx * dy; yy += dy * dy
        }
        xx /= n; xy /= n; yy /= n
        let tr = xx + yy, det = xx * yy - xy * xy
        let disc = max(0, tr * tr / 4 - det).squareRoot()
        let l1 = tr / 2 + disc, l2 = max(1e-6, tr / 2 - disc)
        return (l1 / l2).squareRoot()
    }

    /// A smooth sheet surface in disparity: d = plane + quadratic terms, fitted robustly (Tukey IRLS) inside the
    /// subject, starting from the table plane. Bent / curled paper follows it; clay and other objects stay above it.
    static func sheetSurface(_ map: DepthMap, subject: [UInt8], start: DepthPlane, noise: Double) -> SheetSurface? {
        let w = map.width, h = map.height
        var xs: [Double] = [], ys: [Double] = [], ds: [Double] = []
        for i in 0..<(w * h) where subject[i] != 0 {
            let v = map.disparity[i]
            guard DepthMap.isValid(v) else { continue }
            xs.append((Double(i % w) + 0.5) / Double(w) - 0.5)
            ys.append((Double(i / w) + 0.5) / Double(h) - 0.5)
            ds.append(Double(v))
        }
        let n = ds.count
        guard n >= 40 else { return nil }
        var p = [start.c, start.a, start.b, 0, 0, 0]
        func model(_ j: Int) -> Double {
            let x = xs[j], y = ys[j]
            return p[0] + p[1] * x + p[2] * y + p[3] * x * x + p[4] * x * y + p[5] * y * y
        }
        var scale = max(0.003, noise)
        for _ in 0..<8 {
            var abs1: [Double] = []
            abs1.reserveCapacity(n)
            for j in 0..<n {
                let r = abs((ds[j] - model(j)) / ds[j])
                if r < max(3 * scale, 0.02) { abs1.append(r) }
            }
            guard abs1.count >= 20 else { break }
            scale = max(0.0015, 1.4826 * TablePlane.median(abs1))
            let cut = 4.685 * scale
            var A = [Double](repeating: 0, count: 36), B = [Double](repeating: 0, count: 6)
            for j in 0..<n {
                let r = (ds[j] - model(j)) / ds[j]
                guard abs(r) < cut else { continue }
                let t = r / cut
                let wt = (1 - t * t) * (1 - t * t) / (ds[j] * ds[j])
                let x = xs[j], y = ys[j]
                let row = [1.0, x, y, x * x, x * y, y * y]
                for a in 0..<6 {
                    B[a] += wt * row[a] * ds[j]
                    for b in a..<6 { A[a * 6 + b] += wt * row[a] * row[b] }
                }
            }
            for a in 0..<6 { for b in 0..<a { A[a * 6 + b] = A[b * 6 + a] } }
            guard let sol = LinearSolve.solve(A, B, n: 6) else { break }
            p = sol
        }
        return SheetSurface(coefficients: p)
    }
}

/// Quadratic surface in disparity over normalized photo coordinates (centred on ½, ½).
struct SheetSurface: Sendable, Equatable {
    var coefficients: [Double]

    func disparity(x: Double, y: Double) -> Double {
        let p = coefficients, u = x - 0.5, v = y - 0.5
        return p[0] + p[1] * u + p[2] * v + p[3] * u * u + p[4] * u * v + p[5] * v * v
    }
}

extension Quad {
    /// This outline scaled by `f` about the mean of its corners (f < 1 shrinks it).
    func scaledAboutCenter(_ f: Double) -> Quad {
        let cx = (topLeft.x + topRight.x + bottomRight.x + bottomLeft.x) / 4
        let cy = (topLeft.y + topRight.y + bottomRight.y + bottomLeft.y) / 4
        func s(_ p: NormPoint) -> NormPoint { NormPoint(x: cx + (p.x - cx) * f, y: cy + (p.y - cy) * f) }
        return Quad(topLeft: s(topLeft), topRight: s(topRight), bottomRight: s(bottomRight), bottomLeft: s(bottomLeft))
    }

    /// Point (normalized, top-left origin) inside this convex outline (edges included).
    func containsNormalized(x: Double, y: Double) -> Bool {
        let p = points
        var pos = false, neg = false
        for i in 0..<4 {
            let a = p[i], b = p[(i + 1) % 4]
            let cross = (b.x - a.x) * (y - a.y) - (b.y - a.y) * (x - a.x)
            if cross > 1e-12 { pos = true } else if cross < -1e-12 { neg = true }
            if pos && neg { return false }
        }
        return true
    }
}
