import CoreGraphics
import SwiftUI

/// 作品頁's layout numbers (UI round 4, B3): how big the artwork is drawn, so that its card (title, who and when, the
/// child's words) still shows above the buttons. Pure functions, tested in DetailLayoutTests; `DetailColumn` below lays
/// the stacked page out with them in one pass — nothing is measured, set and measured again.
///
/// The door hugs the paper in both layouts: on iPad it is as wide as the artwork needs (within limits), so neither a
/// landscape drawing nor a long strip hangs in the middle of an empty door.
enum DetailLayout {
    /// Side by side (the artwork left, its card in a column on the right) only on a wide landscape page. On an upright iPad
    /// the column would leave the artwork less than half the page's width (a sheet of A4 474 pt wide on the 13-inch, 186
    /// pt on the mini); stacked it gets about 675 / 505 pt. Under 900 pt the column would leave the door too little.
    static func isSideBySide(_ page: CGSize) -> Bool {
        page.width >= 900 && page.width > page.height
    }

    // MARK: The door around the print

    /// The fridge door's air around the paper, and the paper's mat around the artwork.
    struct Door: Equatable, Sendable {
        var top: CGFloat
        var bottom: CGFloat
        var leading: CGFloat
        /// From the door's right edge, side panel included.
        var trailing: CGFloat
        var mat: CGFloat
        /// A very wide strip still hangs on a door, not on a shelf.
        var minHeight: CGFloat

        var horizontal: CGFloat { leading + trailing + 2 * mat }
        var vertical: CGFloat { top + bottom + 2 * mat }
    }

    /// The door's side panel (DoorSurface: 10 pt to the right of its face).
    static let doorSide: CGFloat = 10

    /// The stacked page: no handle, 18 pt beside the paper (28 on iPad), the same on both sides of the door's face.
    /// - Parameter available: the page's width inside its gutters (not the column's: an iPad's narrow column keeps the
    ///   iPad's door).
    static func stackedDoor(available: CGFloat) -> Door {
        let big = available >= 600
        let side: CGFloat = big ? 28 : 18
        return Door(top: big ? 32 : 22, bottom: big ? 28 : 20, leading: side, trailing: side + doorSide,
                    mat: big ? 12 : 9, minHeight: big ? 260 : 170)
    }

    /// Side by side: the door keeps its handle, and 56 pt on the right keep the paper off it.
    static let sideDoor = Door(top: 34, bottom: 30, leading: 30, trailing: 56, mat: 12, minHeight: 260)

    // MARK: The stacked page

    /// Above the door, between the door and the card, and between the card and the buttons' bar.
    static let topInset: CGFloat = 4
    static let cardGap: CGFloat = 18
    static let cardClearance: CGFloat = 12
    /// With only the card's first lines above the bar: they end where its fade begins, and the words' box (12 pt under
    /// them) starts where the fade is all but solid — so no edge of it shows.
    static let headClearance: CGFloat = 4
    /// What follows the card (term, tags) starts this far under it: behind the bar when the card ends right above it, so
    /// no half line shows in the bar's fade.
    static let extrasGap: CGFloat = 24
    static let extrasSpacing: CGFloat = 12
    /// The bar fades in from 4 pt above its top edge and is solid from 10 pt below it (the buttons' top edge).
    static let fadeAbove: CGFloat = 4
    static let fadeBelow: CGFloat = 10

    /// The artwork never takes more of the page than this, nor less.
    static let maxShare: CGFloat = 0.80
    static let minShare: CGFloat = 0.45
    /// The whole card shows when that leaves the artwork at least this much of its biggest size…
    static let wholeCardShare: CGFloat = 0.80
    /// …or this much, when the buttons would otherwise cut through the first lines of the child's words.
    static let leastWholeCardShare: CGFloat = 0.72
    /// With only the card's first lines above the buttons, a little room may be left: too little for the words' first line
    /// and the buttons beside it (12 + 42 pt), just enough to cut them. The door takes it (more air around the paper), so
    /// the words start behind the bar.
    static let maxSlack: CGFloat = 54

    /// An iPad's column (door, card, rows) is never narrower than the buttons' row, nor wider than this.
    static let minColumn: CGFloat = 560
    static let maxColumn: CGFloat = 1000

    /// The stacked page's column: how wide, the artwork, and the height of the door it hangs on.
    struct Column: Equatable, Sendable {
        var width: CGFloat
        var artwork: CGSize
        var door: CGFloat
    }

    /// What the card (and a notice above it) takes at a width.
    struct CardHeights: Sendable {
        /// Down to the end of its second line.
        var head: CGFloat
        var card: CGFloat
        /// Anything else between the door and the card (在「最近刪除」裡), with its gap.
        var extra: CGFloat = 0
    }

    /// The column as wide as its artwork wants: on iPhone the whole width, on iPad between `minColumn` and `maxColumn`. An
    /// upright sheet of A4 makes it about 765 pt on the 13-inch, a landscape one 1000, a long strip 560.
    /// - Parameter measure: the card's heights at a width (asked once more when the column ends up narrower).
    static func column(aspect: CGFloat, available: CGFloat, viewport: CGFloat, measure: (CGFloat) -> CardHeights) -> Column {
        let door = stackedDoor(available: available)
        let widest = min(available, maxColumn), narrowest = min(widest, minColumn)
        func column(_ width: CGFloat) -> Column {
            let h = measure(width)
            let artwork = stackedArtwork(aspect: aspect, width: width, door: door, viewport: viewport, head: h.head, card: h.card,
                                         extra: h.extra)
            return Column(width: width, artwork: artwork,
                          door: stackedDoorHeight(artwork: artwork.height, door: door, viewport: viewport, card: h))
        }
        let biggest = column(widest)
        let width = min(widest, max(narrowest, (biggest.artwork.width + door.horizontal).rounded(.up)))
        return width == widest ? biggest : column(width)
    }

    /// The door's height on the stacked page: around the artwork, plus what `maxSlack` says.
    static func stackedDoorHeight(artwork: CGFloat, door: Door, viewport: CGFloat, card: CardHeights) -> CGFloat {
        let height = doorHeight(artwork: artwork, door: door)
        let top = topInset + height + cardGap + card.extra
        let slack = viewport - headClearance - top - card.head
        // Nothing to hide when the whole card shows.
        guard top + card.card + cardClearance > viewport, slack > 0, slack <= maxSlack else { return height }
        return height + slack.rounded(.down)
    }

    /// The artwork's size on the stacked page.
    /// - Parameters:
    ///   - aspect: the artwork's width ÷ height.
    ///   - width: the column's width (the door with its side panel); `door`: nil is the door for a page this wide.
    ///   - viewport: the height between the navigation bar and the buttons' bar.
    ///   - head: the card's height down to the end of its second line; `card`: all of it.
    ///   - extra: anything else above the card (在「最近刪除」裡), with its gap.
    ///
    /// The biggest artwork that keeps the whole card (the child's words too) above the buttons. When that would shrink it
    /// below 80 % of its biggest size (small phones, long words, big type), the card's title and second line show and the
    /// words wait under the fold — unless the biggest artwork leaves some of them showing anyway, cut by the buttons: then
    /// the whole card may take the artwork down to 72 %.
    static func stackedArtwork(aspect: CGFloat, width: CGFloat, door: Door? = nil, viewport: CGFloat, head: CGFloat, card: CGFloat,
                               extra: CGFloat = 0) -> CGSize {
        let door = door ?? stackedDoor(available: width)
        let ratio = aspect > 0 ? aspect : 0.75
        let widest = max(1, width - door.horizontal)
        let biggest = min(widest / ratio, max(1, viewport * maxShare))
        let around = topInset + door.vertical + cardGap + extra
        let withCard = viewport - around - card - cardClearance, withHead = viewport - around - head - headClearance
        let share = withHead - biggest > maxSlack ? leastWholeCardShare : wholeCardShare
        let height = withCard >= biggest * share ? min(biggest, withCard) : min(biggest, max(withHead, viewport * minShare))
        let h = height.rounded(.down)
        return CGSize(width: min(widest, h * ratio), height: h)
    }

    /// The door's height around an artwork this tall.
    static func doorHeight(artwork: CGFloat, door: Door) -> CGFloat {
        max(door.minHeight, artwork + door.vertical)
    }

    /// Where a row under the card goes: right where it follows, unless the bar's edge would cut through it — then just
    /// behind the bar, so at rest nothing shows by halves.
    static func rowTop(following y: CGFloat, height: CGFloat, viewport: CGFloat) -> CGFloat {
        let cut = y + height > viewport - fadeAbove && y < viewport + fadeBelow
        return cut ? viewport + fadeBelow + 2 : y
    }

    // MARK: Side by side

    /// The label column's width on a landscape iPad.
    static let columnWidth: CGFloat = 380
    static let columnGap: CGFloat = 24
    static let sidePadding: CGFloat = 24

    /// The artwork's size beside its column: up to 80 % of the page's height (round 3: 72 %), inside the door's width.
    static func sideArtwork(aspect: CGFloat, page: CGSize) -> CGSize {
        let ratio = aspect > 0 ? aspect : 0.75
        let widest = max(1, page.width - 2 * sidePadding - columnGap - columnWidth - sideDoor.horizontal)
        let height = min(widest / ratio, max(300, page.height * maxShare)).rounded(.down)
        return CGSize(width: min(widest, height * ratio), height: height)
    }

    /// The door's width beside the column: around the paper, but never so narrow that the handle crowds it. Door and
    /// column sit together in the middle of the page (round 3: the door filled the left side, 924 pt around a sheet of
    /// A4 that was 480 wide).
    static let minSideDoor: CGFloat = 420
    static func sideDoorWidth(artwork: CGSize) -> CGFloat {
        max(minSideDoor, (artwork.width + sideDoor.horizontal).rounded(.up))
    }
}

// MARK: The stacked page

/// What a view is on the stacked page (`DetailColumn`).
enum DetailPart: Sendable {
    /// The print on its door: gets the size the numbers say.
    case door
    /// In 「最近刪除」: between the door and the card.
    case notice
    case card
    /// An invisible copy of the card's first lines: where they end decides what shows above the buttons on a small phone.
    case cardHead
    /// Under the card: the term, the tags.
    case extra
}

private struct DetailPartKey: LayoutValueKey {
    static let defaultValue: DetailPart = .extra
}

extension View {
    func detailPart(_ part: DetailPart) -> some View {
        layoutValue(key: DetailPartKey.self, value: part)
    }
}

/// The stacked 作品頁: the door as big as `DetailLayout.column` says for this page and this card, then the card, then the
/// rest, in the middle of the width it is given. A Layout, so the card's height and the artwork's size are settled in the
/// same pass.
struct DetailColumn: Layout {
    var aspect: CGFloat
    /// The height between the navigation bar and the buttons' bar.
    var viewport: CGFloat

    private struct Plan {
        var frames: [CGRect]
        var height: CGFloat
    }

    private func plan(width available: CGFloat, subviews: Subviews) -> Plan {
        var frames = [CGRect](repeating: .zero, count: subviews.count)
        let parts = subviews.map { $0[DetailPartKey.self] }
        func height(_ i: Int, _ width: CGFloat) -> CGFloat {
            subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height
        }
        func heights(_ width: CGFloat) -> DetailLayout.CardHeights {
            let card = parts.firstIndex(of: .card).map { height($0, width) } ?? 0
            let head = parts.firstIndex(of: .cardHead).map { height($0, width) } ?? card
            let extra = parts.indices.filter { parts[$0] == .notice }
                .reduce(CGFloat(0)) { $0 + height($1, width) + DetailLayout.extrasSpacing }
            return DetailLayout.CardHeights(head: head, card: card, extra: extra)
        }
        let column = DetailLayout.column(aspect: aspect, available: available, viewport: viewport, measure: heights)
        let width = column.width, x = (available - width) / 2
        var y = DetailLayout.topInset
        for i in parts.indices where parts[i] == .door {
            frames[i] = CGRect(x: x, y: y, width: width, height: column.door)
            y += column.door + DetailLayout.cardGap
        }
        for i in parts.indices where parts[i] == .notice {
            let h = height(i, width)
            frames[i] = CGRect(x: x, y: y, width: width, height: h)
            y += h + DetailLayout.extrasSpacing
        }
        let card = heights(width)
        for i in parts.indices where parts[i] == .card || parts[i] == .cardHead {
            frames[i] = CGRect(x: x, y: y, width: width, height: parts[i] == .card ? card.card : card.head)
        }
        y += card.card
        var gap = DetailLayout.extrasGap
        for i in parts.indices where parts[i] == .extra {
            let h = height(i, width)
            let top = DetailLayout.rowTop(following: y + gap, height: h, viewport: viewport)
            frames[i] = CGRect(x: x, y: top, width: width, height: h)
            y = top + h
            gap = DetailLayout.extrasSpacing
        }
        return Plan(frames: frames, height: y)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 370
        guard width > 0, width.isFinite else { return .zero }
        return CGSize(width: width, height: plan(width: width, subviews: subviews).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let plan = self.plan(width: bounds.width, subviews: subviews)
        for (i, view) in subviews.enumerated() {
            let f = plan.frames[i]
            view.place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: ProposedViewSize(f.size))
        }
    }
}
