import Foundation

// 1.5 自動判斷畫作／勞作 (flat drawing vs 3-D craft).
//
// With depth (the camera embeds it where the device supports it; Portrait photos have it): fit the table plane
// robustly, then look at how high things stand above it inside the subject region (the paper outline when one was
// found, else the middle of the photo). Without depth: the photo's own cues (paper outline, Vision's foreground mask)
// — conservative, and only ever a suggestion the parent taps; it never switches by itself.
// All heights are fractions of the distance to the table (≈ 3.5 mm per 1 % at 35 cm), measured along the ray.
//
// fix/kind-realdata (TestFlight 1.5.0, two takeaway cups judged "unsure" with relief printed as 0.0 %): the zeros were
// never measured — the plane fit on the ring around a false "paper" outline (the brightness detector's outline on the
// cup) had too few inliers (12 % / 28 %), the check stopped before the relief percentiles, and the card printed their
// defaults. Now: the diagnostics say "not measured"; far background (the wall / room behind, the floor past the table's
// edge) is kept out of the table fit and never counts as a tall object; a rejected outline falls back to the middle of
// the photo (only a question then); a flat verdict on an untrusted outline is cross-checked against the middle; depth
// that is degenerate or does not line up with the photo is not trusted; and the photo's own cues still get their say.
//
// 12/9 second round (cards A–E, 1× with depth): the Apple maker-note "focus range" is no focus distance (1.0–2.4 against
// 0.2 m measured, every time) and no longer caps anything; high readings are one object only where the depth runs on
// without a jump (`linkedComponents`: a tumbler in front of a laptop is not one thing running off the photo's edge);
// the middle of the photo may take its table from the lower half of the margin when a tall object and the room behind
// leave the table under 45 % of it (only asks then); and the photo cues ask about an object beside a detector "sheet".
//
// 12/9 third round (ce2ee55 on the device): crafts switched correctly (cups, an iPad in its case), but flat things on a
// sheet Vision found — a contact book in a clear sleeve, two layered paper collages — were asked "craft" (`someRelief`,
// earlier `tall`): a booklet's thickness, a sleeve's edge, lifted or curled layers. On a Vision sheet such low relief
// that the sheet's own smooth surface explains is paper now (`liftedPaper`). The automatic switch stays (depth ≥ 0.75).
//
// 12/9 fourth round: a stuffed heart under the brightness detector's outline floated wholesale above the table and was
// read as a sheet on a book, vetoed, and nothing was asked: such an outline is an object's top now (`objectTopHeight`:
// at least 3.5 cm, a real height — review: 10 % of the distance let drawings on a book switch at 1×).
//
// 1.6 (fix/v16-kind): "furniture-sized" (12/10 round 6: a coffee table's top under the detector's outline) also looks
// at the outline's real size — its corners on the plane of its own readings, through the lens's field of view
// (`outlineSize`): a 16–20 cm cardboard-box craft (~30 cm) seen from straight above, its top filling the photo, was
// taken for a table and neither switched nor asked. Under `tableTopSpan` 40 cm it is no table; a whole coffee table
// under 40 % of the photo is one from `tableTopBigSpan` 65 cm; otherwise round 6's rule. A flat verdict on a table top
// never switches by itself, and the middle of the photo still cross-checks it (review: a craft beside or on the table
// was switched to 畫作, or kept as 畫作 with confidence).
//
// fix/kind-tables: a whole children's table (55–63 cm) in the photo, seen from standing height, was "something 45 cm
// tall": the drawing on it switched to 勞作 — whether the outline was the table top, the drawing itself (its ring mostly
// the floor, or too small to use) or nothing was found. Now the level surface under the outline, or on top of the tall
// thing in the middle of the photo, is measured (`levelSurface`: its real size and how high it is, straight up from the
// floor): table-high and table-sized, it is a table (`isTable`), and only what stands on it is judged. Nothing there:
// no verdict (the photo's cues decide) — or a question, when it may be a box craft all the same (`boxOrTable`: its sides
// are solid down to the floor, or it is open underneath but only as high as such a craft).

/// What the editor should do with a suggestion.
enum KindAction: Sendable, Equatable {
    /// Nothing (same kind, or not sure enough).
    case keep
    /// Switch now and show 「已切換成…」 with a one-tap 改回 (depth only, confident).
    case switchTo(ArtworkKind)
    /// Ask gently (「這張像是…嗎？」); switching is the parent's tap.
    case suggest(ArtworkKind)
}

/// Numbers behind a suggestion, for the TestFlight diagnostics card (Diagnostics), its JSON export and the unit tests.
struct KindScores: Sendable, Equatable, Encodable {
    var hasDepth = false
    /// "160×120 (768×576)".
    var depthSize = ""
    /// How the file stored the map ("disparity16", …).
    var depthType = ""
    var depthAbsolute = false
    var depthFiltered = true
    var depthLowQuality = false
    /// Whole map: median distance (metres, when the disparity looks metric) and spread ((p98 − p2) / median of the
    /// disparity). A spread of almost nothing is a degenerate map.
    var mapDistance: Double?
    var mapSpread = 0.0
    /// The depth camera's focal length over the photo's (1 = same field of view), when both are known.
    var fovRatio: Double?
    /// "quad" (paper outline) / "center" (middle of the photo).
    var region = ""
    /// "ring" (around the subject) / "all" / "lower" (the lower half of the margin: `weakPlane`).
    var planeSource = ""
    /// Share of the subject region with a reading.
    var valid = 0.0
    /// Share of the readings the plane was judged on (the ring, …) that lie on it.
    var planeInliers = 0.0
    /// Accepted from the lower half of the margin with fewer inliers (`KindClassifier.weakPlaneInliers`): only asks.
    var weakPlane = false
    /// Share of the subject's readings on the plane, and of the ring's behind (below) it — when measured.
    var planeOnSubject: Double?
    var planeBehind: Double?
    /// Table noise, fraction of the distance.
    var noise = 0.0
    /// Metres at the middle of the photo, when the disparity looks metric — of the fitted plane, also a rejected one
    /// (`planeAccepted` false: then it may be the wall behind, not the table).
    var distance: Double?
    /// The plane passed the inlier / noise checks.
    var planeAccepted = false
    /// Median distance of the subject region (metres, when metric-looking).
    var subjectDistance: Double?
    /// Share of the subject region dropped as far background (wall, room, floor past the table's edge).
    var background = 0.0
    /// The relief numbers below were computed (false: the check stopped earlier, they are not zeros).
    var measured = false
    /// Relief quantiles in the subject region (fraction of the distance).
    var p50 = 0.0
    var p90 = 0.0
    var p98 = 0.0
    /// Share of the subject above the "raised" / "high" lines.
    var raised = 0.0
    var high = 0.0
    /// High pixels belonging to objects that run off the photo's edge (a hand, other things on the table), and the
    /// highest of them inside the subject.
    var highAtEdge = 0.0
    var edgePeak = 0.0
    /// Largest high object that stays inside the photo: share of the subject, its peak, how long and thin it is, and
    /// whether only a depth edge keeps it apart from something running off the photo's edge (`splitMinShare`).
    var largestHigh = 0.0
    var largestSplit = false
    /// …and that piece is big and clearly tall, so the split doesn't hold the verdict to a question (12/10 round 6).
    var splitSure = false
    var peak = 0.0
    /// …that peak in metres (× the table's distance under the subject), when the disparity looks metric.
    var peakHeight: Double?
    /// The highest point of any high object inside the photo (not only the largest one's): a small clay figure on a
    /// lifted sheet is not the largest object there (12/9 review).
    var tallest = 0.0
    var elongation = 0.0
    /// Share of the raised pixels in the outer band of the subject (curled sheet edges).
    var edgeShare = 0.0
    /// Paper outline only: relief left after a smooth (quadratic) sheet surface is taken out.
    var sheetP98: Double?
    var sheetRaised: Double?
    /// …and its 99.5th percentile, which still sees an object covering ~0.5 % of the sheet (p98 needs ~2 %).
    var sheetP995: Double?
    /// The outline's region could not be judged (its reason and ring inliers); the middle of the photo was used.
    var fallback = ""
    /// …and that verdict was held to a question (12/10 round 5: unless the middle is clean, `isStrongMiddle`).
    var fallbackCapped = false
    /// 12/10 round 5: the outline floats (an object's top, or 2–3.5 cm) and the middle of the photo gave the verdict.
    var judgedOnMiddle = false
    /// A flat verdict on the outline that the middle of the photo contradicted (its verdict).
    var crossCheck = ""
    /// 12/9 round 4: the (brightness detector's) outline floats wholesale above the table — the top of an object, not a
    /// sheet (`KindClassifier.objectTopHeight`). The render doesn't warp to it on a craft verdict (`flatRenderSkipsOutline`).
    var outlineOnObject = false
    /// …and how high it floats (metres: p50 × the table's distance under it), when the disparity looks metric.
    var objectTopHeight: Double?
    /// 12/10 round 6: the outline floated this high and was furniture-sized — a table top (`KindClassifier.tableTopHeight`);
    /// the verdict is about what lies on it, measured on its own plane.
    var tableTopHeight: Double?
    /// 1.6: the floating outline's real size (metres, longer and shorter side: `KindClassifier.outlineSize`), when it
    /// was worked out (it floated ≥ `tableTopHeight` and the plane under its corners is metric).
    var outlineLong: Double?
    var outlineShort: Double?
    /// …the table top was admitted by that size alone (`tableTopBigSpan`: under 40 % of the photo, inside it), not by
    /// round 6's rule (diagnostics: the card's "(by size)").
    var tableTopBySize = false
    /// fix/kind-tables: the table the outline lies on (its ring was the floor), or that stands in the middle of the photo
    /// (`tableInMiddle`): its top's height, straight up from the floor, its longer and shorter side (metres), and how
    /// much of what shows below its near side is a solid side, not the floor (`KindClassifier.solidShare`).
    var tableHeight: Double?
    var tableLong: Double?
    var tableShort: Double?
    var tableSolid: Double?
    var tableInMiddle = false
    /// …and the biggest thing standing right beside that table, all of it in the photo: its readings over the top's.
    var besideTable = 0.0
    /// fix/round4-kind: depth knows a table (`tableHeight`, or the outline is its top: `tableTopHeight`) and found nothing
    /// tall on it, wherever the outline lies. The photo's shapes don't ask then (`KindClassifier.imageCues`).
    var emptyTable = false
    /// Apple maker note 0x000C as read (`PhotoInfo.focusNear` / `focusFar`): diagnostics only. 12/9 real cards: it is no
    /// focus distance in metres (1.00–1.62 / 2.16–2.19 / 1.34–2.45 against 0.20–0.22 m measured), so nothing uses it.
    var focusNear: Double?
    var focusFar: Double?
    /// Depth's own verdict when the photo's cues answered instead ("unsure (noPlane)").
    var depthVerdict = ""
    /// The lens that took the photo, from its EXIF (`PhotoInfo.lensSummary`).
    var lens = ""
    /// "vision" / "detector" / "guess" and the outline's share of the photo (its AREA, not a confidence).
    var paper = ""
    var paperArea = 0.0
    /// The brightness detector's own score (0…1), when it produced an outline.
    var paperScore: Double?
    var foreground: ForegroundCues?
    /// fix/kind-labels: Vision's labels for the photo, best first (`KindLabels.exported`) — when the cues used them, and
    /// always with the test tools on. Older exports don't have them.
    var labels: [KindLabels.Label]?
    /// …and how long Vision took for them (the first photo also loads its model).
    var labelMilliseconds: Double?

    /// The diagnostics card's lines (plain ASCII-ish, no localization: owner's test tool).
    var lines: [String] {
        func pct(_ v: Double) -> String { String(format: "%.1f%%", v * 100) }
        func m(_ v: Double) -> String { String(format: "%.2fm", v) }
        var out: [String] = []
        if !lens.isEmpty { out.append(lens) }
        if hasDepth {
            var head = "depth \(depthSize)"
            if !depthType.isEmpty { head += " \(depthType)" }
            head += depthAbsolute ? " abs" : " rel"
            if !depthFiltered { head += " raw" }
            if depthLowQuality { head += " lowQ" }
            if let mapDistance { head += " · map ~\(m(mapDistance))" }
            head += " spread \(pct(mapSpread))"
            if let fovRatio { head += String(format: " · fov ×%.2f", fovRatio) }
            out.append(head)
            if !planeSource.isEmpty {
                var plane = "region \(region) · plane \(planeSource) \(pct(planeInliers))"
                if let distance { plane += " ~\(m(distance))" }
                if weakPlane { plane += " (weak)" } else if !planeAccepted { plane += " (rejected)" }
                if weakPlane || !planeAccepted, let on = planeOnSubject, let behind = planeBehind {
                    plane += " on \(pct(on)) behind \(pct(behind))"
                }
                plane += " · noise \(pct(noise)) · valid \(pct(valid))"
                if background > 0 { plane += " · bg \(pct(background))" }
                if let subjectDistance { plane += " · subj ~\(m(subjectDistance))" }
                out.append(plane)
            } else if !region.isEmpty {
                out.append("region \(region)")
            }
            if measured {
                out.append("relief p50 \(pct(p50)) p90 \(pct(p90)) p98 \(pct(p98))")
                let edgeTop = highAtEdge > 0 ? " (peak \(pct(edgePeak)))" : ""
                let split = largestSplit ? (splitSure ? " split (sure)" : " split") : ""
                let top = tallest > peak ? " top \(pct(tallest))" : ""
                out.append("raised \(pct(raised)) high \(pct(high)) edgeObj \(pct(highAtEdge))\(edgeTop) · obj \(pct(largestHigh))\(split) peak \(pct(peak))\(top) elong \(String(format: "%.1f", elongation)) · rim \(pct(edgeShare))")
                if let sheetP98, let sheetRaised {
                    let p995 = sheetP995.map { " p99.5 \(pct($0))" } ?? ""
                    out.append("sheet p98 \(pct(sheetP98))\(p995) raised \(pct(sheetRaised))")
                }
            } else {
                out.append("relief not measured")
            }
            if !fallback.isEmpty {
                out.append("outline rejected (\(fallback)) → middle of photo" + (fallbackCapped ? ", ask only" : ""))
            }
            if !crossCheck.isEmpty {
                let table = emptyTable && tableHeight == nil ? " (a table, nothing tall on it)" : ""
                out.append("middle of photo says \(crossCheck)\(table) → no flat verdict")
            }
            if outlineOnObject {
                let cm = objectTopHeight.map { String(format: " ~%.1fcm", $0 * 100) } ?? ""
                out.append("outline floats above the table\(cm) → an object's top, not a sheet")
            } else if judgedOnMiddle, let h = objectTopHeight {
                out.append(String(format: "outline floats ~%.1fcm → middle of photo, ask only", h * 100))
            }
            if judgedOnMiddle, outlineOnObject { out.append("judged on the middle of the photo") }
            let size = outlineLong.flatMap { l in outlineShort.map { String(format: " ~%.0f×%.0fcm,", l * 100, $0 * 100) } } ?? ""
            if let t = tableTopHeight {
                out.append(String(format: "outline floats ~%.1fcm,%@ furniture-sized%@ → a table top: judged on its own plane",
                                  t * 100, size, tableTopBySize ? " (by size)" : ""))
            } else if let l = outlineLong, !size.isEmpty, tableHeight == nil {
                let limit = l < KindClassifier.tableTopSpan ? KindClassifier.tableTopSpan : KindClassifier.tableTopBigSpan
                out.append(String(format: "outline%@ under %.0fcm → no table", String(size.dropLast()), limit * 100))
            }
            if let tableHeight, let tableLong, let tableShort {
                let sides = tableSolid.map { String(format: ", sides %.0f%% solid", $0 * 100) } ?? ""
                let beside = (besideTable > 0 ? String(format: ", beside it %.0f%%", besideTable * 100) : "")
                    + (emptyTable ? ", nothing tall on it" : "")
                out.append(String(format: "table ~%.0fcm high, ~%.0f×%.0fcm%@%@, %@ → judged on it", tableHeight * 100,
                                  tableLong * 100, tableShort * 100, sides, beside,
                                  tableInMiddle ? "in the middle of the photo" : "under the outline"))
            }
        } else {
            out.append("depth none")
        }
        if let focusNear, let focusFar {
            out.append(String(format: "makernote 0x0C %.2f–%.2f (raw, unused)", focusNear, focusFar))
        }
        if !depthVerdict.isEmpty { out.append("depth said \(depthVerdict) → photo cues") }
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
            if let fit = f.quadFit, let r = f.quadAspect { line += String(format: " quad %.2f %.2f:1", fit, r) }
            if let o = f.overlap(quadArea: paperArea) { line += String(format: " out %.2f unc %.2f", o.outside, o.uncovered) }
            out.append(line)
        }
        if let labels {
            let l = KindLabels(Dictionary(labels.map { ($0.name, $0.score) }, uniquingKeysWith: max))
            let top = labels.prefix(6).map { String(format: "%@ %.2f", $0.name, $0.score) }.joined(separator: ", ")
            let time = labelMilliseconds.map { String(format: " · %.0f ms", $0) } ?? ""
            out.append(String(format: "labels craft %.2f flat %.2f%@ · ", l.craft, l.flat, time) + (top.isEmpty ? "none" : top))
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

    /// Never switches without depth; never asks below `suggestConfidence`; nothing when it agrees. 1.6: a flat verdict
    /// about what lies on a table top (`KindScores.tableTopHeight`) only asks — a craft standing beside the table, or a
    /// low one on it, leaves the table's own plane flat (review of the 1.6 table-top rule). Its confidence is kept, so
    /// the photo's cues stay silent for drawings on a coffee table (`needsImageCues`).
    func action(current: ArtworkKind) -> KindAction {
        guard let kind, kind != current else { return .keep }
        let mayAsk = confidence >= Self.suggestConfidence
        if basis == .depth && confidence >= Self.switchConfidence {
            if kind == .flat && scores.tableTopHeight != nil { return .suggest(kind) }
            return .switchTo(kind)
        }
        return mayAsk ? .suggest(kind) : .keep
    }

    /// "craft 0.70 (tall)" / "unsure (noPlane)".
    var short: String {
        guard let kind else { return "unsure (\(reason))" }
        return String(format: "%@ %.2f (%@)", kind.rawValue, confidence, reason)
    }

    /// One line for the diagnostics card.
    var verdict: String {
        let k = kind.map(\.rawValue) ?? "unsure"
        return String(format: "→ %@ %.2f (%@) · %@", k, confidence, reason, basis.rawValue)
    }
}

/// Shape of Vision's foreground mask (no depth): how much of the photo, how box-like, whether it is the sheet.
struct ForegroundCues: Sendable, Equatable, Codable {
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
    /// 12/11 round 7: how well the mask's main piece fills its largest quadrilateral (`PaperDetector.maskSheet` on the
    /// ≤ 200 px grid: a sheet ≈ 0.95, a disc ≈ 0.64), and that quad's real aspect (long / short, the default lens).
    var quadFit: Double? = nil
    var quadAspect: Double? = nil

    /// …a flat, rectangular thing (≥ `sheetFit`, aspect ≤ `sheetMaxAspect`): without depth far more likely a sheet
    /// (a coloured brochure no outline found) than a craft — `objectNoSheet` doesn't ask about it.
    static let sheetFit = 0.88
    static let sheetMaxAspect = 2.0
    var looksLikeASheet: Bool { (quadFit ?? 0) >= Self.sheetFit && (quadAspect ?? .infinity) <= Self.sheetMaxAspect }

    /// The paper outline's "middle" for `centralShare`.
    static let centralScale = 0.75

    /// From the IoU, this mask's area and the outline's (`quadArea`, share of the photo): the share of the mask
    /// OUTSIDE the outline, and the share of the outline the mask does NOT cover. A drawing on its sheet: outside ≈ 0.
    /// The sheet inside a bigger thing (a panel on a book cover): uncovered ≈ 0. An object the outline only half sits
    /// on (a white cup taken for paper): both clearly above 0. nil without an outline.
    func overlap(quadArea q: Double) -> (outside: Double, uncovered: Double)? {
        guard let iou = iouWithQuad, area > 0, q > 0 else { return nil }
        let inter = min(min(area, q), max(0, iou * (area + q) / (1 + iou)))
        return ((area - inter) / area, (q - inter) / q)
    }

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
        // on the same ≤ 200 px grid (the mask may be the craft preview's, ~1600 px)
        let sheet = PaperDetector.maskSheet(on.map { $0 != 0 ? UInt8(255) : 0 }, width: w, height: h)
        return ForegroundCues(area: Double(count) / Double(w * h), fill: Double(count) / max(1, box),
                              touchedSides: touched, instances: instances, iouWithQuad: iou,
                              centralShare: central, iouWithDocument: document.map(overlap),
                              quadFit: sheet?.fit, quadAspect: sheet?.aspect)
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
    /// 12/9 card C (the middle of the photo only): a tumbler standing in the middle with a fan and a laptop behind left
    /// the table 42.9 % of the margin (a clean plane at 0.25 m, noise 0.3 %), and the 45 % rule threw it away. When the
    /// margin gives less than `minPlaneInliers`, the table is fitted again on the margin's lower half (rows from
    /// `lowerFrom` down: the near table in an upright photo, never the wall or shelf behind). That plane is used when it
    /// is clean there (≥ `minPlaneInliers` of the lower half, noise ≤ `confidentNoise`), covers ≥ `weakPlaneInliers` of
    /// the whole margin, shows inside the subject region too (≥ `weakPlaneOnSubject` of its readings on it — not a
    /// floor behind the table), and leaves ≤ `weakPlaneMaxBehind` of the margin behind it (not a box top above the real
    /// table). Its verdicts are capped at `uncertainCap`: a question, never a switch.
    static let lowerFrom = 0.5
    static let weakPlaneInliers = 0.35
    static let weakPlaneOnSubject = 0.15
    static let weakPlaneMaxBehind = 0.2
    /// 12/9 card B: high readings are one object only where neighbouring readings differ by at most this share of the
    /// nearer one's disparity. A tumbler (0.2 m) in front of a laptop screen (0.3 m and more) is two objects; the
    /// screen runs off the photo's edge, the tumbler does not. A hand stays one surface from the edge onto the sheet.
    static let linkJump: Float = 0.08
    /// …but a piece split off that way from something that runs off the photo's edge is its own object only from this
    /// share of the subject (the `tallArea` object size; the tumbler was 14–30 %): small pieces of background clutter
    /// (a fan's grill, books) stay with the edge. Without a paper outline such a piece only asks (`uncertainCap`).
    static let splitMinShare = 0.02
    /// An untrusted outline (the brightness detector's) that a tall thing runs into from the photo's edge — ≥ 10 % of
    /// the outline, ≥ 35 % of the distance above the table (≈ 12 cm at 35 cm; a hand holding a sheet stands a few cm)
    /// — asks (`tallAtEdge`, 0.6) instead of having no opinion. A Vision outline keeps the hand rule (no opinion).
    static let edgeTallShare = 0.10
    static let edgeTallPeak = 0.35
    /// 12/9 third round: on a sheet Vision found (a trusted outline), low things are paper — a booklet's thickness, a
    /// clear sleeve's edge, lifted or curled collage layers — unless something clearly stands above the sheet's own
    /// smooth surface (cards: a contact book in a sleeve, peak 9.7 %, high 3.0 %, sheet p98 1.6 %; two layered collages,
    /// peak 9.0 / 7.0 %, high 4.6 / 3.0 %, sheet p98 2.5 / 1.7 % — asked "craft" by `tall` / `someRelief`). Paper when
    /// every high object inside the photo stays under `paperPeak` of the distance (≈ 4 cm at 35 cm; `KindScores.tallest`),
    /// high pixels and the largest object are at most `paperHigh` of the sheet, at least `paperRaised` of the sheet is
    /// lifted (layers and curl lift much of it; one object on a flat sheet does not), nothing stands above the sheet's
    /// smooth surface by the "high" line even at its 99.5th percentile (`sheetP995`: a 3 cm clay figure on a lifted sheet
    /// covers too little of it for p98), and that surface leaves under `paperResidual` at its p98 — or the lifted part is
    /// mostly the sheet's outer band (≥ `curlRim`) with p90 under `curlP90` and the p98 leftover under the "high" line.
    /// (704b5db compared the largest object's peak and p98 only, which hid small crafts on a lifted sheet: review.)
    static let paperPeak = 0.12
    static let paperHigh = 0.06
    static let paperRaised = 0.15
    static let paperResidual = 0.03
    static let curlRim = 0.5
    static let curlP90 = 0.05
    /// 12/9 round 4 (a stuffed fabric heart, ~4.5 cm, on a black table; the brightness detector's outline on its top): the
    /// whole outline floated above a well-fitted table ring (p50 14 %, raised 97 %, ring 87.7 %), its smooth top read as
    /// a sheet lifted on a book (`raisedSheet`), the middle of the photo disagreed, and nothing was asked. An untrusted
    /// outline whose inside floats at least `objectTopHeight` above the table — p50 × the table's distance under it — over
    /// at least `objectTopRaised` of it is an object's top: no sheet checks, judged as the object (`tall`). A real height,
    /// not a share of the distance (review): at 1× (0.20–0.26 m) a drawing on a 2.5–3 cm book is 10–12 % of the
    /// distance, yet only 2.5–3 cm. When the disparity isn't metric, the relative `objectTopP50` stands in, and such a
    /// verdict only asks (`uncertainCap`). Vision outlines keep the sheet checks (a drawing lying on a box: only asks).
    static let objectTopHeight = 0.035
    static let objectTopP50 = 0.10
    static let objectTopRaised = 0.8
    /// 12/10 round 5 (a restaurant table at 1×: a melamine bowl, a white bowl, a power bank). A floating outline:
    /// - ≥ `objectTopHeight` (an object's top): when the inside's own verdict isn't craft (the bowl under the outline is
    ///   joined to something running off the photo: edgeObject), the middle of the photo judges the whole object (only
    ///   asks unless it says `tall`); when that has no craft verdict either, a clearly curved top (the smooth surface
    ///   leaves `curvedTop` or more at p99.5, over ≥ `curvedTopArea` of the outline: soup and walls; a held sheet is
    ///   flat — a thumb on it moves p99.5 too, but covers ~1–2 %) still asks (`floatingTop`, 0.6).
    /// - `floatMinHeight` … `objectTopHeight` (a 3 cm power bank — or a drawing on a 3 cm box): a craft verdict, its own
    ///   or the middle of the photo's, only asks.
    /// A rejected outline's middle-of-photo verdict may switch when that analysis is clean: a full verdict (`tall`,
    /// ≥ 0.75), a sure plane with ≥ `strongInliers` of the margin on it, nothing high at the photo's edge, the object
    /// ≥ `strongObject` of the region and ≥ `strongHeight` tall. Otherwise it only asks, as before.
    static let floatMinHeight = 0.02
    static let curvedTop = 0.03
    static let curvedTopArea = 0.08
    /// 12/10 round 6 (cards from the a6c4519 build). The tallest object on a sheet (`KindScores.tallest`, paper checks)
    /// only counts when it lies on it: ≥ `tallestInside` of its high pixels inside the outline and ≥ `tallestMinShare`
    /// of the outline (not a sliver of something beside it, not a glare speck on a clear sleeve: a folder of school
    /// papers read "top 21.7 %" and was asked).
    static let tallestInside = 0.5
    static let tallestMinShare = 0.001
    /// …without an outline, a big object (≥ `splitSureObject` of the region) kept apart from an edge object only by a
    /// depth step may switch when it is clearly tall (peak ≥ `splitSureHeight`): a tumbler between a cup and a jar that
    /// run off the photo was only asked.
    static let splitSureObject = 0.10
    static let splitSureHeight = 0.05
    /// …a floating untrusted outline that is furniture-sized — ≥ `tableTopHeight` above the ring's plane, and
    /// ≥ `tableTopArea` of the photo or running off its edge (`highAtEdge` ≥ `tableTopEdge`) — is a table top seen from
    /// standing height (the ring is the floor), not an object's top: what lies on it is judged, on the table top's own
    /// plane (`KindScores.tableTopHeight`, plane "top"). A drawing on a coffee table was asked "craft?".
    static let tableTopHeight = 0.15
    static let tableTopArea = 0.4
    static let tableTopEdge = 0.5
    /// 1.6 (fix/v16-kind): "furniture-sized" by the outline's REAL size when it can be worked out (`outlineSize`): its
    /// longer side ≥ `tableTopSpan` (a coffee table ~70 cm, a 55–63 cm children's table; a big cardboard-box craft ~30 cm, 16–20 cm tall, seen from
    /// straight above, its top filling ≥ 40 % of the photo, was taken for a table: no switch, no question). An outline
    /// running off the photo (`highAtEdge` ≥ `tableTopEdge`) shows only part of itself: still a table top, as in round 6.
    /// No real size (no metric plane at its corners): the round-6 area rule (≥ `tableTopArea` of the photo).
    /// 40 cm, not 50 (re-review of 1.6): depth can measure 6–20 % short, and a 55 × 40 cm children's table filling
    /// ≥ 40 % of the photo then reads ~42 cm — at 50 cm its drawing was switched to 勞作 (1.5 kept it). A 30 × 40 cm box
    /// read ≥ 10 % long misses (≥ 40 cm: round 6's table, no verdict, as in 1.5): the acceptable direction.
    static let tableTopSpan = 0.40
    /// …and an outline under `tableTopArea` of the photo that doesn't run off it is a table top only from this real
    /// longer side (review of 1.6: round 6 judged such a top as an object's — right for 55–60 cm box crafts, ~53–58 cm
    /// measured, wrong for a whole 70 × 45 cm coffee table seen from standing height, ~68 cm). A table missed here is
    /// judged as in 1.5. (65 cm in 1.6.0; fix/kind-tables: depth can read 20 % long, and a 60 × 45 cm box craft is then
    /// 70–72 cm. Coffee tables are told by their height now — `tallTableHeight` — and a lower top of 65–75 cm only when
    /// it is seen to be open underneath: `tableTopOpenSpan`, at most `openSides` of its sides solid.)
    static let tableTopBigSpan = 0.75
    static let tableTopOpenSpan = 0.65
    static let openSides = 0.5
    /// fix/kind-tables: a whole 55–63 cm children's table under 40 % of the photo. Its size is a big box craft's (55 × 40,
    /// 60 × 45 cm), its height isn't: table tops stand 42–52 cm off the floor, those crafts 20–25 cm. So the level surface
    /// under the outline — or on top of the tall thing in the middle of the photo — is a table from `tallTableSpan` and
    /// `tallTableHeight`. The height is straight up from the floor, not along the ray (`objectTopHeight`: a 25 cm box seen
    /// at 45° floats 36 cm along it, as much as a 42 cm table from above read 20 % short). Depth's scale can be 20 % off:
    /// a 42 cm table is at least 33.6 cm, a 25 cm box at most 30 cm; 55 cm is at least 44 cm, less its blurred edges.
    static let tallTableHeight = 0.32
    static let tallTableSpan = 0.38
    /// …and at least this long for its height (a ratio: depth's scale doesn't matter), unless it is seen to be open
    /// underneath. Tables are 0.79 (a 60 × 40 cm desk 76 cm high) and up, children's tables 1.06; the flat top of a cardboard
    /// castle on a children's table (it hides that table when seen from above) 0.49–0.63, a 40 × 30 × 60 cm robot 0.67.
    static let tallTableShape = 2.0 / 3
    /// …parallel to the floor (within 20°: the cosine), and filling at least this much of its rectangle (a table top with
    /// things on it does; a thin band of something curved doesn't).
    static let surfaceLevel = cos(20 * Double.pi / 180)
    static let surfaceFill = 0.4
    /// (Under something big standing on it: most of it is hidden.)
    static let hiddenTableFill = 0.2
    /// …the outline is that table's top when the two overlap this much (intersection / union), else a sheet lying on it.
    static let outlineIsTable = 0.6
    /// A table is open underneath; a box craft as high and as big is not. When nothing stands on such a top and at least
    /// this share of what shows below its near side is a side going down, not the floor, the parent is asked (`boxOrTable`).
    /// Synthetic scenes: tables 0.02–0.31, with storage bins or a chair in front up to 0.84, boxes 0.98–1.
    static let solidSides = 0.85
    /// …and a lower top (20–32 cm) of a box craft's size that is seen to be open underneath (≤ `openSides`) is a low folding
    /// table — or a box craft open to the front: asked about too, not switched. (So is a high one too narrow for a table.)
    static let lowTableHeight = 0.20
    /// …and so is a big thing right beside such a top (`KindScores.besideTable`), all of it in the photo: a big craft that
    /// hides the corner it stands on, or a child next to the table.
    static let besideShare = 0.5
    /// The lens when neither the photo's EXIF nor the depth calibration says (focal length / long side of the frame):
    /// the 1× camera, 24 mm equivalent — depth only comes from it (or a Portrait photo).
    static let assumedFocal = 24 * 1.25 / 43.27
    static let strongInliers = 0.7
    static let strongObject = 0.05
    static let strongHeight = 0.035
    /// Without a paper outline the subject is the photo minus this margin; the margin is where the table is fitted.
    static let centerMargin = 0.12
    /// Readings this far behind the table (the floor beyond its edge, a far wall) are not part of the subject.
    static let behindTable: Float = -0.25

    /// fix/kind-realdata: readings farther than this many times the subject's own median distance are kept out of the
    /// table fit, and readings farther than this many times the table under the subject are background (a wall, the
    /// room, the floor past the table's edge): not the subject, never a tall object.
    static let farFactor = 2.0
    /// …and so are readings where the table plane runs out (its disparity under this share of the table under the
    /// subject: beyond the table's horizon, where "height above the table" means nothing).
    static let horizonShare = 0.1
    /// A map whose readings barely differ ((p98 − p2) / median under 0.3 %) is degenerate: real maps of a level table
    /// still show 1 % or more (noise alone).
    static let minMapSpread = 0.003
    /// The depth camera's field of view must match the photo's within this factor (focal-length ratio); otherwise
    /// the map is judged on the middle of the photo only, and only asks.
    static let fovTolerance = 1.25
    /// When the outline's own region can't be judged (these reasons), the middle of the photo is used instead.
    static let fallbackReasons: Set<String> = ["noPlane", "noisy", "holes"]

    /// The depth-based verdict. `paperQuad`: the paper outline when one was found (nil = not found / guessed).
    /// `outlineTrusted`: the outline is Vision's document outline (a sheet); false for the brightness detector's,
    /// which can sit on a bright object or the table. `photo`: what the file says about its lens (field-of-view check;
    /// its maker-note "focus" numbers are only copied to the diagnostics).
    static func classify(depth: DepthMap, paperQuad: Quad?, outlineTrusted: Bool = true,
                         photo: PhotoInfo? = nil) -> KindSuggestion {
        let map = depth.downsampled(maxEdge: mapEdge)
        var base = KindScores()
        base.hasDepth = true
        base.depthSize = "\(map.width)×\(map.height) (\(map.sourceWidth)×\(map.sourceHeight))"
        base.depthType = map.storedType
        base.depthAbsolute = map.isAbsolute
        base.depthFiltered = map.isFiltered
        base.depthLowQuality = map.isLowQuality
        base.focusNear = photo?.focusNear
        base.focusFar = photo?.focusFar

        // Sanity: the whole map. Too few readings, or (almost) all the same value: nothing to judge.
        let sorted = map.sortedValidReadings
        guard sorted.count >= 40 else { return .unsure("holes", basis: .depth, scores: base) }
        func at(_ f: Double) -> Double { Double(sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count) * f)))]) }
        let median = at(0.5)
        base.mapSpread = median > 0 ? (at(0.98) - at(0.02)) / median : 0
        base.mapDistance = metricDistance(median)
        guard base.mapSpread >= minMapSpread else { return .unsure("flatMap", basis: .depth, scores: base) }

        // Sanity: the map must see what the photo sees (same field of view), or the outline doesn't line up with it.
        var aligned = true
        if let df = map.focalOverLongSide, let pf = photo?.focalOverLongSide, pf > 0 {
            let ratio = df / pf
            base.fovRatio = ratio
            aligned = ratio <= fovTolerance && ratio >= 1 / fovTolerance
        }

        let usable: Quad? = paperQuad.flatMap { q -> Quad? in q.isConvex && q.area >= 0.05 && q.area <= 0.97 ? q : nil }
        let quad: Quad? = aligned ? usable : nil
        // 1.6: the lens's field of view, for the outline's real size (`outlineSize`).
        let focal = photo?.focalOverLongSide ?? map.focalOverLongSide ?? assumedFocal
        var table: LevelSurface?
        var result: KindSuggestion
        if quad != nil {
            let finder = TableFinder()
            result = evaluate(map, quad: quad, outlineTrusted: outlineTrusted, base: base, focal: focal, finder: finder)
            if result.reason == "tableTop" {
                // 12/10 round 6: the outline is a table top (the ring is the floor): judge what lies on it, on its plane.
                var onTop = evaluate(map, quad: quad, outlineTrusted: outlineTrusted, base: base, onTop: true, focal: focal)
                onTop.scores.tableTopHeight = result.scores.tableTopHeight
                onTop.scores.outlineLong = result.scores.outlineLong
                onTop.scores.outlineShort = result.scores.outlineShort
                onTop.scores.tableTopBySize = result.scores.tableTopBySize
                onTop.scores.emptyTable = onTop.kind == .flat
                result = onTop
            } else if let found = finder.table, result.kind == .craft {
                // fix/kind-tables: a craft — or the table under the outline, standing on the ring's floor: judged on that
                // table. (Only then: knowing the table never adds a verdict, it only takes a craft's away.)
                table = found
                let plain = result
                result = judged(evaluate(map, quad: quad, outlineTrusted: outlineTrusted, base: base, on: found, focal: focal),
                                on: found, plain: plain, inMiddle: false)
                result.scores.outlineLong = plain.scores.outlineLong
                result.scores.outlineShort = plain.scores.outlineShort
                if found.floats >= tableTopHeight, found.outline >= outlineIsTable {
                    result.scores.tableTopHeight = found.floats     // its top, not a sheet lying on it
                    result.scores.tableTopBySize = true
                }
            }
        } else {
            // (An outline too small for a ring of its own still says where the sheet lies, when that is on a table.)
            let small = aligned ? paperQuad.flatMap { q -> Quad? in q.isConvex && q.area < 0.05 ? q : nil } : nil
            result = middle(map, outline: small, outlineTrusted: outlineTrusted, base: base, focal: focal)
        }
        if !aligned, usable != nil {
            result.scores.fallback = String(format: "fov ×%.2f", base.fovRatio ?? 0)
        }
        if quad != nil {
            if result.kind == nil, fallbackReasons.contains(result.reason) {
                // The outline's surroundings are no table (an outline on an object: the ring is the object, the wall
                // behind, …): judge the middle of the photo instead — only a question, unless that analysis is clean.
                var center = middle(map, outline: nil, outlineTrusted: outlineTrusted, base: base, focal: focal)
                center.scores.fallback = String(format: "%@ ring %.1f%%", result.reason, result.scores.planeInliers * 100)
                var strong = isStrongMiddle(center)
                if strong, center.scores.tableInMiddle {
                    // (On a table: only when the middle was that clean without knowing it.)
                    strong = isStrongMiddle(evaluate(map, quad: nil, outlineTrusted: outlineTrusted, base: base))
                }
                if center.kind != nil, !strong {
                    center.confidence = min(center.confidence, uncertainCap)
                    center.scores.fallbackCapped = true
                }
                result = center
            } else {
                // 12/10 round 5: a floating outline is judged with the middle of the photo (`floatMinHeight`).
                if let floats = floatBand(result.scores) {
                    let center = middle(map, outline: nil, outlineTrusted: outlineTrusted, base: base, focal: focal)
                    if floats == .top, result.kind != .craft {
                        if center.kind == .craft {
                            result = judgedOnMiddle(center, outline: result.scores)
                            if center.reason != "tall" { result.confidence = min(result.confidence, uncertainCap) }
                        } else if (result.scores.sheetP995 ?? 0) >= curvedTop,
                                  (result.scores.sheetRaised ?? 0) >= curvedTopArea {
                            result = KindSuggestion(kind: .craft, confidence: 0.6, basis: .depth, reason: "floatingTop",
                                                    scores: result.scores)
                        }
                    } else if floats == .band {
                        if result.kind == .craft {
                            result.confidence = min(result.confidence, uncertainCap)
                        } else if center.kind == .craft, center.confidence >= KindSuggestion.suggestConfidence {
                            result = judgedOnMiddle(center, outline: result.scores)
                            result.confidence = min(result.confidence, uncertainCap)
                        }
                    }
                }
                if result.kind == .flat {
                    // A flat outline with something tall in the middle of the photo: the "sheet" may be the face of an
                    // object. No flat verdict then (never a switch to 畫作). An untrusted outline gives way to less.
                    // (1.6, coordinator's call: also on every table top, `tableTopBySize` ones included — the middle
                    // sees the table itself, but also a craft beside it or low clay on it; no sure flat then, the
                    // photo's cues get their say. Hence `evaluate`, which knows no tables, not `middle`.)
                    let center = evaluate(map, quad: nil, outlineTrusted: outlineTrusted, base: base)
                    let bar = outlineTrusted ? KindSuggestion.switchConfidence : uncertainCap
                    if center.kind == .craft, center.confidence >= bar {
                        var s = result.scores
                        s.crossCheck = center.short
                        result = .unsure("outlineDisagrees", basis: .depth, scores: s)
                    }
                }
            }
        }
        if let table {
            // (As in the middle of the photo: never a flat verdict by it.)
            if result.kind == .flat { result = .unsure("onTable", basis: .depth, scores: result.scores) }
            if !outlineTrusted { result = boxOrTable(result, table) }
        }
        if result.kind == nil {
            // fix/round4-kind: no verdict because of a table: is anything tall on it, not only under the outline (a sheet
            // with a craft beside it)? The outline's ring may have been the table itself: then the middle of the photo
            // knows it.
            if let table {
                let all = evaluate(map, quad: nil, outlineTrusted: outlineTrusted, base: base, on: table, focal: focal)
                result.scores.emptyTable = all.kind != .craft
            } else if result.reason == "outlineDisagrees" {
                let whole = middle(map, outline: nil, outlineTrusted: outlineTrusted, base: base, focal: focal)
                if whole.scores.tableHeight != nil { result.scores.emptyTable = whole.kind == nil }
            }
        }
        if !aligned, result.kind != nil { result.confidence = min(result.confidence, uncertainCap) }
        // (12/9: no focus-range gate any more — the maker note's 0x000C is no focus distance; see `KindScores.focusNear`.)
        return result
    }

    /// What `evaluate` found besides its verdict (fix/kind-tables).
    private final class TableFinder { var table: LevelSurface? }

    /// The middle of the photo's verdict where it is the answer: no outline, one too small to be judged on its own ring
    /// (`outline`), or a rejected one. fix/kind-tables: a whole table standing there is no craft — what stands on it is
    /// judged, on its own plane, and nothing there is no verdict (`onTable`: the photo's cues decide). A small outline is
    /// judged on that table too; when it lies flat on it, something tall elsewhere on the table (a cup, a craft) only asks.
    /// (The cross-check of a flat verdict on an outline keeps `evaluate`.)
    private static func middle(_ map: DepthMap, outline: Quad?, outlineTrusted: Bool, base: KindScores,
                               focal: Double) -> KindSuggestion {
        let finder = TableFinder()
        let plain = evaluate(map, quad: nil, outlineTrusted: outlineTrusted, base: base, focal: focal, finder: finder)
        guard let table = finder.table else { return plain }
        var r = evaluate(map, quad: nil, outlineTrusted: outlineTrusted, base: base, on: table, focal: focal)
        var isSheet = false
        if let outline {
            let o = evaluate(map, quad: outline, outlineTrusted: outlineTrusted, base: base, on: table, focal: focal)
            isSheet = o.kind != .craft && o.scores.measured && o.scores.raised < 0.5
            if r.kind != .craft || (o.kind == .craft && o.confidence >= r.confidence) {
                r = o
            } else if isSheet {
                r.confidence = min(r.confidence, uncertainCap)
            }
        }
        r = judged(r, on: table, plain: plain, inMiddle: true)
        if r.kind == .craft { return r }
        r = .unsure("onTable", basis: .depth, scores: r.scores)
        r.scores.emptyTable = true
        // (A sheet Vision found lying on it: no question, as everywhere.)
        return isSheet && outlineTrusted ? r : boxOrTable(r, table)
    }

    /// A verdict judged on `table`, with the table's numbers. Never surer of a craft than the one that didn't know the table
    /// (`plain`, a craft): knowing it only ever takes confidence away.
    private static func judged(_ verdict: KindSuggestion, on table: LevelSurface, plain: KindSuggestion,
                               inMiddle: Bool) -> KindSuggestion {
        var r = verdict
        if r.kind == .craft { r.confidence = min(r.confidence, plain.confidence) }
        r.scores.tableHeight = table.height
        r.scores.tableLong = table.long
        r.scores.tableShort = table.short
        r.scores.tableSolid = table.solid
        r.scores.tableInMiddle = inMiddle
        return r
    }

    /// Nothing stands on that top, and it may be a craft all the same: its sides are solid down to the floor (a big box; or
    /// a chest with a drawing on it), it is open underneath but not shaped like a table (a low folding table or a high stool;
    /// or a box open to the front), or something big stands right beside it (or on its hidden corner). Ask, rather than
    /// switch or say nothing.
    private static func boxOrTable(_ r: KindSuggestion, _ table: LevelSurface) -> KindSuggestion {
        let solid = (table.solid ?? 0) >= solidSides
        let odd = !table.isTableShaped && table.long < tableTopOpenSpan
        guard r.kind != .craft, solid || odd || r.scores.besideTable >= besideShare else { return r }
        return KindSuggestion(kind: .craft, confidence: 0.6, basis: .depth, reason: "boxOrTable", scores: r.scores)
    }

    /// The flat render must not warp to this (detector) outline (`ImageProcessor.renderDetection`): depth has a craft
    /// verdict (switch or question) and the outline was rejected (its ring is no table: the room behind, 12/10 round 5)
    /// or floats ≥ `floatMinHeight` (an object's top: a heart, a bowl, a power bank). The whole photo is used instead,
    /// the outline is the crop tool's start, so 保持畫作 never shows a warped strip or a blank face. A hand-held drawing
    /// floats too, but depth has no verdict on it (the arm runs to the photo's edge): it is still straightened — and so
    /// is one held high enough for `tallAtEdge` (that question is about what reaches in from the edge, not the outline).
    ///
    /// 12/10 round 6: `s` may be the editor's answer with the photo's cues (`combine`): a rejected outline the cues ask
    /// about (a hairbrush, a globe: depth had no verdict) isn't warped to either. A cue verdict counts only there.
    static func flatRenderSkipsOutline(_ s: KindSuggestion) -> Bool {
        guard s.kind == .craft, s.reason != "tallAtEdge", s.confidence >= KindSuggestion.suggestConfidence else {
            return false
        }
        let rejected = outlineRejected(s.scores)
        guard s.basis == .depth else { return rejected }
        return rejected || s.scores.outlineOnObject || (s.scores.objectTopHeight ?? 0) >= floatMinHeight
    }

    /// The same where the photo's cues have a say: depth rejected the outline and has no (sure) verdict (`depth`). Two
    /// answers count, and either keeps the render off the outline: `thing` — geometry alone sees a thing (`looksLikeAThing`)
    /// — and the editor's `answer` (`ImageProcessor.suggestKind`). fix/round4-kind: only the answer used to count, so a
    /// label that dropped geometry's question also brought the warped strip back; what Vision calls the photo says nothing
    /// about where its sheet is. (Neither does an empty table: `thing` doesn't know it.)
    static func flatRenderSkipsOutline(depth: KindSuggestion, thing: @autoclosure () -> Bool,
                                       answer: @autoclosure () -> KindSuggestion) -> Bool {
        guard outlineRejected(depth.scores), needsImageCues(depth) else { return flatRenderSkipsOutline(depth) }
        return thing() || flatRenderSkipsOutline(answer())
    }

    /// The outline's ring was no table (`fallbackReasons`): the middle of the photo was judged instead.
    static func outlineRejected(_ s: KindScores) -> Bool {
        fallbackReasons.contains { s.fallback.hasPrefix($0) }
    }

    /// How an (untrusted) outline floats: `.top` — an object's top (`outlineOnObject`); `.band` — 2–3.5 cm; nil.
    enum FloatBand { case top, band }

    static func floatBand(_ s: KindScores) -> FloatBand? {
        if s.outlineOnObject { return .top }
        if let h = s.objectTopHeight, h >= floatMinHeight { return .band }
        return nil
    }

    /// The middle of the photo, judged after the outline was rejected, is clean enough to switch (12/10 round 5).
    static func isStrongMiddle(_ c: KindSuggestion) -> Bool {
        let s = c.scores
        return c.kind == .craft && c.reason == "tall" && c.confidence >= KindSuggestion.switchConfidence
            && s.planeAccepted && !s.weakPlane && s.planeInliers >= strongInliers && s.highAtEdge < 0.01
            && s.largestHigh >= strongObject && (s.peakHeight ?? 0) >= strongHeight
    }

    /// The middle of the photo's verdict, carrying what the floating outline showed.
    static func judgedOnMiddle(_ center: KindSuggestion, outline: KindScores) -> KindSuggestion {
        var r = center
        r.scores.outlineOnObject = outline.outlineOnObject
        r.scores.objectTopHeight = outline.objectTopHeight
        r.scores.judgedOnMiddle = true
        return r
    }

    /// Metres for a disparity that looks like 1/metres (5 cm … 10 m); nil otherwise.
    static func metricDistance(_ disparity: Double) -> Double? {
        guard disparity > 0 else { return nil }
        let z = 1 / disparity
        return z >= 0.05 && z <= 10 ? z : nil
    }

    /// 1.6 (fix/v16-kind): an outline's real size in metres (its longer and shorter side; opposite sides averaged) —
    /// its corners put on the plane fitted to the readings at `points` (the readings inside it), through a pinhole
    /// camera whose focal length over the frame's long side is `focal` (principal point in the middle; the map has the
    /// photo's aspect ratio). nil when no plane fits or it isn't metric (`metricDistance`) at a corner. A coffee table
    /// seen from standing height ≈ 0.7–1 m, a cardboard-box craft ≈ 0.3 m.
    static func outlineSize(_ map: DepthMap, quad: Quad, points: [Int], focal: Double) -> (long: Double, short: Double)? {
        guard focal > 0, let fit = TablePlane.fit(map, points: points) else { return nil }
        let long = Double(max(map.width, map.height))
        let ax = Double(map.width) / long, ay = Double(map.height) / long
        var corners: [(Double, Double, Double)] = []
        for p in quad.points {
            guard let z = metricDistance(fit.plane.disparity(x: p.x, y: p.y)) else { return nil }
            corners.append(((p.x - 0.5) * ax / focal * z, (p.y - 0.5) * ay / focal * z, z))
        }
        func side(_ i: Int) -> Double {
            let a = corners[i], b = corners[(i + 1) % 4]
            let dx = a.0 - b.0, dy = a.1 - b.1, dz = a.2 - b.2
            return (dx * dx + dy * dy + dz * dz).squareRoot()
        }
        let across = (side(0) + side(2)) / 2, down = (side(1) + side(3)) / 2
        return (max(across, down), min(across, down))
    }

    /// fix/kind-tables: a level surface standing on a floor (`levelSurface`) — a table top, or a box's.
    struct LevelSurface: Sendable {
        /// Longer and shorter side (metres): of the rectangle with the same second moments, so a turned or a round top
        /// measures right, and things lying on it hardly matter.
        var long: Double
        var short: Double
        /// Metres above the floor, straight up (the median).
        var height: Double
        /// The readings on it.
        var on: [Int]
        /// 1: a reading on it, or in the space straight above the smallest rectangle around it (what stands on a table, also
        /// where it hides a corner of it).
        var over: [UInt8]
        /// `solidShare` (nil: its sides can't be seen).
        var solid: Double?
        /// How far the outline it was found under floats along the ray (metres, as `KindScores.objectTopHeight`; 0 without
        /// an outline, or when only a part of it does), and how much the two overlap (intersection / union).
        var floats = 0.0
        var outline = 0.0

        /// Table-high, and as long as a table of that height is (`tallTableHeight`, `tallTableSpan`, `tallTableShape`).
        var isTableShaped: Bool {
            height >= KindClassifier.tallTableHeight
                && long >= max(KindClassifier.tallTableSpan, KindClassifier.tallTableShape * height)
        }
    }

    /// The level surface most of the readings at `points` lie on, grown over every reading on its plane connected to them (a
    /// drawing on a table: the whole table top), above `floor`. `focal`: focal length / long side of the frame. nil: no
    /// plane, not parallel to the floor (`surfaceLevel`), not metric, or no solid surface (less than `fill` of its rectangle).
    static func levelSurface(_ map: DepthMap, points: [Int], floor: DepthPlane, focal: Double,
                             fill: Double = surfaceFill) -> LevelSurface? {
        guard focal > 0, let fit = TablePlane.fit(map, points: points) else { return nil }
        let w = map.width, h = map.height, n = w * h
        let down = planeNormal(floor, width: w, height: h, focal: focal)
        let normal = planeNormal(fit.plane, width: w, height: h, focal: focal)
        let l0 = (down * down).sum().squareRoot(), l1 = (normal * normal).sum().squareRoot()
        guard l0 > 0, l1 > 0, (down * normal).sum() >= surfaceLevel * l0 * l1 else { return nil }

        // Its readings.
        let rel = TablePlane.relief(map, fit.plane)
        let band = Float(max(3 * fit.noise, TablePlane.ransacTolerance))
        var seen = [UInt8](repeating: 0, count: n)
        var stack: [Int] = []
        for i in points where seen[i] == 0 && abs(rel[i]) < band {
            seen[i] = 1
            stack.append(i)
        }
        while let p = stack.popLast() {
            let x = p % w, y = p / w
            func visit(_ q: Int) {
                guard seen[q] == 0, abs(rel[q]) < band else { return }
                seen[q] = 1
                stack.append(q)
            }
            if x > 0 { visit(p - 1) }
            if x < w - 1 { visit(p + 1) }
            if y > 0 { visit(p - w) }
            if y < h - 1 { visit(p + w) }
        }

        // Their places on it, by two axes in the plane. A reading stands for a piece of it that grows with z³.
        let rays = PixelRays(width: w, height: h, focal: focal)
        let up = normal / l1
        var e1 = SIMD3<Double>(1, 0, 0) - up * up.x
        let k = (e1 * e1).sum().squareRoot()
        guard k > 0 else { return nil }
        e1 /= k
        let e2 = SIMD3<Double>(up.y * e1.z - up.z * e1.y, up.z * e1.x - up.x * e1.z, up.x * e1.y - up.y * e1.x)
        var on: [Int] = [], zs: [Double] = [], us: [Double] = [], vs: [Double] = [], above: [Double] = []
        var sum = 0.0, mu = 0.0, mv = 0.0
        for i in 0..<n where seen[i] != 0 {
            guard let z = metricDistance(fit.plane.disparity(x: rays.x(i), y: rays.y(i))) else { return nil }
            let p = rays.ray(i) * z
            let u = (p * e1).sum(), v = (p * e2).sum(), wt = z * z * z
            on.append(i); zs.append(z); us.append(u); vs.append(v)
            above.append(1 - floor.disparity(x: rays.x(i), y: rays.y(i)) * z)
            sum += wt; mu += wt * u; mv += wt * v
        }
        guard on.count >= TablePlane.minPoints, sum > 0 else { return nil }
        mu /= sum
        mv /= sum
        var uu = 0.0, vv = 0.0, uv = 0.0
        for j in 0..<on.count {
            let wt = zs[j] * zs[j] * zs[j], u = us[j] - mu, v = vs[j] - mv
            uu += wt * u * u; vv += wt * v * v; uv += wt * u * v
        }
        uu /= sum; vv /= sum; uv /= sum
        let spread = ((uu - vv) * (uu - vv) / 4 + uv * uv).squareRoot()
        let long = (12 * ((uu + vv) / 2 + spread)).squareRoot()
        let short = (12 * max(0, (uu + vv) / 2 - spread)).squareRoot()
        let area = sum * l1 * (rays.sx / Double(w)) * (rays.sy / Double(h))
        guard long > 0, short > 0, area >= fill * long * short else { return nil }
        above.sort()
        let height = above[above.count / 2] / l0

        // The space straight above the smallest rectangle around it (turned in steps of 2°), thin strips left out: a chair's
        // back beside the table is on its plane where it passes the table's height (a strip about twice `strip` wide).
        // Moving along the normal changes neither coordinate.
        let strip = max(1, Int((Double(band) * focal * Double(max(w, h)) / 2).rounded()))
        let core = ImageOps.morph(ImageOps.morph(seen, w, h, strip, dilate: false), w, h, strip, dilate: true)
        var best: (a: ClosedRange<Double>, b: ClosedRange<Double>, c: Double, s: Double)?
        var smallest = Double.infinity
        for step in 0..<45 {
            let c = cos(Double(step) * .pi / 90), s = sin(Double(step) * .pi / 90)
            var a0 = Double.infinity, a1 = -Double.infinity, b0 = Double.infinity, b1 = -Double.infinity
            for j in 0..<on.count where core[on[j]] != 0 {
                let a = us[j] * c + vs[j] * s, b = vs[j] * c - us[j] * s
                a0 = min(a0, a); a1 = max(a1, a); b0 = min(b0, b); b1 = max(b1, b)
            }
            guard a0 <= a1, (a1 - a0) * (b1 - b0) < smallest else { continue }
            smallest = (a1 - a0) * (b1 - b0)
            best = (a0...a1, b0...b1, c, s)
        }
        guard let frame = best else { return nil }
        var over = seen
        for i in 0..<n where seen[i] == 0 && rel[i] > -band {
            let p = rays.ray(i) / Double(map.disparity[i])
            let u = (p * e1).sum(), v = (p * e2).sum()
            if frame.a.contains(u * frame.c + v * frame.s) && frame.b.contains(v * frame.c - u * frame.s) { over[i] = 1 }
        }
        let solid = solidShare(map, seen: seen, on: on, z: zs, floor: floor, down: down, height: height, rays: rays)
        return LevelSurface(long: long, short: short, height: height, on: on, over: over, solid: solid)
    }

    /// What is straight below a level surface (its readings `on`, `seen`, at `z`), where its near side lets us look: the
    /// points 50 % and 70 % of the way down to the floor, in the photo, two cells clear of its edge. The share of their
    /// readings that stand above the floor — a box's side; under a table the floor shows, but for its legs. nil when too
    /// few can be seen (from straight above).
    private static func solidShare(_ map: DepthMap, seen: [UInt8], on: [Int], z: [Double], floor: DepthPlane,
                                   down: SIMD3<Double>, height: Double, rays: PixelRays) -> Double? {
        let w = map.width, h = map.height
        let near = ImageOps.morph(seen, w, h, 2, dilate: true)
        let l0 = (down * down).sum().squareRoot()
        var total = 0, solid = 0
        for f in [0.5, 0.7] {
            let drop = down * (f * height / l0)
            for (j, i) in on.enumerated() {
                let p = rays.ray(i) * z[j] + drop
                guard p.z > 0 else { continue }
                let px = ((0.5 + p.x / p.z / rays.sx) * Double(w)).rounded(.down)
                let py = ((0.5 + p.y / p.z / rays.sy) * Double(h)).rounded(.down)
                guard px >= 0, px < Double(w), py >= 0, py < Double(h) else { continue }
                let q = Int(py) * w + Int(px)
                guard near[q] == 0, DepthMap.isValid(map.disparity[q]) else { continue }
                total += 1
                let rise = (1 - floor.disparity(x: rays.x(q), y: rays.y(q)) / Double(map.disparity[q])) / l0
                if rise >= 0.5 * (1 - f) * height { solid += 1 }
            }
        }
        return total >= 40 ? Double(solid) / Double(total) : nil
    }

    /// The table most of the readings at `points` lie on (`isTable`), if any. When what was found is itself the flat top of
    /// something standing on a larger table (a 40 cm cardboard castle on a children's table), that table: at the height
    /// most of the other readings have (in 2 cm steps, table-high and clearly lower).
    static func findTable(_ map: DepthMap, points: [Int], floor: DepthPlane, focal: Double) -> LevelSurface? {
        guard let top = levelSurface(map, points: points, floor: floor, focal: focal), isTable(top) else { return nil }
        let w = map.width, h = map.height
        let down = planeNormal(floor, width: w, height: h, focal: focal)
        let l0 = (down * down).sum().squareRoot()
        var isOn = [Bool](repeating: false, count: w * h)
        for i in top.on { isOn[i] = true }
        var rest: [(reading: Int, step: Int)] = []
        var counts: [Int: Int] = [:]
        for i in points where !isOn[i] && DepthMap.isValid(map.disparity[i]) {
            let p = floor.disparity(x: (Double(i % w) + 0.5) / Double(w), y: (Double(i / w) + 0.5) / Double(h))
            let up = (1 - p / Double(map.disparity[i])) / l0
            guard up.isFinite, abs(up) < 100 else { continue }
            let step = Int((up / 0.02).rounded(.down))
            rest.append((i, step))
            if up >= tallTableHeight, up <= top.height - objectTopHeight { counts[step, default: 0] += 1 }
        }
        var most = 0, mostStep = 0
        for (step, count) in counts.sorted(by: { $0.key < $1.key }) where count > most {
            most = count
            mostStep = step
        }
        guard most > 0 else { return top }
        let near = rest.filter { abs($0.step - mostStep) <= 1 }.map(\.reading)
        if let lower = levelSurface(map, points: near, floor: floor, focal: focal, fill: hiddenTableFill),
           lower.height >= tallTableHeight, isTable(lower), lower.height <= top.height - objectTopHeight {
            var above = 0
            for i in top.on where lower.over[i] != 0 { above += 1 }
            if Double(above) >= tallestInside * Double(top.on.count) { return lower }
        }
        return top
    }

    /// A level surface that is furniture: shaped like a table (`LevelSurface.isTableShaped`); any other one (from
    /// `tableTopHeight`) from `tableTopBigSpan`, or, when it is seen to be open underneath, from `tableTopOpenSpan` or (from
    /// `lowTableHeight`) from `tallTableSpan`.
    static func isTable(_ t: LevelSurface) -> Bool {
        guard t.height >= tableTopHeight else { return false }
        if t.isTableShaped || t.long >= tableTopBigSpan { return true }
        guard (t.solid ?? 1) <= openSides else { return false }
        return t.long >= tableTopOpenSpan || (t.height >= lowTableHeight && t.long >= tallTableSpan)
    }

    /// A disparity plane as n · P = 1 in camera space (metres): its normal n, pointing from the camera to the plane, which
    /// is 1 / |n| away (straight down, for a floor).
    static func planeNormal(_ p: DepthPlane, width w: Int, height h: Int, focal: Double) -> SIMD3<Double> {
        let long = Double(max(w, h))
        return SIMD3(p.a * focal / (Double(w) / long), p.b * focal / (Double(h) / long), p.c)
    }

    /// The map's pixels as rays of a pinhole camera (`focal` = focal length / long side of the frame, principal point in
    /// the middle): `ray(i)` × the distance = the point in camera space.
    private struct PixelRays {
        let w: Int, h: Int
        /// Width and height of the photo at distance 1.
        let sx: Double, sy: Double

        init(width: Int, height: Int, focal: Double) {
            w = width
            h = height
            let long = Double(max(width, height))
            sx = Double(width) / long / focal
            sy = Double(height) / long / focal
        }

        func x(_ i: Int) -> Double { (Double(i % w) + 0.5) / Double(w) }
        func y(_ i: Int) -> Double { (Double(i / w) + 0.5) / Double(h) }
        func ray(_ i: Int) -> SIMD3<Double> { SIMD3((x(i) - 0.5) * sx, (y(i) - 0.5) * sy, 1) }
    }

    /// One region's verdict: the sheet (`quad`), or the middle of the photo (nil). `outlineTrusted`: see `classify`.
    /// `onTop`: the outline is a table top (`tableTopHeight`): its own readings are the plane (12/10 round 6).
    /// `focal`: focal length / long side of the frame, for the outline's real size (1.6, `outlineSize`).
    /// fix/kind-tables — `finder`: gets the table the outline floats with, or that stands in this region (`isTable`); the
    /// verdict itself doesn't know about it. `on`: that table, to judge again: the outline lies on it, or (no outline)
    /// what stands on it is the subject; its readings are the plane, and only things mostly above it count.
    private static func evaluate(_ map: DepthMap, quad: Quad?, outlineTrusted: Bool, base: KindScores,
                                 onTop: Bool = false, on table: LevelSurface? = nil, focal: Double = assumedFocal,
                                 finder: TableFinder? = nil) -> KindSuggestion {
        let w = map.width, h = map.height, n = w * h
        var s = base

        // Subject region: the sheet, or the middle of the photo (or the table standing there).
        var subject = [UInt8](repeating: 0, count: n)
        if quad == nil, let table {
            subject = table.over
        } else {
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
        }
        s.region = quad == nil ? "center" : "quad"
        var subjectCount = 0
        for v in subject where v != 0 { subjectCount += 1 }
        guard subjectCount >= 40 else { return .unsure("noSubject", basis: .depth, scores: s) }

        // Far readings (much farther than the subject itself: a wall, the room) stay out of the table fit.
        var subjectReadings: [Float] = []
        subjectReadings.reserveCapacity(subjectCount)
        for i in 0..<n where subject[i] != 0 && DepthMap.isValid(map.disparity[i]) { subjectReadings.append(map.disparity[i]) }
        subjectReadings.sort()
        let farCut: Float = subjectReadings.isEmpty ? 0 : subjectReadings[subjectReadings.count / 2] / Float(farFactor)
        func nearEnough(_ i: Int) -> Bool {
            let v = map.disparity[i]
            return !(DepthMap.isValid(v) && v < farCut)
        }

        // The table: readings around the subject (a ring), or everything when the ring is too thin to trust.
        var ring: [Int] = []
        if quad != nil {
            let r = max(2, Int((Double(max(w, h)) * 0.10).rounded()))
            let grown = ImageOps.morph(subject, w, h, r, dilate: true)
            for i in 0..<n where grown[i] != 0 && subject[i] == 0 && nearEnough(i) { ring.append(i) }
        } else {
            for i in 0..<n where subject[i] == 0 && nearEnough(i) { ring.append(i) }
        }
        var ringValid = 0
        for i in ring where DepthMap.isValid(map.disparity[i]) { ringValid += 1 }
        let useRing = ringValid >= max(120, n / 12)
        s.planeSource = useRing ? "ring" : "all"
        var everything: [Int] = []
        if !useRing {
            everything.reserveCapacity(n)
            for i in 0..<n where nearEnough(i) { everything.append(i) }
        }
        var fitPoints = useRing ? ring : everything
        if onTop {
            fitPoints = []
            fitPoints.reserveCapacity(subjectCount)
            for i in 0..<n where subject[i] != 0 && nearEnough(i) { fitPoints.append(i) }
            s.planeSource = "top"
        }
        if let table {
            fitPoints = table.on
            s.planeSource = "top"
        }
        guard var fit = TablePlane.fit(map, points: fitPoints) else {
            return .unsure("noPlane", basis: .depth, scores: s)
        }
        var inliers = fit.inlierFraction
        var weak = false
        if quad == nil, table == nil, inliers < minPlaneInliers {
            // The middle of the photo with a cluttered margin (12/9 card C): the table from the margin's lower half.
            var lower: [Int] = []
            lower.reserveCapacity(fitPoints.count)
            for i in fitPoints where (Double(i / w) + 0.5) / Double(h) >= lowerFrom { lower.append(i) }
            if let lowerFit = TablePlane.fit(map, points: lower), lowerFit.inlierFraction >= minPlaneInliers,
               lowerFit.noise <= confidentNoise {
                let share = planeShare(map, lowerFit, points: fitPoints)
                if share >= weakPlaneInliers {
                    fit = lowerFit
                    inliers = share
                    weak = true
                    s.planeSource = "lower"
                }
            }
        }
        s.planeInliers = inliers
        s.noise = fit.noise
        s.distance = fit.plausibleDistance

        var rel = TablePlane.relief(map, fit.plane)
        // The plane's own band (as `TablePlane.fit` counts inliers), and how much of the fitted readings lie behind it.
        let planeBand = Float(max(3 * fit.noise, TablePlane.ransacTolerance))
        var fitValid = 0, fitBehind = 0
        for i in fitPoints {
            let v = rel[i]
            guard v.isFinite else { continue }
            fitValid += 1
            if v < -planeBand { fitBehind += 1 }
        }
        s.planeBehind = fitValid > 0 ? Double(fitBehind) / Double(fitValid) : 0

        // Background: far behind the table under the subject, or where the table plane runs out (its horizon).
        var under: [Double] = []
        under.reserveCapacity(subjectCount)
        for i in 0..<n where subject[i] != 0 {
            under.append(fit.plane.disparity(x: (Double(i % w) + 0.5) / Double(w), y: (Double(i / w) + 0.5) / Double(h)))
        }
        under.sort()
        let tableUnder = under.isEmpty ? 0 : under[under.count / 2]
        var dropped = 0
        if tableUnder > 0 {
            for i in 0..<n {
                let v = map.disparity[i]
                guard DepthMap.isValid(v) else { continue }
                let p = fit.plane.disparity(x: (Double(i % w) + 0.5) / Double(w), y: (Double(i / w) + 0.5) / Double(h))
                guard Double(v) < tableUnder / farFactor || p <= tableUnder * horizonShare else { continue }
                rel[i] = .nan
                if subject[i] != 0 {
                    subject[i] = 0
                    dropped += 1
                }
            }
        }
        s.background = Double(dropped) / Double(subjectCount)
        subjectCount -= dropped
        guard subjectCount >= 40 else { return .unsure("noSubject", basis: .depth, scores: s) }

        var hs: [Float] = []
        hs.reserveCapacity(subjectCount)
        var near: [Float] = []
        near.reserveCapacity(subjectCount)
        var valid = 0, onPlane = 0
        for i in 0..<n where subject[i] != 0 {
            let v = rel[i]
            guard v.isFinite else { continue }
            valid += 1
            if abs(v) < planeBand { onPlane += 1 }
            near.append(map.disparity[i])
            if v > behindTable { hs.append(v) }
        }
        s.valid = Double(valid) / Double(subjectCount)
        s.planeOnSubject = valid > 0 ? Double(onPlane) / Double(valid) : 0
        if !near.isEmpty {
            near.sort()
            s.subjectDistance = metricDistance(Double(near[near.count / 2]))
        }
        guard s.valid >= minValid, hs.count >= 40 else { return .unsure("holes", basis: .depth, scores: s) }
        if weak, (s.planeOnSubject ?? 0) < weakPlaneOnSubject || (s.planeBehind ?? 1) > weakPlaneMaxBehind {
            return .unsure("noPlane", basis: .depth, scores: s)
        }
        guard inliers >= (weak ? weakPlaneInliers : minPlaneInliers) else {
            return .unsure("noPlane", basis: .depth, scores: s)
        }
        guard fit.noise <= maxNoise else { return .unsure("noisy", basis: .depth, scores: s) }
        s.planeAccepted = true
        s.weakPlane = weak

        let tRaised = Float(max(raisedFloor, raisedNoiseFactor * fit.noise))
        let tHigh = Float(max(highFloor, highNoiseFactor * fit.noise))
        let sorted = hs.sorted()
        func q(_ f: Double) -> Double { Double(sorted[min(sorted.count - 1, max(0, Int(Double(sorted.count) * f)))]) }
        s.p50 = q(0.5)
        s.p90 = q(0.9)
        s.p98 = q(0.98)
        s.measured = true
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
        // Objects split at depth edges (`linkedComponents`). A piece that only the split keeps apart from something
        // running off the photo's edge (plain 4-connected, they were one) is its own object when it is big
        // (≥ `splitMinShare` of the subject: the tumbler in front of the laptop); small pieces stay with the edge.
        let plain = ImageOps.components(highAll, w, h)
        let cc = linkedComponents(highAll, disparity: map.disparity, w, h, jump: linkJump)
        func touchesEdge(_ c: Components, _ k: Int) -> Bool {
            c.x0[k] == 0 || c.y0[k] == 0 || c.x1[k] == w - 1 || c.y1[k] == h - 1
        }
        var inSubject = [Int](repeating: 0, count: cc.count + 1)
        var overTable = [Int](repeating: 0, count: cc.count + 1)
        var plainOf = [Int](repeating: 0, count: cc.count + 1)
        for i in 0..<n where highAll[i] != 0 {
            let L = Int(cc.labels[i])
            plainOf[L] = Int(plain.labels[i])
            if subject[i] != 0 { inSubject[L] += 1 }
            if let table, table.over[i] != 0 { overTable[L] += 1 }
        }
        var atEdge = [Bool](repeating: false, count: cc.count + 1)
        var splitOff = [Bool](repeating: false, count: cc.count + 1)
        for k in 1..<(cc.count + 1) {
            let reaches = touchesEdge(cc, k)
            let joined = !reaches && touchesEdge(plain, plainOf[k])
            atEdge[k] = reaches || (joined && Double(inSubject[k]) < splitMinShare * total)
            // (On a table: what stands beside it — a chair's back, a child — counts like something from the photo's edge.)
            if let table, Double(overTable[k]) < tallestInside * Double(cc.area[k]) {
                atEdge[k] = true
                if !reaches { s.besideTable = max(s.besideTable, Double(cc.area[k]) / Double(table.on.count)) }
            }
            splitOff[k] = joined && !atEdge[k]
        }
        var peakOf = [Float](repeating: 0, count: cc.count + 1)
        var highCount = 0, edgeCount = 0
        var edgePeak: Float = 0
        for i in 0..<n where subject[i] != 0 && highAll[i] != 0 {
            let L = Int(cc.labels[i])
            highCount += 1
            if atEdge[L] {
                edgeCount += 1
                edgePeak = max(edgePeak, rel[i])
            }
            peakOf[L] = max(peakOf[L], rel[i])
        }
        s.high = Double(highCount) / total
        s.highAtEdge = Double(edgeCount) / total
        s.edgePeak = Double(edgePeak)
        var largest = 0
        for k in 1..<(cc.count + 1) where !atEdge[k] && inSubject[k] > (largest == 0 ? 0 : inSubject[largest]) { largest = k }
        s.largestSplit = largest > 0 && splitOff[largest]
        if largest > 0 {
            s.largestHigh = Double(inSubject[largest]) / total
            s.peak = Double(peakOf[largest])
            s.elongation = elongation(of: largest, labels: cc.labels, w: w, h: h)
        }
        if let z = metricDistance(tableUnder) { s.peakHeight = s.peak * z }
        var tallest: Float = 0
        // …only one lying on the subject (most of it inside, not a speck: 12/10 round 6)
        for k in 1..<(cc.count + 1) where !atEdge[k] && Double(inSubject[k]) >= tallestInside * Double(cc.area[k])
            && Double(inSubject[k]) >= tallestMinShare * total {
            tallest = max(tallest, peakOf[k])
        }
        s.tallest = Double(tallest)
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
                s.sheetP995 = Double(sr[min(sr.count - 1, Int(Double(sr.count) * 0.995))])
                s.sheetRaised = raisedShare
            }
        }

        // Noisy or low-quality depth, a table taken from the lower margin only, or (no outline) the main object kept
        // apart from the photo's edge only by a depth edge: at most a question.
        // (12/10 round 6: not when that piece is big and clearly tall — `splitSureObject`, `splitSureHeight`.)
        s.splitSure = s.largestSplit && s.largestHigh >= splitSureObject && (s.peakHeight ?? 0) >= splitSureHeight
        let sure = fit.noise <= confidentNoise && !map.isLowQuality && !weak
            && !(quad == nil && s.largestSplit && !s.splitSure)
        let cap = sure ? 1.0 : uncertainCap
        func verdict(_ k: ArtworkKind, _ c: Double, _ why: String) -> KindSuggestion {
            KindSuggestion(kind: k, confidence: min(c, cap), basis: .depth, reason: why, scores: s)
        }
        // On a sheet Vision found: lifted / curled paper, a booklet's thickness (`paperPeak` …). Checked before any craft
        // verdict below (`tall`, `someRelief`), never before "level", the hand rule or low relief.
        var liftedPaper = false
        if quad != nil, outlineTrusted, let sp = s.sheetP98, let sp995 = s.sheetP995, sp995 < Double(tHigh),
           s.tallest < paperPeak, s.high <= paperHigh, s.largestHigh <= paperHigh, s.raised >= paperRaised {
            liftedPaper = sp < paperResidual || (s.edgeShare >= curlRim && s.p90 < curlP90 && sp < Double(tHigh))
        }
        // 1. Nothing stands up from the table (drawings, stickers, flat collage).
        if s.p98 < max(levelP98, 3 * fit.noise), s.raised < 0.02, s.largestHigh < 0.003, s.highAtEdge < 0.02 {
            return verdict(.flat, 0.9, "level")
        }
        // 2. Something clearly stands up inside the photo.
        let tallArea = ownHigh >= 0.04 && s.largestHigh >= 0.02
        let tallPeak = s.peak >= 0.10 && s.largestHigh >= 0.008
        if let finder {
            // fix/kind-tables: a table with the outline on it (the whole outline floats: the ring is the floor), or the
            // tall thing standing in this region.
            var points: [Int] = []
            let floats = quad == nil ? 0 : (metricDistance(tableUnder).map { s.p50 * $0 } ?? 0)
            if floats >= tableTopHeight {
                for i in 0..<n where subject[i] != 0 { points.append(i) }
            } else if tallArea || tallPeak {
                for i in 0..<n where Int(cc.labels[i]) == largest { points.append(i) }
            }
            if !points.isEmpty, var found = findTable(map, points: points, floor: fit.plane, focal: focal) {
                var both = 0, either = 0
                for i in 0..<n {
                    if found.over[i] != 0 && subject[i] != 0 { both += 1 }
                    if found.over[i] != 0 || subject[i] != 0 { either += 1 }
                }
                found.floats = floats
                found.outline = Double(both) / Double(max(1, either))
                finder.table = found
            }
        }
        var objectTopUnsure = false
        if quad != nil, !outlineTrusted, s.raised >= objectTopRaised {
            if let z = metricDistance(tableUnder) {
                s.objectTopHeight = s.p50 * z
                s.outlineOnObject = s.p50 * z >= objectTopHeight
            } else if s.p50 >= objectTopP50 {
                s.outlineOnObject = true
                objectTopUnsure = true
            }
            // 12/10 round 6: furniture-sized — a table top seen from standing height (the ring is the floor). 1.6, with
            // its real size: under `tableTopSpan` no table (a box craft), except running off the photo (only part of it
            // shows); round 6's rule otherwise; and under 40 % of the photo only from `tableTopBigSpan`.
            if let q = quad, let top = s.objectTopHeight, top >= tableTopHeight, table == nil {
                var subjectIndices: [Int] = []
                subjectIndices.reserveCapacity(subjectCount)
                for i in 0..<n where subject[i] != 0 { subjectIndices.append(i) }
                let size = outlineSize(map, quad: q, points: subjectIndices, focal: focal)
                s.outlineLong = size?.long
                s.outlineShort = size?.short
                let furniture: Bool
                if s.highAtEdge >= tableTopEdge {
                    furniture = true
                } else if let size {
                    if size.long < tableTopSpan {
                        furniture = false
                    } else if q.area >= tableTopArea {
                        furniture = true
                    } else {
                        furniture = size.long >= tableTopBigSpan
                        s.tableTopBySize = furniture
                    }
                } else {
                    furniture = q.area >= tableTopArea
                }
                if furniture {
                    s.outlineOnObject = false
                    s.tableTopHeight = top
                    return .unsure("tableTop", basis: .depth, scores: s)
                }
            }
        }
        if tallArea || tallPeak {
            if quad != nil {
                // The outline is the top of an object (round 4): judged as that object, no sheet checks.
                if s.outlineOnObject {
                    let strong = ownHigh >= 0.10 || s.peak >= 0.10
                    return verdict(.craft, min(strong ? 0.92 : 0.8, objectTopUnsure ? uncertainCap : 1), "tall")
                }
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
                if liftedPaper {
                    return verdict(.flat, 0.65, "liftedPaper")
                }
            } else if s.largestHigh >= 0.3, table == nil || (s.peakHeight ?? 0) < splitSureHeight,
                      slabShare(map, labels: cc.labels, label: largest, noise: fit.noise) >= 0.9 {
                // No sheet outline and one big flat-topped block: a box craft — or a drawing on a book whose paper
                // edge wasn't found. Ask instead of switching. (On a table: not when it is clearly taller than a book.)
                return verdict(.craft, 0.7, "slab")
            }
            let strong = ownHigh >= 0.10 || s.peak >= 0.10
            return verdict(.craft, strong ? 0.92 : 0.8, "tall")
        }
        // 3. Something tall only comes in from the photo's edge (a hand, another object): no opinion — except into an
        //    untrusted outline, by far taller than a hand on the table: ask.
        if s.highAtEdge >= 0.02 {
            if quad != nil, !outlineTrusted, s.highAtEdge >= edgeTallShare, s.edgePeak >= edgeTallPeak {
                return verdict(.craft, 0.6, "tallAtEdge")
            }
            return .unsure("edgeObject", basis: .depth, scores: s)
        }
        // 4. Only low relief: stickers, cotton, thick paint — a collage on a sheet is a drawing.
        if s.high < 0.01, s.largestHigh < 0.003, s.raised < 0.25 {
            return verdict(.flat, quad != nil ? 0.8 : 0.6, "lowRelief")
        }
        // 5. In between: a gentle question at most — except lifted paper on a sheet Vision found (no question).
        if liftedPaper {
            return verdict(.flat, 0.65, "liftedPaper")
        }
        return verdict(.craft, 0.6, "someRelief")
    }

    /// No depth (or depth had no opinion, or no usable one: `needsImageCues`): the photo's own cues. Capped below
    /// `KindSuggestion.switchConfidence`, so it only ever asks. Flat capture: no sheet found, and Vision sees a compact,
    /// clearly non-rectangular object; or the "sheet" is an outline only the brightness detector saw and the foreground
    /// is an object on it or beside it, not it (`looksLikeObjectOnTable`), or an object it only half covers
    /// (`looksLikeObjectAcrossOutline`). Craft capture: Vision's document outline found a sheet, and the foreground is
    /// that sheet.
    ///
    /// fix/kind-labels: with Vision's `labels` (nil: none to be had, then exactly the rules above) the same questions are
    /// dropped when the photo is clearly a picture or a paper, and two more are asked about a flat capture no sheet was
    /// found in by Vision: the photo shows a made thing (`objectLabels`), or nothing like a picture at all and one plain
    /// object (`noPictureLabels`). A craft capture is also asked about when it is clearly a picture (`pictureLabels`), and
    /// never when it shows a made thing.
    ///
    /// fix/round4-kind: on an empty table (`KindScores.emptyTable`: depth saw a whole table and nothing tall on it) shapes
    /// don't ask, neither geometry nor the one plain object: the thing Vision lifts out of such a photo is the table
    /// itself or the sheet on it, and anything from about 5 cm up depth would have seen. Only a label can (`objectLabels`).
    static func imageCues(current: ArtworkKind, paper: PaperDetection?, foreground: ForegroundCues?,
                          labels: KindLabels? = nil, scores: KindScores = KindScores()) -> KindSuggestion {
        var s = scores
        s.foreground = foreground
        if let labels {
            s.labels = labels.exported
            s.labelMilliseconds = labels.milliseconds
        }
        if let paper {
            s.paper = paper.isGuess ? "guess" : paper.method.rawValue
            s.paperArea = paper.isGuess ? 0 : paper.quad.area
            if s.paperScore == nil { s.paperScore = paper.detectorScore }
        }
        func ask(_ kind: ArtworkKind, _ reason: String) -> KindSuggestion {
            KindSuggestion(kind: kind, confidence: 0.6, basis: .imageCues, reason: reason, scores: s)
        }
        switch current {
        case .flat:
            guard let paper else { return .unsure("noCue", basis: .imageCues, scores: s) }
            let shapes = scores.emptyTable ? nil : foreground
            if let shape = shapes.flatMap({ objectShape(paper: paper, foreground: $0) }) {
                if let labels, labels.showsPicture { return .unsure("pictureLabels", basis: .imageCues, scores: s) }
                return ask(.craft, shape)
            }
            if let labels, labelsMayAsk(current: .flat, paper: paper) {
                if labels.showsObject { return ask(.craft, "objectLabels") }
                if labels.showsNoPicture, let f = shapes, looksLikeOneThing(f) { return ask(.craft, "noPictureLabels") }
            }
            if scores.emptyTable { return .unsure("emptyTable", basis: .imageCues, scores: s) }
        case .craft:
            if let labels, labels.showsObject { break }
            if let paper, !paper.isGuess, paper.method == .vision, paper.quad.area >= 0.2,
               foreground == nil || (foreground?.iouWithQuad ?? 0) >= 0.8 {
                return ask(.flat, "sheetOnly")
            }
            if let labels, labels.clearlyPicture { return ask(.flat, "pictureLabels") }
        }
        return .unsure("noCue", basis: .imageCues, scores: s)
    }

    /// Geometry alone, whatever the labels or depth say: a thing, in a photo taken as 畫作 (`flatRenderSkipsOutline`).
    static func looksLikeAThing(paper: PaperDetection, foreground: ForegroundCues?) -> Bool {
        foreground.flatMap { objectShape(paper: paper, foreground: $0) } != nil
    }

    /// The geometry's word for a thing (flat capture), or nil: `objectNoSheet`, `objectOnTable`, `objectAcrossOutline`.
    private static func objectShape(paper: PaperDetection, foreground f: ForegroundCues) -> String? {
        if paper.isGuess {
            // (12/11 round 7: not a flat rectangular thing — `looksLikeASheet`.)
            return f.area >= 0.03 && f.area <= 0.6 && f.touchedSides <= 1 && f.fill < 0.62 && f.instances <= 3
                && !f.looksLikeASheet ? "objectNoSheet" : nil
        }
        if looksLikeObjectOnTable(paper: paper, foreground: f) { return "objectOnTable" }
        return looksLikeObjectAcrossOutline(paper: paper, foreground: f) ? "objectAcrossOutline" : nil
    }

    /// fix/kind-labels: whether Vision's labels can change the answer — not for a flat capture whose sheet Vision found
    /// (that is a sheet: the rule of every round so far; 5 in 100 public craft photos have such an outline).
    static func labelsMayAsk(current: ArtworkKind, paper: PaperDetection) -> Bool {
        current == .craft || paper.isGuess || paper.method != .vision
    }

    /// `noPictureLabels`: one plain thing in the photo — not a busy scene, not the whole frame, not a sheet.
    static let oneThingMinArea = 0.02
    static let oneThingMaxArea = 0.7
    static func looksLikeOneThing(_ f: ForegroundCues) -> Bool {
        f.area >= oneThingMinArea && f.area <= oneThingMaxArea && f.touchedSides <= 2 && f.instances <= 4 && !f.looksLikeASheet
    }

    /// `looksLikeObjectOnTable`: Vision's foreground is at least this share of the photo (a small box seen at 0.5×)…
    static let tableObjectMinArea = 0.01
    /// …and at most this (a minority of the frame, not a sheet filling it).
    static let tableObjectMaxArea = 0.35
    /// It overlaps the outline less than this (the outline is not the object's own top)…
    static let tableObjectMaxIoU = 0.3
    /// …and the outline is at least this many times bigger…
    static let tableObjectAreaRatio = 3.0
    /// …or (12/9 card C: a tumbler beside a detector "sheet" of 22.4 %, only 1.5× its 14.6 %) at least as big, when the
    /// object lies almost entirely beside it (≥ 85 % of it outside), is one instance touching no photo side (not a hand
    /// coming in), and Vision saw no document anywhere in the photo.
    static let besideAreaRatio = 1.0
    static let besideMinOutside = 0.85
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
    /// - it is not the outline (IoU < 0.3) and the outline is ≥ 3× its size — or ≥ its size with the object ≥ 85 %
    ///   beside it, one instance on no photo side, and no Vision document in the photo (`besideAreaRatio`);
    /// - it is not in the outline's middle (a drawn figure on its sheet is): < 90 % of it inside the outline shrunk to
    ///   75 % about its centre — it reaches the outline's border band or beyond;
    /// - no 1.2.1-grade Vision document outline matches it (that is a sheet whose edge was too faint: white on white).
    /// A box in the very middle of a bright table is therefore not asked about either (conservative).
    static func looksLikeObjectOnTable(paper: PaperDetection, foreground f: ForegroundCues) -> Bool {
        guard !paper.isGuess, paper.method == .detector else { return false }
        guard f.instances <= 3, f.touchedSides <= 1, f.area >= tableObjectMinArea, f.area <= tableObjectMaxArea else {
            return false
        }
        guard let iou = f.iouWithQuad, iou < tableObjectMaxIoU else { return false }
        let muchBigger = paper.quad.area >= tableObjectAreaRatio * f.area
        let beside = paper.document == nil && f.instances == 1 && f.touchedSides == 0
            && paper.quad.area >= besideAreaRatio * f.area
            && (f.overlap(quadArea: paper.quad.area)?.outside ?? 0) >= besideMinOutside
        guard muchBigger || beside else { return false }
        guard let central = f.centralShare, central < tableObjectMaxCentral else { return false }
        if let doc = f.iouWithDocument, doc >= sheetDocumentIoU { return false }
        return true
    }

    /// `looksLikeObjectAcrossOutline`: one compact object of 3–50 % of the photo…
    static let acrossMinArea = 0.03
    static let acrossMaxArea = 0.5
    /// …that is not a frame-aligned sheet or book (mask / bounding box under this; a cup seen from the side ≈ 0.7)…
    static let acrossMaxFill = 0.8
    /// …which the outline overlaps somewhat but is not (IoU in 0.05…0.6; the two real cups were 0.48 and 0.10)…
    static let acrossMinIoU = 0.05
    static let acrossMaxIoU = 0.6
    /// …with this much of the object outside the outline and this much of the outline not on the object.
    static let acrossMinOutside = 0.12
    static let acrossMinUncovered = 0.2

    /// No depth signal, flat capture: the brightness detector's "sheet" only half sits on one compact object — the
    /// bright side of a white paper cup taken for paper (TestFlight 1.5.0: outline 23 % on a cup of 17 %, IoU 0.48;
    /// outline 40 % beside a cup of 13 %, IoU 0.10). A drawing lies INSIDE its sheet (little of it outside), and a sheet
    /// found inside a bigger thing (a panel on a sticker-book cover) is covered by it; this needs both parts clearly
    /// non-zero, plus: the detector's outline only (Vision's document outlines are trusted), one instance touching no
    /// photo side, not box-shaped, not in the outline's middle, not a sheet Vision's document outline matches.
    static func looksLikeObjectAcrossOutline(paper: PaperDetection, foreground f: ForegroundCues) -> Bool {
        guard !paper.isGuess, paper.method == .detector else { return false }
        guard f.instances == 1, f.touchedSides == 0, f.area >= acrossMinArea, f.area <= acrossMaxArea,
              f.fill < acrossMaxFill else { return false }
        guard let iou = f.iouWithQuad, iou >= acrossMinIoU, iou < acrossMaxIoU,
              let o = f.overlap(quadArea: paper.quad.area),
              o.outside >= acrossMinOutside, o.uncovered >= acrossMinUncovered else { return false }
        if let central = f.centralShare, central >= tableObjectMaxCentral { return false }
        if let doc = f.iouWithDocument, doc >= sheetDocumentIoU { return false }
        return true
    }

    /// Whether the photo's own cues should be asked: depth had no opinion or too weak a one — or a flat verdict it
    /// isn't sure of (under the switch level: a bent sheet, curled edges, the middle of the photo after the outline was
    /// rejected…), which on a 畫作 capture shows nothing, while a cup the outline half sat on can look like that.
    static func needsImageCues(_ depth: KindSuggestion) -> Bool {
        depth.kind == nil || depth.confidence < KindSuggestion.suggestConfidence
            || (depth.kind == .flat && depth.confidence < KindSuggestion.switchConfidence)
    }

    /// The editor's answer from depth and the photo's cues (`imageCues`, which already carry depth's scores): the
    /// cues answer when depth needs them and they have an opinion — a question only — or when depth has none either.
    /// Depth's own verdict is kept in the scores for the diagnostics card.
    static func combine(depth: KindSuggestion, cues: KindSuggestion) -> KindSuggestion {
        guard needsImageCues(depth), cues.kind != nil || depth.kind == nil else { return depth }
        var r = cues
        if depth.scores.hasDepth { r.scores.depthVerdict = depth.short }
        return r
    }

    /// Share of the readings at `points` within the plane's inlier band (max(3 × its noise, the RANSAC tolerance)), as
    /// `TablePlane.fit` counts its own.
    static func planeShare(_ map: DepthMap, _ fit: PlaneFit, points: [Int]) -> Double {
        let r = TablePlane.relief(map, fit.plane)
        let band = Float(max(3 * fit.noise, TablePlane.ransacTolerance))
        var all = 0, on = 0
        for i in points {
            let v = r[i]
            guard v.isFinite else { continue }
            all += 1
            if abs(v) < band { on += 1 }
        }
        return all > 0 ? Double(on) / Double(all) : 0
    }

    /// 4-connected components of `bin` (≠ 0) whose neighbours are linked only where their disparities differ by at most
    /// `jump` × the larger one (a depth edge splits objects that touch in the photo). Labels follow the raster order of
    /// each component's first pixel, as `ImageOps.components` (the same result when `jump` is infinite).
    static func linkedComponents(_ bin: [UInt8], disparity d: [Float], _ w: Int, _ h: Int, jump: Float) -> Components {
        let n = w * h
        var lab = [Int32](repeating: 0, count: n)
        var stack: [Int] = []
        stack.reserveCapacity(n / 4)
        var area = [0], x0s = [0], y0s = [0], x1s = [0], y1s = [0]
        var count = 0
        for i in 0..<n where bin[i] != 0 && lab[i] == 0 {
            count += 1
            let label = Int32(count)
            lab[i] = label
            stack.append(i)
            var a = 0, mnx = w, mny = h, mxx = 0, mxy = 0
            while let p = stack.popLast() {
                a += 1
                let x = p % w, y = p / w
                mnx = min(mnx, x); mxx = max(mxx, x); mny = min(mny, y); mxy = max(mxy, y)
                let dp = d[p]
                func visit(_ q: Int) {
                    guard bin[q] != 0, lab[q] == 0 else { return }
                    let dq = d[q]
                    guard abs(dp - dq) <= jump * max(dp, dq) else { return }
                    lab[q] = label
                    stack.append(q)
                }
                if x > 0 { visit(p - 1) }
                if x < w - 1 { visit(p + 1) }
                if y > 0 { visit(p - w) }
                if y < h - 1 { visit(p + w) }
            }
            area.append(a); x0s.append(mnx); y0s.append(mny); x1s.append(mxx); y1s.append(mxy)
        }
        return Components(labels: lab, count: count, area: area, x0: x0s, y0: y0s, x1: x1s, y1: y1s)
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
