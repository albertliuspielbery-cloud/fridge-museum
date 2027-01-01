import SwiftUI

// The home fridge's layout (round 4, 1.6.0): the works take the biggest place on the door, everything else steps back.
//
// The maths is plain functions (HomeLayoutTests); the `Layout`s only measure their subviews and place them, in one pass.
// The one thing measured outside is the height from the top of the page to the counter (`room`, HomePageLayout). Nothing
// on the page can change it, and from there every height is offered from parent to child — so no value measured on the
// page ever comes back into it (nothing jumps, nothing can loop, also while something animates), and scrolling lays
// nothing out again.
//
// While something animates SwiftUI may lay out on a background thread (LayoutThreadRuleTests). Nothing in this file
// belongs to the main actor, so the compiler keeps anything that does (UIKit, the app's state) out of it.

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

    /// The long edge (pixels) to decode for an artwork shown at `size`; 0 where its thumbnail (480 px) is as good. In steps,
    /// so a print that gets a few points bigger or smaller keeps its picture.
    static func pixels(for size: CGSize, scale: CGFloat) -> Int {
        let edge = max(size.width, size.height) * scale
        guard edge.isFinite, edge > CGFloat(ImageProcessor.thumbnailMaxEdge) * 1.05 else { return 0 }
        return min(2400, Int((edge / 120).rounded(.up)) * 120)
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

/// One work on the door: the print, hugging its artwork and centred in the column, over its placard.
struct WorkCellPlan: Equatable {
    var artwork: CGSize
    /// The placard's width. It is centred under the paper.
    var placard: CGFloat
    var height: CGFloat

    /// The placard's width under a paper this wide: the same, so their edges line up (as wide as the column it stuck out on
    /// both sides of a print that is narrower) — but at least `least`, for the words, and never wider than the column.
    static func placardWidth(paper: CGFloat, column: CGFloat, least: CGFloat) -> CGFloat {
        min(max(paper, least), column)
    }

    /// - Parameters:
    ///   - cap: how tall the artwork may be (nil: PrintFit's own limit).
    ///   - words: the gap and the placard under the print, for a width; 0 without a placard.
    static func make(aspect: CGFloat, column: CGFloat, cap: CGFloat?, mat: CGFloat = HungPrintMetrics.homeMat,
                     placardLeast: CGFloat, words: (CGFloat) -> CGFloat) -> WorkCellPlan {
        let art = PrintFit.artwork(aspect: aspect, width: column - 2 * mat, cap: cap)
        let placard = placardWidth(paper: art.width + 2 * mat, column: column, least: placardLeast)
        return WorkCellPlan(artwork: art, placard: placard, height: art.height + 2 * mat + words(placard))
    }

    /// The plan that came out `height` tall. The artwork is what the placard leaves of it, and the placard is as wide as
    /// the artwork: a narrower placard can only be taller, so a few rounds from the widest one settle it.
    static func make(aspect: CGFloat, column: CGFloat, height: CGFloat, mat: CGFloat = HungPrintMetrics.homeMat,
                     placardLeast: CGFloat, words: (CGFloat) -> CGFloat) -> WorkCellPlan {
        var plan = make(aspect: aspect, column: column, cap: nil, mat: mat, placardLeast: placardLeast, words: words)
        for _ in 0..<4 where plan.height > height + 0.5 {
            plan = make(aspect: aspect, column: column, cap: height - (plan.height - plan.artwork.height), mat: mat,
                        placardLeast: placardLeast, words: words)
        }
        return plan
    }
}

/// WorkCellPlan with the real views: the print, then (when there is one) the placard.
/// The height it is offered is how tall the *artwork* may be, not the whole cell: the door (phone) and the wall (iPad)
/// choose it for a whole row, so the works of a row share one limit whatever their placards. An offer of 0 therefore
/// answers everything but the artwork (with the placard at its narrowest, so at its tallest).
struct WorkCellLayout: Layout {
    var aspect: CGFloat
    /// Between the paper and the placard.
    var gap: CGFloat
    /// The placard's least width. nil (phone): what its words need to stay on one line each, so following a narrower
    /// print never makes the placard taller than it is in the whole column (a line there is a line less of artwork).
    var placardLeast: CGFloat?

    private func least(_ subviews: Subviews) -> CGFloat {
        if let placardLeast { return placardLeast }
        return subviews.count > 1 ? subviews[1].sizeThatFits(.unspecified).width.rounded(.up) + 1 : 0
    }

    private func words(_ subviews: Subviews, _ width: CGFloat) -> CGFloat {
        subviews.count > 1 ? gap + subviews[1].sizeThatFits(ProposedViewSize(width: width, height: nil)).height : 0
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 160)
        let plan = WorkCellPlan.make(aspect: aspect, column: width, cap: proposal.height, placardLeast: least(subviews)) {
            words(subviews, $0)
        }
        return CGSize(width: width, height: plan.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let print = subviews.first else { return }
        // From the height this cell got (not the proposal, which a view around it may have changed on the way).
        let plan = WorkCellPlan.make(aspect: aspect, column: bounds.width, height: bounds.height,
                                     placardLeast: least(subviews)) {
            words(subviews, $0)
        }
        let mats = 2 * HungPrintMetrics.homeMat
        let paper = CGSize(width: plan.artwork.width + mats, height: plan.artwork.height + mats)
        print.place(at: CGPoint(x: bounds.midX, y: bounds.minY), anchor: .top, proposal: ProposedViewSize(paper))
        if subviews.count > 1 {
            subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.minY + paper.height + gap), anchor: .top,
                              proposal: ProposedViewSize(width: plan.placard, height: nil))
        }
    }
}

private extension ProposedViewSize {
    func finiteWidth(or fallback: CGFloat) -> CGFloat {
        guard let width, width.isFinite else { return fallback }
        return width
    }
}

// MARK: The page

/// The home's page: the title row, then the fridge, which is offered exactly the height that is left down to the counter.
/// On the phone that tells the door how much of it shows (PhoneDoorLayout); on iPad the prints grow or shrink to fill it
/// (`frame(minHeight:)` asked for the natural height first: they never shrank, and on an 11-inch iPad the lower part of
/// the door was behind the counter). The fridge gets taller only when it needs more; then the page scrolls.
///
/// From here to PhoneDoorLayout nothing but our own layouts hands the height on. What the door does with more height is not
/// more of the same (something may come out from behind the counter), so it has to be placed with the very offer it was
/// measured with — and a VStack places its children with an offer worked out anew from the height it ended up with.
struct HomePageLayout: Layout {
    /// From the top of the page to the counter; nil until it is measured: everything at its own height.
    var room: CGFloat?
    /// Above the title row, and between it and the fridge.
    var top: CGFloat
    var gap: CGFloat
    /// On both sides of the fridge.
    var side: CGFloat = 0
    /// Between the fridge and the counter (iPad).
    var floor: CGFloat = 0
    /// Under the fridge, at the end of the page.
    var bottom: CGFloat

    /// The height the fridge is offered under what stands `above` it. nil: unknown, or too little to go by.
    static func fridge(room: CGFloat?, above: CGFloat, floor: CGFloat) -> CGFloat? {
        guard let room, room - above - floor > 200 else { return nil }
        return room - above - floor
    }

    private func fridge(_ subviews: Subviews, width: CGFloat) -> (top: CGFloat, offer: CGFloat?) {
        let header = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        let above = top + header + gap
        return (above, Self.fridge(room: room, above: above, floor: floor))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 375)
        let (above, offer) = fridge(subviews, width: width)
        let height = subviews.last?.sizeThatFits(ProposedViewSize(width: max(width - 2 * side, 0), height: offer)).height ?? 0
        return CGSize(width: width, height: above + max(height, offer ?? 0) + bottom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (above, offer) = fridge(subviews, width: bounds.width)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.minY + top), anchor: .topLeading,
                              proposal: ProposedViewSize(width: bounds.width, height: nil))
        subviews.last?.place(at: CGPoint(x: bounds.minX + side, y: bounds.minY + above), anchor: .topLeading,
                             proposal: ProposedViewSize(width: max(bounds.width - 2 * side, 0), height: offer))
    }
}

/// The freezer over the main door (Fridge); the main door is offered what is left of the height.
struct FridgeLayout: Layout {
    /// Between the two doors.
    static let seam: CGFloat = 7
    /// Right of the doors: their side panel.
    static let side: CGFloat = 10

    private func offers(_ proposal: ProposedViewSize, width: CGFloat, _ subviews: Subviews) -> (freezer: CGFloat, main: ProposedViewSize) {
        let freezer = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        return (freezer, ProposedViewSize(width: width, height: proposal.height.map { max($0 - freezer - Self.seam, 0) }))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 320)
        let (freezer, main) = offers(proposal, width: max(width - Self.side, 0), subviews)
        return CGSize(width: width, height: freezer + Self.seam + (subviews.last?.sizeThatFits(main).height ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = max(bounds.width - Self.side, 0)
        let (freezer, main) = offers(proposal, width: width, subviews)
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: width, height: nil))
        subviews.last?.place(at: CGPoint(x: bounds.minX, y: bounds.minY + freezer + Self.seam), anchor: .topLeading, proposal: main)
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

    /// How far it sticks up over its own top edge (the corner of the tips card's tilted tape).
    var overhang: CGFloat { self == .tips ? 15 : 0 }
}

private struct DoorPieceKey: LayoutValueKey {
    static let defaultValue: DoorPiece = .note
}

extension View {
    /// What this view is on the phone's main door (PhoneDoorLayout). Outermost modifier.
    func doorPiece(_ piece: DoorPiece) -> some View { layoutValue(key: DoorPieceKey.self, value: piece) }
}

/// How tall the photo strips of the 看範例 tiles are: they take the room that is left on an empty fridge, between these.
enum SampleStrip {
    static let least: CGFloat = 48
    static let usual: CGFloat = 72
    static let tallest: CGFloat = 192
    /// iPad: the tiles are 250–410 pt wide and the door is tall; the strips used to be 120 there.
    static let padTallest: CGFloat = 280
}

/// The counter's 平面畫作 / 立體勞作 switch, between the cat and the crayon cup: its words come first. On a narrow phone
/// (Japanese on an iPhone SE was cut to 「立体の…」) the margins around them give way; where even that is too wide (large
/// text, Display Zoom) the switch stands alone.
enum SwitchRowFit {
    static let margins: ClosedRange<CGFloat> = 10...16
    /// The cat, the cup and the least space beside the switch.
    static let props: CGFloat = 52 + 30 + 8
    /// The switch without its words and their margins: two dots with their gaps, the gap between the halves, the groove.
    static let parts: CGFloat = 2 * (9 + 7) + 4 + 8

    /// - Parameters:
    ///   - width: what the row has (0: not known yet).
    ///   - words: the two words together.
    static func make(width: CGFloat, words: CGFloat) -> (margin: CGFloat, props: Bool) {
        guard width > 0 else { return (margins.upperBound, true) }
        for beside in [props, 0] {
            let margin = ((width - beside - parts - words) / 4).rounded(.down)
            if margin >= margins.lowerBound { return (min(margin, margins.upperBound), beside > 0) }
        }
        return (margins.lowerBound, false)   // the words get a little smaller (KindSwitch)
    }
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
    /// Between a print and its placard.
    static let placardGap: CGFloat = Space.s
    /// What must show over the counter of a placard (its first line) and of a lower row's prints; with less, nothing does.
    static let placardShows: CGFloat = 32
    static let printShows: CGFloat = 14
    /// How far a print's magnet (or tape) sticks up over its paper.
    static let printOverhang: CGFloat = 14

    /// The distance between two pieces. `tight`: a short phone (iPhone SE).
    static func spacing(_ above: DoorPiece, _ below: DoorPiece, tight: Bool) -> CGFloat {
        switch (above, below) {
        case (.title, .work): tight ? Space.m : 18       // the tape reaches 7 pt up into it
        case (.headline, .samples): tight ? Space.l : 22 // so do the tiles' magnets (16 pt)
        case (.samples, .howTo): Space.m
        default: tight ? Space.l : Space.xl
        }
    }

    /// The top of something on a row. `overhang`: how far it sticks up over that (a print's tape or magnet).
    struct Edge: Equatable {
        var top: CGFloat
        var least: CGFloat
        var overhang: CGFloat = 0
    }

    /// How far down a row goes so that nothing on it shows only its top edge over the counter. A drawing cut by the
    /// counter is fine; a 3 pt sliver of its placard, or a piece of tape on its own, looks like something broken. 0 when
    /// there is none — or when it would take more than `most`.
    static func settle(_ edges: [Edge], visible: CGFloat, most: CGFloat = Space.xxxl) -> CGFloat {
        func isClean(_ shift: CGFloat) -> Bool {
            edges.allSatisfy { edge in
                let shown = visible - edge.top - shift
                return shown >= edge.least || shown <= -edge.overhang
            }
        }
        let shifts: [CGFloat] = edges.map { visible - $0.top + $0.overhang + 2 }.filter { $0 > 0 && $0 <= most }.sorted()
        return isClean(0) ? 0 : shifts.first(where: isClean) ?? 0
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

        /// `settle` for a row of works at `y`: their placards, and below the first row the prints themselves.
        func settled(_ cells: [(index: Int, width: CGFloat, height: CGFloat)], offer: CGFloat?, y: CGFloat, first: Bool) -> CGFloat {
            guard let visible else { return 0 }
            var edges = cells.map { cell -> Edge in
                guard case .work(let aspect) = pieces[cell.index] else { return Edge(top: y, least: 0) }
                let above = PrintFit.artwork(aspect: aspect, width: cell.width - mats, cap: offer).height + mats + placardGap
                return Edge(top: y + above, least: min(placardShows, max(cell.height - above, 0)))
            }
            if !first { edges.append(Edge(top: y, least: printShows, overhang: printOverhang)) }
            return settle(edges, visible: visible)
        }

        /// The works, from `top`; returns where they end, and how far the first row moved down (`settle`) — the title
        /// over it goes along.
        func hang(_ works: Range<Int>, top: CGFloat) -> (end: CGFloat, moved: CGFloat) {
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
                let moved = settled([(i, own, height)], offer: cap, y: top, first: true)
                places[i] = Place(frame: CGRect(x: (width - own) / 2, y: top + moved, width: own, height: height), offer: cap)
                return (top + moved + height, moved)
            }

            let rowGap = spacing(pieces[works.lowerBound], pieces[works.lowerBound], tight: tight)
            // One column (large text): the placards need the whole width, the prints don't.
            let limit = columns == 1 ? (width * soloShare - mats) * PrintFit.tallest : nil
            var y = top
            var moved: CGFloat = 0
            for start in stride(from: works.lowerBound, to: works.upperBound, by: columns) {
                let cells = start..<min(start + columns, works.upperBound)
                let first = start == works.lowerBound
                var offer = limit
                if first, let visible {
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
                let heights = cells.map { measure($0, column, offer) }
                let shift = settled(zip(cells, heights).map { (index: $0, width: column, height: $1) }, offer: offer, y: y, first: first)
                if first { moved = shift }
                y += shift
                for (n, i) in cells.enumerated() {
                    places[i] = Place(frame: CGRect(x: CGFloat(n) * (column + columnGap), y: y, width: column, height: heights[n]),
                                      offer: offer)
                }
                y += (heights.max() ?? 0) + rowGap
            }
            return (y - rowGap, moved)
        }

        /// The 看範例 tiles: their photos take the room that is left over (SampleStrip).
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
                let hung = hang(i..<end, top: top)
                if i > 0, pieces[i - 1] == .title { places[i - 1].frame.origin.y += hung.moved }
                y = hung.end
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
/// The height it is offered ends at the counter (HomePageLayout): that is how much of it shows on the first screen.
struct PhoneDoorLayout: Layout {
    /// The door's margins around what hangs on it. (Not a `.padding`: see HomePageLayout.) The one at the bottom may as
    /// well be behind the counter.
    var margins = EdgeInsets()
    var columns = 2
    var tight = false

    private func plan(_ width: CGFloat, offered: CGFloat?, _ subviews: Subviews) -> PhoneDoorPlan {
        PhoneDoorPlan.make(subviews.map { $0[DoorPieceKey.self] }, width: max(width - margins.leading - margins.trailing, 0),
                           visible: offered.map { max($0 - margins.top, 0) }, columns: columns, tight: tight) { index, width, offer in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: offer)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 320)
        return CGSize(width: width, height: margins.top + plan(width, offered: proposal.height, subviews).height + margins.bottom)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, place) in zip(subviews, plan(bounds.width, offered: proposal.height, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX + margins.leading + place.frame.minX,
                                      y: bounds.minY + margins.top + place.frame.minY),
                          anchor: .topLeading, proposal: ProposedViewSize(width: place.frame.width, height: place.offer))
        }
    }
}

// MARK: The iPad's doors

/// The iPad home's sizes around the works. A 13-inch iPad has room for all of it. On a smaller one (11-inch, mini: 140 to
/// 290 pt less between the status bar and the counter) the title row, the freezer and the margins step back, so the prints
/// stay as wide as their columns — upright — and the whole fridge still stands on one screen.
struct PadSizes: Equatable {
    /// MagnetWordmark's scale.
    var wordmark: CGFloat
    /// Above the title row, and between it and the fridge (the bow stands 12 pt up into it).
    var headerTop: CGFloat
    var headerGap: CGFloat
    /// The freezer: Bibi's face, and the margins above and below it.
    var face: CGFloat
    var freezerMargin: CGFloat
    /// The doors' top and bottom margins, and the gap between what hangs on them.
    var doorMargin: CGFloat
    var doorGap: CGFloat
    /// The section title, and the gap between it and the prints.
    var title: CGFloat
    var titleGap: CGFloat
    /// Between the fridge and the counter. Sideways it stands on it.
    var floor: CGFloat
    /// An empty fridge: the 看範例 tiles' words and the how-to a size up, to go with their photos.
    var largeTiles = true

    /// - Parameter room: from the status bar to the counter; 0 until it is measured.
    static func make(landscape: Bool, room: CGFloat) -> PadSizes {
        let small = room > 0 && room < (landscape ? 700 : 1050)
        if landscape {
            return small
                ? PadSizes(wordmark: 0.95, headerTop: 2, headerGap: 16, face: 130, freezerMargin: 6, doorMargin: 22,
                           doorGap: 18, title: 28, titleGap: 18, floor: 4, largeTiles: false)
                : PadSizes(wordmark: 1.1, headerTop: 10, headerGap: 24, face: 150, freezerMargin: 8, doorMargin: 28,
                           doorGap: 24, title: 32, titleGap: 22, floor: 4)
        }
        return small
            ? PadSizes(wordmark: 1.2, headerTop: 4, headerGap: 18, face: 200, freezerMargin: 16, doorMargin: 24,
                       doorGap: 22, title: 30, titleGap: 20, floor: 20)
            : PadSizes(wordmark: 1.4, headerTop: 10, headerGap: 26, face: 240, freezerMargin: 26, doorMargin: 30,
                       doorGap: 26, title: 32, titleGap: 24, floor: 24)
    }
}

/// What hangs on the iPad's main door, top to bottom.
enum PadDoorPiece: Equatable, Sendable {
    /// 上一張還沒收進, or 備份提醒: its own height.
    case note
    /// The wall of prints with its title, or the empty fridge: the height the others leave.
    case works
    /// 到美術館看全部 and 拍照小技巧, side by side.
    case foot
}

private struct PadDoorPieceKey: LayoutValueKey {
    static let defaultValue: PadDoorPiece = .works
}

extension View {
    /// What this view is on the iPad's main door (PadDoorLayout). Outermost modifier.
    func padDoorPiece(_ piece: PadDoorPiece) -> some View { layoutValue(key: PadDoorPieceKey.self, value: piece) }
}

/// Where everything on the iPad's main door goes: the works take the height the rest leaves.
struct PadDoorPlan: Equatable {
    typealias Place = PhoneDoorPlan.Place

    var places: [Place]
    var height: CGFloat

    /// 到美術館看全部 and 拍照小技巧 while closed.
    static let closedFoot: CGFloat = 57

    /// - Parameters:
    ///   - height: what the door has for it all; nil: everything at its natural height.
    ///   - foot: the most the foot counts for. Opening 拍照小技巧 makes the door longer (the page scrolls); it never changes
    ///     the prints.
    static func make(_ pieces: [PadDoorPiece], width: CGFloat, height: CGFloat?, gap: CGFloat, foot: CGFloat,
                     measure: (_ index: Int, _ width: CGFloat, _ offer: CGFloat?) -> CGFloat) -> PadDoorPlan {
        let own = pieces.indices.map { pieces[$0] == .works ? 0 : measure($0, width, nil) }
        let taken = zip(pieces, own).reduce(gap * CGFloat(max(pieces.count - 1, 0))) { sum, piece in
            sum + (piece.0 == .foot ? min(piece.1, foot) : piece.1)
        }
        var places: [Place] = []
        var y: CGFloat = 0
        for i in pieces.indices {
            var h = own[i]
            var offer: CGFloat?
            if pieces[i] == .works {
                offer = height.map { max($0 - taken, 0) }
                h = measure(i, width, offer)
            }
            places.append(Place(frame: CGRect(x: 0, y: y, width: width, height: h), offer: offer))
            y += h + gap
        }
        return PadDoorPlan(places: places, height: max(y - gap, 0))
    }
}

/// PadDoorPlan with the real views.
struct PadDoorLayout: Layout {
    var gap: CGFloat
    /// PadDoorPlan.closedFoot, scaled with the text.
    var closedFoot: CGFloat = PadDoorPlan.closedFoot

    private func plan(_ width: CGFloat, _ height: CGFloat?, foot: CGFloat, _ subviews: Subviews) -> PadDoorPlan {
        PadDoorPlan.make(subviews.map { $0[PadDoorPieceKey.self] }, width: width, height: height, gap: gap,
                         foot: foot) { index, width, offer in
            subviews[index].sizeThatFits(ProposedViewSize(width: width, height: offer)).height
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.finiteWidth(or: 800)
        return CGSize(width: width, height: plan(width, proposal.height, foot: closedFoot, subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        // The height it got includes the foot as it is, open or closed: what that leaves is exactly what the works got.
        for (subview, place) in zip(subviews, plan(bounds.width, bounds.height, foot: .infinity, subviews).places) {
            subview.place(at: CGPoint(x: bounds.minX, y: bounds.minY + place.frame.minY), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: place.offer))
        }
    }
}

/// What hangs on the iPad's wall of prints: big prints, the small ones beside a big one, the dashed 下一張貼這裡.
enum WallPiece: Equatable, Sendable {
    case big(aspect: CGFloat)
    case small, slot

    /// A big print's shape.
    var bigAspect: CGFloat? {
        if case .big(let aspect) = self { aspect } else { nil }
    }
}

private struct WallPieceKey: LayoutValueKey {
    static let defaultValue: WallPiece = .small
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
    static let smallShortest: CGFloat = 76

    static func make(_ pieces: [WallPiece], width: CGFloat, height: CGFloat?, tallest: CGFloat, shortest: CGFloat,
                     measure: (_ index: Int, _ width: CGFloat, _ offer: CGFloat?) -> CGFloat) -> PadWallPlan {
        var places = [Place](repeating: Place(), count: pieces.count)
        let mats = 2 * HungPrintMetrics.homeMat
        let bigs = pieces.indices.filter { pieces[$0].bigAspect != nil }
        let smalls = pieces.indices.filter { pieces[$0] == .small }
        guard !bigs.isEmpty else {
            // Only the slot (landscape, nothing kept yet this time): the whole width.
            let h = min(max(height ?? tallest + mats, shortest + mats), tallest + mats)
            for i in pieces.indices { places[i] = Place(frame: CGRect(x: 0, y: 0, width: width, height: h), offer: h) }
            return PadWallPlan(places: places, height: pieces.isEmpty ? 0 : h)
        }

        let column = (width - gap) / 2
        func artwork(_ i: Int, _ cap: CGFloat) -> CGSize {
            PrintFit.artwork(aspect: pieces[i].bigAspect ?? 1, width: column - mats, cap: cap)
        }
        // The tallest limit for which the big prints, each with its placard, end at `height`. (A narrower print can make
        // its placard a line taller, hence the rounds.)
        var cap = tallest
        if let height {
            for _ in 0..<4 {
                let over = (bigs.map { measure($0, column, cap) }.max() ?? 0) - height
                guard over > 0.5, cap > shortest else { break }
                cap = max((bigs.map { artwork($0, cap).height }.max() ?? cap) - over, shortest)
            }
        }
        var bottom: CGFloat = 0
        for (n, i) in bigs.enumerated() {
            let h = measure(i, column, cap)
            places[i] = Place(frame: CGRect(x: CGFloat(n) * (column + gap), y: 0, width: column, height: h), offer: cap)
            bottom = max(bottom, h)
        }
        for i in pieces.indices where pieces[i] == .slot {
            // The next sheet of paper: as big as the one beside it (beside a long strip, a page of that height).
            let art = artwork(bigs[0], cap)
            let sheet = CGSize(width: min(max(art.width + mats, (art.height + mats) / 1.414), column), height: art.height + mats)
            places[i] = Place(frame: CGRect(origin: CGPoint(x: column + gap + (column - sheet.width) / 2, y: 0), size: sheet),
                              offer: sheet.height)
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
