import SwiftUI

// The home fridge's layout (round 4, 1.6.0): the works take the biggest place on the door, everything else steps back.
//
// The maths is plain functions (HomeLayoutTests); the `Layout`s only measure their subviews and place them, in one pass.
// The one thing measured outside is how much of the door shows above the counter (`visible`). It depends on what stands
// above the door's content and on the counter, never on the content itself — so no measured value comes back into the
// layout (nothing jumps), and scrolling lays nothing out again.

// MARK: A print that hugs its artwork

/// The paper on the home fridge is the artwork plus its mat, never wider (it used to fill the column and leave white
/// bands beside an artwork that a height limit had made small).
enum PrintFit {
    /// The tallest an artwork gets, × the width it may take: an A4 page (1.414) just fills the column. Longer ones are
    /// limited by this height, so their paper is narrower than the column (and centred in it).
    static let tallest: CGFloat = 1.45
    /// The least the first row may shrink to so that it ends above the counter, × the same width.
    static let shortest: CGFloat = 1.1

    /// The artwork's size in a column that leaves it `width`, no taller than `cap` (nil: only the limit above).
    static func artwork(aspect: CGFloat, width: CGFloat, cap: CGFloat? = nil) -> CGSize {
        guard width > 0 else { return .zero }
        let shape = aspect.isFinite && aspect > 0 ? aspect : 0.75
        let limit = min(width * tallest, max(cap ?? .infinity, 0))
        let height = min(width / shape, limit)
        return CGSize(width: min(height * shape, width), height: height)
    }

    /// How tall a row's artworks may be so that the row — and, when that costs little, what hangs under it — ends above
    /// the counter. nil: no limit needed, or none that would do (a small phone with a note above): natural size then.
    /// - Parameters:
    ///   - natural: the row's height without a limit.
    ///   - fixed: the row's height without its artworks (mats, gap, placards).
    ///   - room: from the top of the row to the counter.
    ///   - wants: what to keep free under the row and the least artwork height accepted for it, best first.
    static func rowCap(natural: CGFloat, fixed: CGFloat, room: CGFloat, wants: [(free: CGFloat, least: CGFloat)]) -> CGFloat? {
        for want in wants {
            if natural <= room - want.free { return nil }
            let cap = (room - want.free - fixed).rounded(.down)
            if cap >= want.least { return cap }
        }
        return nil
    }
}

/// One work on the door: the print, hugging its artwork and centred in the column, over its placard (as wide as the
/// column).
/// The height it is offered is how tall the *artwork* may be, not the whole cell: the door (phone) and the wall (iPad)
/// choose it for a whole row, so the works of a row share one limit whatever their placards. An offer of 0 therefore
/// answers everything but the artwork.
struct WorkCellLayout: Layout {
    var aspect: CGFloat
    /// Between the paper and the placard.
    var gap: CGFloat
    var mat: CGFloat = HungPrintMetrics.homeMat

    /// Everything but the artwork: the mats, the gap and the placard.
    private func rest(_ subviews: Subviews, width: CGFloat) -> CGFloat {
        guard subviews.count > 1 else { return 2 * mat }
        return 2 * mat + gap + subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 160)
        let art = PrintFit.artwork(aspect: aspect, width: width - 2 * mat, cap: proposal.height)
        return CGSize(width: width, height: art.height + rest(subviews, width: width))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let print = subviews.first else { return }
        // From the height this cell got (not the proposal, which a view around it may have changed on the way).
        let art = PrintFit.artwork(aspect: aspect, width: bounds.width - 2 * mat,
                                   cap: bounds.height - rest(subviews, width: bounds.width))
        let paper = CGSize(width: art.width + 2 * mat, height: art.height + 2 * mat)
        print.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(paper))
        if subviews.count > 1 {
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + paper.height + gap), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

private extension ProposedViewSize {
    func finiteWidth(or fallback: CGFloat) -> CGFloat {
        guard let width, width.isFinite else { return fallback }
        return width
    }
}

// MARK: The phone's main door

/// What hangs on the phone's main door, top to bottom.
enum DoorPiece: Equatable, Sendable {
    /// 上一張還沒收進, or 備份提醒.
    case note
    case title
    /// A print and its placard, two to a row.
    case work(aspect: CGFloat)
    // The empty fridge: its headline, the two 看範例 tiles, the how-to with Bibi.
    case headline, samples, howTo
    /// 到美術館看全部 N 件.
    case museum
    /// 拍照小技巧.
    case tips

    /// The least of it that may show above the counter on the first screen; with less it starts behind the counter.
    /// (The tips card's tape used to stick up over the counter on its own, like something broken.) nil: a cut is fine.
    func leastShown(height: CGFloat) -> CGFloat? {
        switch self {
        case .museum: 46        // its label can be read
        case .tips: 44          // so can the closed card's line
        case .howTo: height
        default: nil
        }
    }

    /// How far it sticks up over its own top edge (the tips card's tape).
    var overhang: CGFloat { self == .tips ? 12 : 0 }
}

private struct DoorPieceKey: LayoutValueKey {
    static let defaultValue: DoorPiece = .note
}

extension View {
    /// What this view is on the phone's main door (PhoneDoorLayout). Outermost modifier.
    func doorPiece(_ piece: DoorPiece) -> some View { layoutValue(key: DoorPieceKey.self, value: piece) }
}

/// How tall the photo strips of the 看範例 tiles are (views are main-actor types; the plan is not, so it is here).
enum SampleStrip {
    static let usual: CGFloat = 72
    static let pad: CGFloat = 120
    /// What an empty fridge on a phone tries, tallest first: the photos take the room that is left.
    static let heights: [CGFloat] = [112, 104, 96, 88, 80, 72, 64, 56, 48]
    static let least: CGFloat = 48
}

/// Where everything on the phone's main door goes.
struct PhoneDoorPlan: Equatable {
    struct Place: Equatable {
        var frame = CGRect.zero
        /// The height offered to the piece: a row's artwork limit, the samples' room. nil: its own height.
        var offer: CGFloat?
    }

    var places: [Place]
    var height: CGFloat

    /// Between the two columns of prints.
    static let columnGap: CGFloat = Space.s
    /// Between the last thing that fits on the first screen and the counter's edge.
    static let clearance: CGFloat = 10
    /// How much of the second row's paper shows above the counter: there is more, scroll down.
    static let secondRowPeek: CGFloat = Space.l
    /// A work on its own hangs in the middle, up to this share of the door's width.
    static let soloShare: CGFloat = 0.7
    /// The first row gives up this much (× its width, from 1.414) to keep what follows it on the first screen too.
    static let comfortable: CGFloat = 1.25
    /// 拍照小技巧 while closed. Opening it must not move anything else, so the plan never uses its measured height.
    static let closedTips: CGFloat = 52

    /// The distance between two pieces. `tight`: a short phone (iPhone SE).
    static func spacing(_ above: DoorPiece, _ below: DoorPiece, tight: Bool) -> CGFloat {
        switch (above, below) {
        case (.title, .work): tight ? Space.m : 18       // the tape reaches 7 pt up into it
        case (.headline, .samples): tight ? Space.l : 22 // so do the tiles' magnets (16 pt)
        case (.samples, .howTo): Space.m
        default: tight ? Space.l : Space.xl
        }
    }

    /// - Parameters:
    ///   - visible: how much of the door's content shows above the counter before any scrolling; nil until it is known.
    ///   - columns: 2; 1 with accessibility text sizes; 4 in a narrow iPad window.
    ///   - measure: a piece's height for a width and an offered height (nil: its own).
    static func make(_ pieces: [DoorPiece], width: CGFloat, visible: CGFloat?, columns: Int = 2, tight: Bool = false,
                     measure: (_ index: Int, _ width: CGFloat, _ offer: CGFloat?) -> CGFloat) -> PhoneDoorPlan {
        var places = [Place](repeating: Place(), count: pieces.count)
        let mats = 2 * HungPrintMetrics.homeMat

        func gap(above i: Int) -> CGFloat { i == 0 ? 0 : spacing(pieces[i - 1], pieces[i], tight: tight) }

        /// What to keep free under piece `i`: for all that follows it, for all but the last, … for nothing — each with
        /// the clearance over the counter.
        func following(_ i: Int) -> [CGFloat] {
            var free = [clearance]
            var total: CGFloat = 0
            for k in pieces.indices where k > i {
                total += gap(above: k) + (pieces[k] == .tips ? closedTips : measure(k, width, nil))
                free.append(total + clearance)
            }
            return free.reversed()
        }

        /// The works, from `top`; returns where they end.
        func hang(_ works: Range<Int>, top: CGFloat) -> CGFloat {
            // A wide window's four columns are for four works; two works get the whole door between them.
            let columns = columns > 2 ? min(columns, max(works.count, 2)) : columns
            let column = (width - columnGap * CGFloat(columns - 1)) / CGFloat(columns)
            let artwork = column - mats
            if columns > 1, works.count == 1, case .work(let aspect) = pieces[works.lowerBound] {
                // A single work: one big print in the middle of the door, as tall as the first screen has room for.
                let i = works.lowerBound
                let most = (width * soloShare).rounded() - mats
                var cap = most * PrintFit.tallest
                if let visible {
                    let room = visible - top - clearance - measure(i, column, 0)
                    cap = room >= artwork * PrintFit.shortest ? min(cap, room.rounded(.down)) : artwork * PrintFit.tallest
                }
                let art = PrintFit.artwork(aspect: aspect, width: most, cap: cap)
                // Its column: the paper's width, never narrower than in two columns (the placard), and wide enough for
                // the height (a tall strip: PrintFit.tallest goes by the column).
                let own = max(column, art.width + mats, art.height / PrintFit.tallest + mats)
                let height = measure(i, own, cap)
                places[i] = Place(frame: CGRect(x: (width - own) / 2, y: top, width: own, height: height), offer: cap)
                return top + height
            }

            let rowGap = spacing(pieces[works.lowerBound], pieces[works.lowerBound], tight: tight)
            // One column (large text): the placards need the whole width, the prints don't.
            let limit = columns == 1 ? (width * soloShare - mats) * PrintFit.tallest : nil
            var y = top
            for start in stride(from: works.lowerBound, to: works.upperBound, by: columns) {
                let cells = start..<min(start + columns, works.upperBound)
                var offer = limit
                if start == works.lowerBound, let visible {
                    let least = min(artwork, width * soloShare - mats) * PrintFit.shortest
                    let wants: [(free: CGFloat, least: CGFloat)]
                    if cells.upperBound < works.upperBound {
                        wants = [(free: rowGap + secondRowPeek, least: least), (free: clearance, least: least)]
                    } else {
                        let free = following(cells.upperBound - 1)
                        wants = free.dropLast().map { (free: $0, least: artwork * comfortable) }
                            + [(free: clearance, least: least)]
                    }
                    let cap = PrintFit.rowCap(natural: cells.map { measure($0, column, limit) }.max() ?? 0,
                                              fixed: cells.map { measure($0, column, 0) }.max() ?? 0,
                                              room: visible - top, wants: wants)
                    offer = cap.map { min($0, limit ?? .infinity) } ?? limit
                }
                var tallest: CGFloat = 0
                for (n, i) in cells.enumerated() {
                    let height = measure(i, column, offer)
                    places[i] = Place(frame: CGRect(x: CGFloat(n) * (column + columnGap), y: y, width: column, height: height),
                                      offer: offer)
                    tallest = max(tallest, height)
                }
                y += tallest + rowGap
            }
            return y - rowGap
        }

        /// The 看範例 tiles: their photos take the room that is left over (SampleStrip.heights).
        func samplesOffer(_ i: Int, top: CGFloat) -> CGFloat {
            let least = measure(i, width, 0)
            let usual = least + SampleStrip.usual - SampleStrip.least
            guard let visible else { return usual }
            // With what follows on the first screen while the photos keep their usual height; otherwise the tiles alone.
            if let room = following(i).dropLast().map({ visible - top - $0 }).first(where: { $0 >= usual }) { return room }
            let alone = visible - top - clearance
            return alone >= least ? alone : usual
        }

        var y: CGFloat = 0
        var i = 0
        while i < pieces.count {
            let piece = pieces[i]
            var top = y + gap(above: i)
            switch piece {
            case .work:
                var end = i
                while end < pieces.count, case .work = pieces[end] { end += 1 }
                y = hang(i..<end, top: top)
                i = end
                continue
            case .samples:
                let offer = samplesOffer(i, top: top)
                let height = measure(i, width, offer)
                places[i] = Place(frame: CGRect(x: 0, y: top, width: width, height: height), offer: offer)
                y = top + height
            default:
                let height = measure(i, width, nil)
                if let visible, let least = piece.leastShown(height: height),
                   top - piece.overhang < visible, visible - top < least {
                    top = visible + piece.overhang + 2
                }
                places[i] = Place(frame: CGRect(x: 0, y: top, width: width, height: height))
                y = top + height
            }
            i += 1
        }
        // The door reaches the counter even with little on it.
        return PhoneDoorPlan(places: places, height: max(y, visible ?? 0))
    }
}

/// The phone's main door: PhoneDoorPlan with the real views. Its children say what they are with `doorPiece(_:)`.
struct PhoneDoorLayout: Layout {
    /// How much of the door's content shows above the counter on the first screen; nil until it is measured.
    var visible: CGFloat?
    var columns = 2
    var tight = false

    private func plan(_ width: CGFloat, _ subviews: Subviews) -> PhoneDoorPlan {
        PhoneDoorPlan.make(subviews.map { $0[DoorPieceKey.self] }, width: width, visible: visible, columns: columns,
                           tight: tight) { index, width, offer in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: offer)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 320)
        return CGSize(width: width, height: plan(width, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, plan(bounds.width, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX + place.frame.minX, y: bounds.minY + place.frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(width: place.frame.width, height: place.offer))
        }
    }
}

// MARK: The iPad's doors

/// What hangs on the iPad's wall of prints: big prints, the small ones beside a big one, the dashed 下一張貼這裡.
enum WallPiece: Equatable, Sendable {
    case big, small, slot
}

private struct WallPieceKey: LayoutValueKey {
    static let defaultValue: WallPiece = .big
}

extension View {
    /// What this view is on the iPad's wall (PadWallLayout). Outermost modifier.
    func wallPiece(_ piece: WallPiece) -> some View { layoutValue(key: WallPieceKey.self, value: piece) }
}

/// The iPad's wall of prints (1.4.0's arrangements: one and a slot, two, or one and four small ones), round 4: the
/// prints hug their artworks and are as tall as the height the wall gets, so the whole fridge stays on one screen —
/// bigger on a big iPad, a little smaller on an 11-inch one — between `shortest` and `tallest`.
struct PadWallPlan: Equatable {
    typealias Place = PhoneDoorPlan.Place

    var places: [Place]
    var height: CGFloat

    static let gap: CGFloat = 28
    static let smallGap: CGFloat = Space.m
    static let smallRowGap: CGFloat = Space.xl
    /// The small prints never get shorter than this.
    static let smallShortest: CGFloat = 90

    static func make(_ pieces: [WallPiece], width: CGFloat, height: CGFloat?, tallest: CGFloat, shortest: CGFloat,
                     measure: (_ index: Int, _ width: CGFloat, _ offer: CGFloat?) -> CGFloat) -> PadWallPlan {
        var places = [Place](repeating: Place(), count: pieces.count)
        let mats = 2 * HungPrintMetrics.homeMat
        let bigs = pieces.indices.filter { pieces[$0] == .big }
        let smalls = pieces.indices.filter { pieces[$0] == .small }
        guard !bigs.isEmpty else {
            // Only the slot (landscape, nothing kept yet this time): the whole width.
            let h = min(max(height ?? tallest + mats, shortest + mats), tallest + mats)
            for i in pieces.indices { places[i] = Place(frame: CGRect(x: 0, y: 0, width: width, height: h), offer: h) }
            return PadWallPlan(places: places, height: pieces.isEmpty ? 0 : h)
        }

        let column = (width - gap) / 2
        let fixed = bigs.map { measure($0, column, 0) }.max() ?? 0
        let cap = min(max((height ?? .infinity) - fixed, shortest), tallest)
        var bottom: CGFloat = 0
        for (n, i) in bigs.enumerated() {
            let h = measure(i, column, cap)
            places[i] = Place(frame: CGRect(x: CGFloat(n) * (column + gap), y: 0, width: column, height: h), offer: cap)
            bottom = max(bottom, h)
        }
        for i in pieces.indices where pieces[i] == .slot {
            // As tall as the paper beside it.
            let paper = measure(bigs[0], column, cap) - measure(bigs[0], column, 0) + mats
            places[i] = Place(frame: CGRect(x: column + gap, y: 0, width: column, height: paper), offer: paper)
        }
        if !smalls.isEmpty {
            let grid = GridPlan.make(count: smalls.count, columns: 2, width: column, height: bottom, gap: smallGap,
                                     rowGap: smallRowGap, shortest: smallShortest) { measure(smalls[$0], $1, $2) }
            for (n, i) in smalls.enumerated() {
                places[i] = grid.places[n]
                places[i].frame.origin.x += column + gap
            }
            bottom = max(bottom, grid.height)
        }
        return PadWallPlan(places: places, height: bottom)
    }
}

/// A plain grid of small prints that shares a given height between its rows (the iPad's 2 × 2 beside the big print, and
/// the museum door in landscape).
struct GridPlan: Equatable {
    var places: [PhoneDoorPlan.Place]
    var height: CGFloat

    static func make(count: Int, columns: Int, width: CGFloat, height: CGFloat?, gap: CGFloat, rowGap: CGFloat,
                     shortest: CGFloat, measure: (_ index: Int, _ width: CGFloat, _ offer: CGFloat?) -> CGFloat) -> GridPlan {
        guard count > 0, columns > 0 else { return GridPlan(places: [], height: 0) }
        let column = (width - gap * CGFloat(columns - 1)) / CGFloat(columns)
        let rows = (count + columns - 1) / columns
        let rowHeight = height.map { ($0 - rowGap * CGFloat(rows - 1)) / CGFloat(rows) }
        var places: [PhoneDoorPlan.Place] = []
        var y: CGFloat = 0
        for row in 0..<rows {
            let cells = row * columns..<min((row + 1) * columns, count)
            let fixed = cells.map { measure($0, column, 0) }.max() ?? 0
            let offer = rowHeight.map { max(($0 - fixed).rounded(.down), shortest) }
            var tallest: CGFloat = 0
            for (n, i) in cells.enumerated() {
                let h = measure(i, column, offer)
                places.append(.init(frame: CGRect(x: CGFloat(n) * (column + gap), y: y, width: column, height: h), offer: offer))
                tallest = max(tallest, h)
            }
            y += tallest + rowGap
        }
        return GridPlan(places: places, height: y - rowGap)
    }
}

/// PadWallPlan with the real views. In the fridge's stack it takes the height the other things leave.
struct PadWallLayout: Layout {
    var tallest: CGFloat
    var shortest: CGFloat

    private func plan(_ width: CGFloat, _ height: CGFloat?, _ subviews: Subviews) -> PadWallPlan {
        PadWallPlan.make(subviews.map { $0[WallPieceKey.self] }, width: width, height: height, tallest: tallest,
                         shortest: shortest) { index, width, offer in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: offer)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 800)
        return CGSize(width: width, height: plan(width, proposal.height, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, plan(bounds.width, bounds.height, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX + place.frame.minX, y: bounds.minY + place.frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(width: place.frame.width, height: place.offer))
        }
    }
}

/// GridPlan with the real views (the museum door in landscape).
struct PrintGridLayout: Layout {
    var columns: Int
    var gap: CGFloat = Space.m
    var rowGap: CGFloat = Space.xl
    var shortest: CGFloat = PadWallPlan.smallShortest

    private func plan(_ width: CGFloat, _ height: CGFloat?, _ subviews: Subviews) -> GridPlan {
        GridPlan.make(count: subviews.count, columns: columns, width: width, height: height, gap: gap, rowGap: rowGap,
                      shortest: shortest) { index, width, offer in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: offer)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 400)
        return CGSize(width: width, height: plan(width, proposal.height, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, plan(bounds.width, bounds.height, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX + place.frame.minX, y: bounds.minY + place.frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(width: place.frame.width, height: place.offer))
        }
    }
}
