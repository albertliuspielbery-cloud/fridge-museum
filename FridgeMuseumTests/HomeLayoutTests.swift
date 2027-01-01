import CoreGraphics
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// Round 4: a print's paper hugs its artwork (HomeLayout.swift).
struct PrintFitTests {
    private let width: CGFloat = 132

    @Test func anA4PageFillsTheColumn() {
        let a4 = PrintFit.artwork(aspect: 1 / 1.414, width: width)
        #expect(abs(a4.width - width) < 0.01)
        #expect(abs(a4.height - width * 1.414) < 0.01)
        #expect(a4.height < width * PrintFit.tallest)
    }

    @Test func longerPagesAreLimitedByTheHeightAndKeepTheirShape() {
        // A bookmark (1 : 4): the height stops, the paper gets narrower than the column.
        let strip = PrintFit.artwork(aspect: 0.25, width: width)
        #expect(abs(strip.height - width * PrintFit.tallest) < 0.01)
        #expect(abs(strip.width - strip.height * 0.25) < 0.01)
        #expect(strip.width < width / 2)
    }

    @Test func landscapesSquaresAndBannersFillTheWidth() {
        #expect(PrintFit.artwork(aspect: 1, width: width) == CGSize(width: width, height: width))
        let landscape = PrintFit.artwork(aspect: 1.414, width: width)
        #expect(abs(landscape.width - width) < 0.01 && abs(landscape.height - width / 1.414) < 0.01)
        let banner = PrintFit.artwork(aspect: 6, width: width)
        #expect(abs(banner.width - width) < 0.01 && abs(banner.height - width / 6) < 0.01)
    }

    @Test func aLimitOnlyEverShrinksAndKeepsTheShape() {
        for aspect: CGFloat in [0.1, 0.25, 0.5, 0.7072, 0.75, 1, 1.333, 1.414, 3, 10] {
            let free = PrintFit.artwork(aspect: aspect, width: width)
            for cap: CGFloat in [0, 20, 90, 145, 191, 400, .infinity] {
                let size = PrintFit.artwork(aspect: aspect, width: width, cap: cap)
                #expect(size.width <= width && size.height <= min(cap, width * PrintFit.tallest) + 0.001)
                #expect(size.height <= free.height + 0.001)
                #expect(abs(size.width - size.height * aspect) < 0.01)
            }
        }
    }

    @Test func nonsenseShapesFallBackToAPage() {
        for aspect: CGFloat in [0, -1, .nan, .infinity] {
            let size = PrintFit.artwork(aspect: aspect, width: width)
            #expect(abs(size.height - width / 0.75) < 0.01)
        }
        #expect(PrintFit.artwork(aspect: 0.7, width: 0) == .zero)
        #expect(PrintFit.artwork(aspect: 0.7, width: -14) == .zero)
    }

    @Test func aPrintBiggerThanItsThumbnailIsDecodedAtItsOwnSize() {
        // The small prints beside a big one, and everything on a 2× phone-sized print: the thumbnail is enough.
        #expect(PrintFit.pixels(for: CGSize(width: 141, height: 200), scale: 2) == 0)
        #expect(PrintFit.pixels(for: CGSize(width: 118, height: 168), scale: 2) == 0)
        // Two to a row on a 3× phone, a single work, an iPad.
        #expect(PrintFit.pixels(for: CGSize(width: 132, height: 187), scale: 3) == 600)
        #expect(PrintFit.pixels(for: CGSize(width: 199, height: 281), scale: 3) == 960)
        #expect(PrintFit.pixels(for: CGSize(width: 339, height: 480), scale: 2) == 960)
        // A few points more or less: the same picture.
        #expect(PrintFit.pixels(for: CGSize(width: 125, height: 176), scale: 3) == PrintFit.pixels(for: CGSize(width: 141, height: 199), scale: 3))
        // Never more than the rendered image has; nothing before the first layout.
        #expect(PrintFit.pixels(for: CGSize(width: 2000, height: 500), scale: 3) == 2400)
        #expect(PrintFit.pixels(for: .zero, scale: 3) == 0 && PrintFit.pixels(for: CGSize(width: 1, height: CGFloat.infinity), scale: 2) == 0)
    }

    @Test func aRowTakesTheFirstWishThatFits() {
        // Fits as it is: no limit.
        #expect(PrintFit.rowCap(natural: 260, fixed: 77, room: 300, wants: [(free: 10, least: 145)]) == nil)
        // A little too tall: the artwork gives.
        #expect(PrintFit.rowCap(natural: 264, fixed: 77, room: 260, wants: [(free: 10, least: 145)]) == 173)
        // Not at any size allowed: natural size (the counter cuts it; the page scrolls).
        #expect(PrintFit.rowCap(natural: 264, fixed: 77, room: 200, wants: [(free: 10, least: 145)]) == nil)
        // The more generous wish costs too much, the next one does not.
        #expect(PrintFit.rowCap(natural: 264, fixed: 77, room: 300,
                                wants: [(free: 90, least: 165), (free: 10, least: 145)]) == nil)
        #expect(PrintFit.rowCap(natural: 264, fixed: 77, room: 270,
                                wants: [(free: 90, least: 165), (free: 10, least: 145)]) == 183)
    }
}

/// The phone's main door, for real phones. Heights as the views have them at the default text size.
struct PhoneDoorPlanTests {
    /// A phone: the width of its door's content, and how much of the door shows above the counter with a title row, a
    /// freezer and (an empty fridge) the privacy line above it.
    struct Phone: CustomTestStringConvertible, Sendable {
        var name: String
        var size: CGSize
        var safeTop: CGFloat
        var safeBottom: CGFloat

        /// Screen − 2 × 16 (wall) − 10 (the fridge's side) − 16 − 40 (the door's margins).
        var content: CGFloat { size.width - 98 }
        var counter: CGFloat { size.height - safeBottom - 178 }
        var tight: Bool { counter - safeTop < 520 }
        func visible(empty: Bool = false) -> CGFloat {
            let gap: CGFloat = tight ? 10 : 12
            let header: CGFloat = 4 + 44 + (empty ? 8 + 15 : 0)
            return counter - safeTop - header - gap - (tight ? 84 : 100) - 7 - (tight ? 16 : 20)
        }
        var testDescription: String { name }
    }

    static let pro = Phone(name: "18 Pro", size: CGSize(width: 402, height: 874), safeTop: 62, safeBottom: 34)
    static let se = Phone(name: "SE", size: CGSize(width: 375, height: 667), safeTop: 20, safeBottom: 0)
    static let phones = [
        pro, se,
        Phone(name: "13 mini", size: CGSize(width: 375, height: 812), safeTop: 50, safeBottom: 34),
        Phone(name: "14", size: CGSize(width: 390, height: 844), safeTop: 47, safeBottom: 34),
        Phone(name: "16", size: CGSize(width: 393, height: 852), safeTop: 59, safeBottom: 34),
        Phone(name: "11", size: CGSize(width: 414, height: 896), safeTop: 48, safeBottom: 34),
        Phone(name: "18 Pro Max", size: CGSize(width: 440, height: 956), safeTop: 62, safeBottom: 34),
    ]
    static let a4: CGFloat = 1 / 1.414
    static let mats: CGFloat = 14
    /// The gap and a two-line placard.
    static let label: CGFloat = 12 + 51

    /// The views' heights: a work is its artwork (PrintFit) plus mats, gap and placard; the samples follow their photos.
    private static func heights(_ pieces: [DoorPiece], placards: [Int: CGFloat] = [:], tips: CGFloat = 49)
        -> (Int, CGFloat, CGFloat?) -> CGFloat {
        { i, width, offer in
            switch pieces[i] {
            case .note: 137
            case .title: 25
            case .work(let aspect):
                PrintFit.artwork(aspect: aspect, width: width - mats, cap: offer).height + mats + (placards[i] ?? label)
            case .headline: 41
            case .samples:
                min(max((offer ?? SampleStrip.usual + 113) - 113, SampleStrip.least), SampleStrip.tallest) + 113
            case .howTo: 64
            case .museum: 54
            case .tips: tips
            }
        }
    }

    private static func works(_ aspects: [CGFloat], note: Bool = false) -> [DoorPiece] {
        (note ? [.note] : []) + [.title] + aspects.map { .work(aspect: $0) } + [.museum, .tips]
    }

    private static let empty: [DoorPiece] = [.headline, .samples, .howTo, .tips]

    private static func plan(_ pieces: [DoorPiece], on phone: Phone, visible: CGFloat? = nil, columns: Int = 2,
                             placards: [Int: CGFloat] = [:], tips: CGFloat = 49) -> PhoneDoorPlan {
        PhoneDoorPlan.make(pieces, width: phone.content, visible: visible ?? phone.visible(empty: pieces == empty),
                           columns: columns, tight: phone.tight, measure: heights(pieces, placards: placards, tips: tips))
    }

    private static func artworkHeight(_ plan: PhoneDoorPlan, _ i: Int) -> CGFloat { plan.places[i].frame.height - mats - label }

    // MARK: The first row

    @Test func theProShowsTwoA4PagesAtFullWidth() {
        let plan = Self.plan(Self.works([Self.a4, Self.a4]), on: Self.pro)
        let width = (Self.pro.content - 12) / 2
        #expect(width == 146)
        #expect(abs(Self.artworkHeight(plan, 1) - 132 * 1.414) < 0.5)   // 132 × 187 (before: 99 × 140)
        #expect(plan.places[1].frame.width == width && plan.places[2].frame.minX == width + 12)
        // The row, and the way to the museum under it, end above the counter.
        let visible = Self.pro.visible()
        #expect(plan.places[1].frame.maxY < visible - 10)
        #expect(plan.places[3].frame.maxY < visible)
    }

    @Test func theSEShowsTheWholeFirstRow() {
        let plan = Self.plan(Self.works([Self.a4, Self.a4]), on: Self.se)
        #expect(plan.places[1].frame.maxY <= Self.se.visible() - PhoneDoorPlan.clearance + 0.5)
        #expect(Self.artworkHeight(plan, 1) >= 118 * PrintFit.shortest)
    }

    @Test(arguments: PhoneDoorPlanTests.phones)
    func theFirstRowEndsAboveTheCounterAndTheSecondPeeks(phone: Phone) {
        let shapes: [[CGFloat]] = [
            [Self.a4, Self.a4, Self.a4, Self.a4], [0.25, Self.a4, 1, 1], [1, 1, 1, 1, 1, 1], [0.1, 0.1, 0.1],
            [1.414, 1.414, 1.414, 1.414], [6, Self.a4, 6, 6],
        ]
        for aspects in shapes {
            let plan = Self.plan(Self.works(aspects), on: phone)
            let visible = phone.visible()
            let firstRow = plan.places[1...2].map(\.frame.maxY).max() ?? 0
            #expect(firstRow <= visible, "\(phone.name) \(aspects)")
            // The second row's paper shows at least 20 pt: there is more, scroll down.
            #expect(plan.places[3].frame.minY <= visible - PhoneDoorPlan.secondRowPeek + 1, "\(phone.name) \(aspects)")
            // A portrait page never drops under 1.1 × its column's width.
            let column = plan.places[1].frame.width - Self.mats
            if aspects[1] == Self.a4 { #expect(Self.artworkHeight(plan, 2) >= column * PrintFit.shortest - 1) }
        }
    }

    @Test(arguments: PhoneDoorPlanTests.phones)
    func placardsOfDifferentHeightsShareOneLimit(phone: Phone) {
        // The second placard takes three lines: both artworks get the same limit and the row still ends above the counter.
        let pieces = Self.works([Self.a4, Self.a4, Self.a4])
        let plan = Self.plan(pieces, on: phone, placards: [2: 12 + 51 + 34])
        #expect(plan.places[1].offer == plan.places[2].offer)
        #expect(plan.places[2].frame.maxY <= phone.visible())
    }

    @Test func aNoteAboveKeepsThePrintsTheirSize() {
        // 上一張還沒收進 on top: even the smallest row would not fit, so the prints stay as wide as their column.
        for phone in Self.phones {
            let plan = Self.plan(Self.works([Self.a4, Self.a4], note: true), on: phone)
            let free = Self.plan(Self.works([Self.a4, Self.a4], note: true), on: phone, visible: 5000)
            #expect(plan.places[2].frame.height == free.places[2].frame.height || plan.places[2].frame.maxY <= phone.visible())
        }
    }

    @Test func settlingClearsTheCountersEdge() {
        typealias Edge = PhoneDoorPlan.Edge
        // Nothing near the counter, enough of it above, or all of it behind: nobody moves.
        for top: CGFloat in [0, 268, 300, 340] {
            #expect(PhoneDoorPlan.settle([Edge(top: top, least: 32)], visible: 300) == 0)
        }
        // A 3 pt sliver of a placard goes behind the counter; so does a print's tape on its own.
        #expect(PhoneDoorPlan.settle([Edge(top: 297, least: 32)], visible: 300) == 5)
        #expect(PhoneDoorPlan.settle([Edge(top: 304, least: 14, overhang: 8)], visible: 300) == 6)
        // Two placards: far enough for both, without cutting the one that could be read.
        #expect(PhoneDoorPlan.settle([Edge(top: 297, least: 32), Edge(top: 240, least: 32)], visible: 300) == 5)
        #expect(PhoneDoorPlan.settle([Edge(top: 297, least: 32), Edge(top: 290, least: 32)], visible: 300) == 12)
        // Not by more than the limit.
        #expect(PhoneDoorPlan.settle([Edge(top: 250, least: 100)], visible: 300) == 0)
    }

    /// A taller or shorter note (one line more, larger text) never leaves a few points of the placards over the counter.
    @Test(arguments: PhoneDoorPlanTests.phones)
    func aNoteNeverLeavesASliverOfThePlacards(phone: Phone) {
        let visible = phone.visible()
        for aspects in [[Self.a4, Self.a4], [Self.a4], [1, 1, 1]] as [[CGFloat]] {
            let pieces = Self.works(aspects, note: true)
            for note in stride(from: CGFloat(90), through: 220, by: 1) {
                let measure = Self.heights(pieces)
                let plan = PhoneDoorPlan.make(pieces, width: phone.content, visible: visible, tight: phone.tight) { i, width, offer in
                    i == 0 ? note : measure(i, width, offer)
                }
                let shown = visible - (plan.places[2].frame.maxY - 51)
                #expect(shown <= 0 || shown >= PhoneDoorPlan.placardShows - 0.01, "\(phone.name) \(aspects) \(note) \(shown)")
                // The title goes along with the row.
                let gap = plan.places[2].frame.minY - plan.places[1].frame.maxY
                #expect(abs(gap - PhoneDoorPlan.spacing(.title, .work(aspect: 1), tight: phone.tight)) < 0.01)
            }
        }
    }

    @Test(arguments: PhoneDoorPlanTests.phones)
    func aSingleWorkIsTheBiggestPrint(phone: Phone) {
        for aspect in [Self.a4, 1, 1.414, 0.25, 6] {
            let plan = Self.plan(Self.works([aspect]), on: phone)
            let pair = Self.plan(Self.works([aspect, aspect]), on: phone)
            let frame = plan.places[1].frame
            #expect(frame.maxY <= phone.visible())
            #expect(abs(frame.midX - phone.content / 2) < 0.01)
            #expect(frame.width <= phone.content * 0.75 && frame.width >= pair.places[1].frame.width)
            #expect(Self.artworkHeight(plan, 1) >= Self.artworkHeight(pair, 1) - 1)
        }
    }

    // MARK: What follows

    @Test(arguments: PhoneDoorPlanTests.phones)
    func nothingShowsOnlyItsTopEdgeOverTheCounter(phone: Phone) {
        let doors = [Self.works([Self.a4]), Self.works([Self.a4, Self.a4]), Self.works([1, 1.414]), Self.works([1.414, 6]),
                     Self.works([Self.a4, 1, 1]), Self.works([6, 6], note: true), Self.empty]
        for pieces in doors {
            let plan = Self.plan(pieces, on: phone)
            let visible = phone.visible(empty: pieces == Self.empty)
            for (piece, place) in zip(pieces, plan.places) {
                guard let least = piece.leastShown(height: place.frame.height) else { continue }
                let shown = visible - place.frame.minY
                #expect(shown >= least || shown <= -piece.overhang, "\(phone.name) \(piece) \(shown)")
            }
        }
    }

    @Test(arguments: PhoneDoorPlanTests.phones)
    func openingTheTipsMovesNothingElse(phone: Phone) {
        for pieces in [Self.works([Self.a4]), Self.works([Self.a4, 1]), Self.works([1, 1, 1]), Self.empty] {
            let closed = Self.plan(pieces, on: phone)
            let open = Self.plan(pieces, on: phone, tips: 210)
            #expect(closed.places.dropLast() == open.places.dropLast())
            #expect(closed.places.last?.frame.minY == open.places.last?.frame.minY)
        }
    }

    @Test(arguments: PhoneDoorPlanTests.phones)
    func piecesNeverOverlapAndStayOnTheDoor(phone: Phone) {
        for columns in [1, 2, 4] {
            for pieces in [Self.works([0.1, 6, 1, Self.a4, 1.414, 0.7], note: true), Self.works([1]), Self.works([1, 0.2, 3]), Self.empty] {
                for visible in [nil, phone.visible(), 80, 2000] as [CGFloat?] {
                    let plan = PhoneDoorPlan.make(pieces, width: phone.content, visible: visible, columns: columns,
                                                  measure: Self.heights(pieces))
                    let frames = plan.places.map(\.frame)
                    for (i, a) in frames.enumerated() {
                        #expect(a.minX >= -0.01 && a.maxX <= phone.content + 0.01 && a.minY >= 0 && a.maxY <= plan.height + 0.01)
                        for b in frames[(i + 1)...] { #expect(!a.insetBy(dx: 0.5, dy: 0.5).intersects(b)) }
                    }
                    #expect(plan.height >= visible ?? 0)   // the fridge reaches the counter
                }
            }
        }
    }

    // MARK: The empty fridge

    @Test(arguments: PhoneDoorPlanTests.phones)
    func theSamplesAreWholeOnEveryPhone(phone: Phone) {
        let plan = Self.plan(Self.empty, on: phone)
        let visible = phone.visible(empty: true)
        #expect(plan.places[1].frame.maxY <= visible - 8)
        // Their photos are never smaller than the smallest strip, and use the room a big phone has.
        #expect(plan.places[1].frame.height >= SampleStrip.least + 113)
        if phone.size.height > 800 { #expect(plan.places[2].frame.maxY <= visible) }   // the how-to too
    }

    @Test func largeTextHasOneColumn() {
        let plan = Self.plan(Self.works([Self.a4, 1]), on: Self.pro, columns: 1)
        #expect(plan.places[1].frame.width == Self.pro.content)
        #expect(plan.places[2].frame.minY > plan.places[1].frame.maxY)
        // The print itself is not a full-width poster.
        #expect(Self.artworkHeight(plan, 1) * Self.a4 <= Self.pro.content * 0.75)
    }

    @Test func beforeTheCounterIsKnownEverythingHasItsOwnSize() {
        let pieces = Self.works([Self.a4, Self.a4])
        let plan = PhoneDoorPlan.make(pieces, width: 304, visible: nil, measure: Self.heights(pieces))
        #expect(plan.places[1].offer == nil)
        #expect(plan.places.last?.frame.maxY == plan.height)
    }
}

/// The iPad's wall of prints: as tall as the door has room for, between its limits.
struct PadWallPlanTests {
    private static let a4: CGFloat = 1 / 1.414
    private static let mats: CGFloat = 14
    private static let bigLabel: CGFloat = 16 + 70
    private static let smallLabel: CGFloat = 12 + 51

    /// The views' heights. `small`: the shapes of the small prints, in order.
    private static func heights(_ pieces: [WallPiece], small: [CGFloat] = [], placards: Bool = true)
        -> (Int, CGFloat, CGFloat?) -> CGFloat {
        let firstSmall = pieces.firstIndex(of: .small) ?? 0
        return { i, width, offer in
            let big = pieces[i].bigAspect
            let label = big != nil ? bigLabel : (placards ? smallLabel : 0)
            return PrintFit.artwork(aspect: big ?? small[i - firstSmall], width: width - mats, cap: offer).height + mats + label
        }
    }

    @Test func twoBigPrintsTakeTheHeightTheDoorHas() {
        // 13-inch upright: 842 pt of wall; the door leaves it about 600.
        let pieces: [WallPiece] = [.big(aspect: Self.a4), .big(aspect: 1.414)]
        let measure = Self.heights(pieces)
        let tall = PadWallPlan.make(pieces, width: 842, height: 600, tallest: 480, shortest: 220, measure: measure)
        #expect(tall.height == 480 + Self.mats + Self.bigLabel)
        #expect(tall.places[0].frame.width == 407 && tall.places[1].frame.minX == 435)
        // An 11-inch one has less: the prints get smaller instead of the fridge longer.
        let short = PadWallPlan.make(pieces, width: 644, height: 437, tallest: 480, shortest: 220, measure: measure)
        #expect(short.height <= 437)
        // No room at all: not below the limit (the page scrolls then).
        let none = PadWallPlan.make(pieces, width: 644, height: 0, tallest: 480, shortest: 220, measure: measure)
        #expect(none.height == 220 + Self.mats + Self.bigLabel)
    }

    /// A narrower print can make its placard a line taller. The wall still ends where it may, and placing it (from the
    /// height it asked for) gives every print the size it was measured with.
    @Test func placardsThatWrapDoNotChangeThePlan() {
        for aspects: [CGFloat] in [[Self.a4, Self.a4], [Self.a4, 1.414], [1, 0.3], [2, 2]] {
            let pieces = aspects.map { WallPiece.big(aspect: $0) }
            let measure: (Int, CGFloat, CGFloat?) -> CGFloat = { i, width, offer in
                WorkCellPlan.make(aspect: aspects[i], column: width, cap: offer, placardLeast: 200) { 16 + ($0 < 290 ? 88 : 68) }.height
            }
            for room in stride(from: CGFloat(200), through: 620, by: 7) {
                let sized = PadWallPlan.make(pieces, width: 842, height: room, tallest: 480, shortest: 220, measure: measure)
                #expect(sized.height <= max(room + 0.5, 220 + Self.mats + 16 + 88))
                let placed = PadWallPlan.make(pieces, width: 842, height: sized.height, tallest: 480, shortest: 220, measure: measure)
                #expect(abs(placed.height - sized.height) < 1, "\(aspects) \(room)")
            }
        }
    }

    @Test func theSlotIsTheNextSheetOfPaper() {
        func slot(beside aspect: CGFloat) -> (slot: CGRect, paper: CGSize) {
            let pieces: [WallPiece] = [.big(aspect: aspect), .slot]
            let plan = PadWallPlan.make(pieces, width: 842, height: 560, tallest: 480, shortest: 220,
                                        measure: Self.heights([.big(aspect: aspect)]))
            let art = PrintFit.artwork(aspect: aspect, width: 407 - Self.mats, cap: plan.places[0].offer)
            return (plan.places[1].frame, CGSize(width: art.width + Self.mats, height: art.height + Self.mats))
        }
        // As big as the paper beside it, in the middle of its own column.
        for aspect in [Self.a4, 1, 1.414] {
            let (frame, paper) = slot(beside: aspect)
            #expect(abs(frame.width - paper.width) < 6 && abs(frame.height - paper.height) < 0.01)
            #expect(abs(frame.midX - (435 + 407 / 2)) < 0.01)
        }
        // Beside a long strip it is a page, not another strip.
        #expect(slot(beside: 0.2).slot.width > 300)
        // Alone (landscape before anything is kept): the whole width.
        let alone = PadWallPlan.make([.slot], width: 664, height: 430, tallest: 380, shortest: 150) { _, _, _ in 0 }
        #expect(alone.places[0].frame.width == 664 && alone.places[0].frame.height == 380 + Self.mats)
    }

    @Test func theSmallPrintsEndWhereTheBigOneDoes() {
        let pieces: [WallPiece] = [.big(aspect: Self.a4), .small, .small, .small, .small]
        let plan = PadWallPlan.make(pieces, width: 842, height: 600, tallest: 480, shortest: 220,
                                    measure: Self.heights(pieces, small: [Self.a4, 1, Self.a4, Self.a4]))
        let hero = plan.places[0].frame
        #expect(plan.places[1...].allSatisfy { $0.frame.minX >= 435 && $0.frame.maxX <= 842.01 })
        #expect(abs(plan.places[3].frame.maxY - hero.maxY) < 2 && plan.places[3].frame.maxY <= hero.maxY + 0.01)
        #expect(plan.places[1].frame.minY == 0 && plan.places[2].frame.minX > plan.places[1].frame.maxX)
        // Two small ones: one row, no taller than the big print.
        let few: [WallPiece] = [.big(aspect: Self.a4), .small, .small]
        let two = PadWallPlan.make(few, width: 842, height: 600, tallest: 480, shortest: 220,
                                   measure: Self.heights(few, small: [Self.a4, Self.a4]))
        #expect(two.places[1].frame.maxY <= two.places[0].frame.maxY && two.places[1].frame.minY == two.places[2].frame.minY)
    }

    @Test func theMuseumDoorsGridSharesTheHeight() {
        let pieces = [WallPiece](repeating: .small, count: 6)
        let measure = Self.heights(pieces, small: [CGFloat](repeating: Self.a4, count: 6), placards: false)
        let grid = GridPlan.make(count: 6, columns: 3, width: 442, height: 369, gap: 16, rowGap: 24, shortest: 90, measure: measure)
        #expect(grid.height <= 369 && grid.height > 360)
        #expect(Set(grid.places.map(\.frame.minY)).count == 2)
        // A single row keeps its natural size; nothing is smaller than the limit.
        let row = GridPlan.make(count: 2, columns: 3, width: 442, height: 369, gap: 16, rowGap: 24, shortest: 90, measure: measure)
        #expect(row.height < 200)
        let low = GridPlan.make(count: 6, columns: 3, width: 442, height: 10, gap: 16, rowGap: 24, shortest: 90, measure: measure)
        #expect(low.height == 2 * (90 + Self.mats) + 24)
        #expect(GridPlan.make(count: 0, columns: 3, width: 442, height: 10, gap: 16, rowGap: 24, shortest: 90, measure: measure).height == 0)
    }
}

/// The switch on the counter: its words come first.
struct SwitchRowFitTests {
    @Test func theMarginsGiveFirstThenTheCat() {
        // A 402 pt phone with Chinese words (4 × 17 pt each): everything as drawn.
        let chinese = SwitchRowFit.make(width: 358, words: 136)
        #expect(chinese.margin == 16 && chinese.props)
        // Japanese (4 and 5 characters) on a 375 pt phone: less margin, the cat stays.
        let japanese = SwitchRowFit.make(width: 331, words: 153)
        #expect(japanese.props && SwitchRowFit.margins.contains(japanese.margin))
        // The largest text there: the switch alone, with its margins back.
        let largest = SwitchRowFit.make(width: 331, words: 184)
        #expect(largest.margin == 16 && !largest.props)
        // It always fits what it has, unless even the narrowest doesn't.
        for width in stride(from: CGFloat(270), through: 640, by: 7) {
            for words in stride(from: CGFloat(80), through: 260, by: 9) {
                let fit = SwitchRowFit.make(width: width, words: words)
                let used = words + SwitchRowFit.parts + 4 * fit.margin + (fit.props ? SwitchRowFit.props : 0)
                #expect(used <= width || (!fit.props && fit.margin == SwitchRowFit.margins.lowerBound))
            }
        }
        let unknown = SwitchRowFit.make(width: 0, words: 136)   // not measured yet
        #expect(unknown.margin == 16 && unknown.props)
    }
}

/// The iPad's doors: the works get the height the rest leaves, and the fridge ends at the counter.
struct PadDoorPlanTests {
    /// The note 118, the foot 57 (open: 210), the works anything between 300 and 620.
    private static func plan(_ pieces: [PadDoorPiece], height: CGFloat?, foot: CGFloat = 57, counted: CGFloat = PadDoorPlan.closedFoot) -> PadDoorPlan {
        PadDoorPlan.make(pieces, width: 800, height: height, gap: 26, foot: counted) { i, _, offer in
            switch pieces[i] {
            case .note: 118
            case .works: min(max(offer ?? 620, 300), 620)
            case .foot: foot
            }
        }
    }

    @Test func theWorksTakeWhatTheRestLeaves() {
        let plain = Self.plan([.works, .foot], height: 600)
        #expect(plain.height == 600 && plain.places[0].frame.height == 600 - 57 - 26)
        #expect(plain.places[1].frame.minY == plain.places[0].frame.maxY + 26)
        let note = Self.plan([.note, .works, .foot], height: 600)
        #expect(note.height == 600 && note.places[1].frame.height == 600 - 118 - 57 - 2 * 26)
        // More than they can use (620): the door has the rest. Less than they need (300): the door gets longer.
        #expect(Self.plan([.works, .foot], height: 900).height == 703)
        #expect(Self.plan([.works, .foot], height: 200).height == 383)
        // Before the counter is measured: everything at its own height.
        #expect(Self.plan([.works, .foot], height: nil).height == 703)
        #expect(Self.plan([], height: 100).height == 0)
    }

    @Test func openingTheTipsNeverChangesThePrints() {
        let closed = Self.plan([.works, .foot], height: 600)
        let open = Self.plan([.works, .foot], height: 600, foot: 210)
        #expect(open.places[0] == closed.places[0] && open.places[1].frame.minY == closed.places[1].frame.minY)
        #expect(open.height == closed.height + 210 - 57)
        // Placing: from the height the door got, with the foot as it is, the works get the same again.
        let placed = Self.plan([.works, .foot], height: open.height, foot: 210, counted: .infinity)
        #expect(placed == open)
    }

    @Test func smallerIPadsStepBackForTheWorks() {
        for landscape in [false, true] {
            let roomy = PadSizes.make(landscape: landscape, room: landscape ? 810 : 1154)   // 13-inch
            #expect(PadSizes.make(landscape: landscape, room: 0) == roomy)                  // not measured yet
            for room: CGFloat in landscape ? [612, 598, 522] : [988, 958, 910] {            // 11-inch, Air, mini
                let small = PadSizes.make(landscape: landscape, room: room)
                #expect(small.wordmark < roomy.wordmark && small.face < roomy.face && small.doorMargin < roomy.doorMargin)
                #expect(small.headerGap >= 12)   // the bow
            }
        }
    }
}

/// The home's page with real views: what is left down to the counter reaches the door, in one pass.
@MainActor
struct HomePageLayoutTests {
    private func height(_ view: some View) -> CGFloat {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 402, height: 5000)).height
    }

    private func page(room: CGFloat?, least: CGFloat, ideal: CGFloat, most: CGFloat) -> CGFloat {
        height(HomePageLayout(room: room, top: 8, gap: 26, floor: 24, bottom: 24) {
            Color.clear.frame(height: 66)
            Color.clear.frame(minHeight: least, idealHeight: ideal, maxHeight: most)
        })
    }

    @Test func theFridgeIsAsTallAsTheWayDownToTheCounter() {
        // 8 + 66 + 26 above it, 24 to the counter.
        #expect(HomePageLayout.fridge(room: 1154, above: 100, floor: 24) == 1030)
        #expect(HomePageLayout.fridge(room: nil, above: 100, floor: 24) == nil)
        #expect(HomePageLayout.fridge(room: 300, above: 100, floor: 24) == nil)   // no room to speak of
        #expect(page(room: 724, least: 200, ideal: 800, most: .infinity) == 724)  // shrinks: the page is as tall as the screen
        #expect(page(room: 1124, least: 200, ideal: 800, most: 850) == 1124)      // fills
        #expect(page(room: 424, least: 400, ideal: 800, most: .infinity) == 524)  // never cut: the page scrolls
        #expect(page(room: nil, least: 200, ideal: 800, most: .infinity) == 924)  // before the counter is measured
    }

    /// The phone's page with the real fridge: a sticky note (or none), works, and under them 到美術館 and 拍照小技巧.
    private struct Phone: View {
        /// Where a piece was placed, from the top of the page.
        @MainActor final class Seen { var tops: [String: CGFloat] = [:] }

        let room: CGFloat?
        var note: CGFloat = 0
        var works = 2
        var foot = false
        var seen = Seen()

        private func watched(_ name: String, _ view: some View) -> some View {
            view.onGeometryChange(for: CGFloat.self) { $0.frame(in: .named("page")).minY } action: { seen.tops[name] = $0 }
        }

        var body: some View {
            HomePageLayout(room: room, top: 4, gap: 12, side: 16, bottom: 24) {
                Color.clear.frame(height: 44)
                Fridge {
                    Color.clear.frame(height: 100)
                } main: {
                    PhoneDoorLayout(margins: EdgeInsets(top: 20, leading: 16, bottom: 24, trailing: 40)) {
                        if note > 0 { Color.clear.frame(height: note).doorPiece(.note) }
                        Color.clear.frame(height: 25).doorPiece(.title)
                        ForEach(0..<works, id: \.self) { i in
                            WorkCellLayout(aspect: 1 / 1.414, gap: 12) {
                                Color.clear
                                watched("placard \(i)", Color.clear.frame(height: 51))
                            }
                            .doorPiece(.work(aspect: 1 / 1.414))
                        }
                        if foot {
                            watched("museum", Color.clear.frame(height: 57)).doorPiece(.museum)
                            watched("tips", Color.clear.frame(height: 52)).doorPiece(.tips)
                        }
                    }
                }
            }
            .coordinateSpace(.named("page"))
        }
    }

    /// Through the real fridge down to PhoneDoorLayout: its door learns how much of it shows.
    @Test func thePhonesDoorGetsWhatIsLeft() {
        // Little on it: the door reaches the counter and its foot is behind it (24, and 24 under the page).
        #expect(abs(height(Phone(room: 600, works: 0)) - 648) < 1)
        // Two works fit at their natural size; with less room they shrink until their row ends 10 pt above the counter.
        let artwork: CGFloat = 132 * 1.414
        let natural: CGFloat = artwork + 120   // the title 25 and 18 under it; the mats 14, 12, the placard 51
        let above: CGFloat = 187               // 4, the title row 44, 12, the freezer 100, the seam 7, the door's 20
        for spare: CGFloat in [60, -15] {
            let room = above + natural + spare
            #expect(abs(height(Phone(room: room)) - room - 48) < 1)
        }
        // Before anything is measured: everything at its own height.
        let own = above + natural + 48
        #expect(abs(height(Phone(room: nil)) - own) < 1)
    }

    /// What the plan puts behind the counter is really placed there. (A VStack between the page and the door placed it
    /// with the height the door had come to, as if the screen were that much taller: the edge of 拍照小技巧 and of the
    /// placards showed over the counter again.)
    @Test func nothingIsPlacedOnTheEdgeOfTheCounter() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        for room in stride(from: CGFloat(540), through: 660, by: 12) {
            for note: CGFloat in [0, 118, 150] {
                let phone = Phone(room: room, note: note, foot: true)
                let window = UIWindow(windowScene: scene)
                window.rootViewController = UIHostingController(rootView: ScrollView { phone }.frame(width: 402))
                window.isHidden = false
                window.layoutIfNeeded()
                try await Task.sleep(for: .milliseconds(60))
                window.isHidden = true
                let tops = phone.seen.tops
                try #require(tops.count == 4)
                for (name, top) in tops {
                    // At least its first line shows, or nothing of it (the tips card's tape stands 15 pt over its top).
                    let least: CGFloat = name == "tips" ? 44 : name == "museum" ? 46 : 32
                    let shown = room - top
                    #expect(shown >= least - 0.5 || shown <= (name == "tips" ? -15 : 0) + 0.5, "\(room) \(note) \(name) \(shown)")
                }
            }
        }
    }
}

/// The phone's title row: magnets, the child's capsule, Settings — one row for every language and name.
@MainActor
struct TitleRowFitTests {
    /// The narrower the row: first smaller magnets, then no name, then smaller magnets again. It is always used in full.
    @Test func theMagnetsGiveFirstThenTheNameThenTheMagnetsAgain() {
        let sizes = TitleRowFit.sizes
        #expect(sizes == sizes.sorted(by: >) && sizes.contains(TitleRowFit.leastWithName) && sizes.count == 7)   // HomeTitleRow writes them out
        let magnets: CGFloat = 216, named: CGFloat = 90, avatar: CGFloat = 60
        var name = true
        for width in stride(from: CGFloat(400), through: 180, by: -1) {
            let row = TitleRowFit.make(width: width, magnets: magnets, named: named, avatar: avatar)
            #expect(row.magnets + TitleRowFit.gap + row.capsule == width)
            #expect(row.capsule == named || row.capsule == avatar)
            if row.capsule == named {
                #expect(name && row.magnets >= magnets * TitleRowFit.leastWithName)   // and it never comes back
            } else if name {
                name = false
                #expect(row.magnets >= magnets * TitleRowFit.leastWithName)           // the magnets grow once it is gone
            }
        }
        #expect(!name)
    }

    private func width(_ text: String, _ font: String, _ size: CGFloat) -> CGFloat {
        let font = UIFont(name: font, size: size) ?? .systemFont(ofSize: size)
        return (text as NSString).size(withAttributes: [.font: font]).width
    }

    /// The magnets' width at a size, from the fonts and MagnetLetters' own numbers.
    private func magnetsWidth(_ title: [String], size: CGFloat, scale: CGFloat) -> CGFloat {
        let cjk = title.count > 3
        let letters = title.map { piece in
            let text = width(piece, cjk ? "HiraMaruProN-W4" : "Huninn-Regular", (cjk ? 26 : 21) * size * scale)
            return cjk ? max(text, 40 * size) : text + 18 * size
        }
        return letters.reduce(0, +) + CGFloat(title.count - 1) * (cjk ? 4 : 6) * size
    }

    /// The size the magnets get in a row (nil: none fits), and whether the name stays.
    private func row(_ room: CGFloat, _ title: [String], _ name: String, scale: CGFloat = 1) -> (size: CGFloat?, name: Bool) {
        // The capsule: 5 · avatar 26 · (6 · name) · 6 · chevron · 10.
        let avatar: CGFloat = 5 + 26 + 6 + 13 + 10
        let named = avatar + 6 + width(name, "HiraginoSans-W6", 14 * scale)
        let plan = TitleRowFit.make(width: room, magnets: magnetsWidth(title, size: 1, scale: scale), named: named, avatar: avatar)
        return (TitleRowFit.sizes.first { magnetsWidth(title, size: $0, scale: scale) <= plan.magnets }, plan.capsule == named)
    }

    @Test func everyLanguageAndNameFitsTheNarrowestPhone() {
        let titles = [["冰", "箱", "美", "術", "館"], ["冷", "蔵", "庫", "美", "術", "館"], ["My", "Fridge", "Museum"]]
        let names = ["小明", "はると", "Mia", "Charlotte", "Alexander", "Maximiliana-Josephine", "未分類"]
        for screen: CGFloat in [375, 393, 402, 440] {
            let room = screen - 2 * 18 - 44 - 8
            for title in titles {
                for name in names {
                    for scale: CGFloat in [1, 1.76] {   // default and the largest accessibility size (largeTitle)
                        #expect(row(room, title, name, scale: scale).size != nil, "\(title) \(name) \(screen) × \(scale)")
                    }
                }
            }
        }
        // On a 6.3-inch phone the usual names stay.
        let room: CGFloat = 402 - 36 - 52
        #expect(row(room, titles[0], "小明").name && row(room, titles[2], "Mia").name)
    }

    /// The real row in a real width: one line, as wide as it is given.
    @Test func theRowStaysOnOneLine() {
        let child = Child(name: "Charlotte", birthday: nil, avatarColorHex: Palette.avatarHexes[0])
        let app = AppModel()
        for width: CGFloat in [287, 314, 352] {
            for children in [[], [child]] {
                let host = UIHostingController(rootView: HomeTitleRow(children: children).environment(app))
                let size = host.sizeThatFits(in: CGSize(width: width, height: 400))
                #expect(size.width <= width + 0.5 && size.height < 60)
            }
        }
    }

    /// TitleRowLayout counts on this: a Menu hands the width it is offered on to its label, which then leaves the name out.
    @Test func theCapsuleGoesWithoutTheNameWhenItIsOfferedLess() {
        let child = Child(name: "Charlotte", birthday: nil, avatarColorHex: Palette.avatarHexes[0])
        let host = UIHostingController(rootView: CaptureChildPicker(style: .home, children: [child]).environment(AppModel()))
        let named = host.sizeThatFits(in: CGSize(width: 300, height: 400)).width
        let avatar = host.sizeThatFits(in: CGSize(width: 70, height: 400)).width
        #expect(avatar < 70 && named > avatar + 20, "\(named) \(avatar)")
    }
}

/// 美術館「選取」's bar: everything gets the same width, and a longer label what it needs.
struct SharedRowLayoutTests {
    @Test func theLongLabelsGetWhatTheyNeed() {
        let own: [CGFloat] = [64, 51, 38, 38, 38, 64, 38]
        let se = SharedRowLayout.widths(own, in: 359)
        #expect(abs(se.reduce(0, +) - 359) < 0.01)
        #expect(zip(se, own).allSatisfy { $0 >= $1 - 0.01 })
        #expect(se[0] == 64 && se[2] == se[6] && se[2] > 38)
        #expect(SharedRowLayout.widths([20, 30, 40], in: 300) == [100, 100, 100])
        // Too long for the bar (large text), or nothing to fill: as they are, and the bar scrolls.
        #expect(SharedRowLayout.widths(own, in: 300) == own && SharedRowLayout.widths(own, in: nil) == own)
        #expect(SharedRowLayout.widths([], in: 300).isEmpty)
    }
}

/// One work: the paper hugs the artwork, and the placard under it is as wide as the paper.
struct WorkCellPlanTests {
    @Test func thePlacardIsAsWideAsThePrint() {
        #expect(WorkCellPlan.placardWidth(paper: 353, column: 407, least: 200) == 353)
        #expect(WorkCellPlan.placardWidth(paper: 120, column: 407, least: 200) == 200)   // room for a name
        #expect(WorkCellPlan.placardWidth(paper: 120, column: 180, least: 200) == 180)   // never wider than the column
        #expect(WorkCellPlan.placardWidth(paper: 146, column: 146, least: 122) == 146)   // a phone: paper = column
    }

    /// Placing starts from the height the cell got and must come to the plan that height was made from, also when the
    /// placard needs another line once it is narrower.
    @Test func placingFindsTheSamePlanAgain() {
        let words: (CGFloat) -> CGFloat = { width in 16 + (width < 210 ? 102 : width < 290 ? 85 : 68) }
        for least: CGFloat in [0, 122, 200] {
            for column: CGFloat in [146, 195, 268, 308, 407] {
                for aspect: CGFloat in [0.1, 0.25, 1 / 1.414, 1, 1.414, 6] {
                    for cap: CGFloat? in [nil, 0, 90, 150, 221, 357, 413, 480] {
                        let sized = WorkCellPlan.make(aspect: aspect, column: column, cap: cap, placardLeast: least, words: words)
                        let placed = WorkCellPlan.make(aspect: aspect, column: column, height: sized.height, placardLeast: least, words: words)
                        #expect(placed.height <= sized.height + 0.5, "\(column) \(aspect) \(cap ?? -1)")
                        #expect(placed.artwork.height >= sized.artwork.height - 0.5)   // never smaller than promised
                        #expect(placed.placard >= min(placed.artwork.width + 14, column) - 0.01 && placed.placard <= column)
                    }
                }
            }
        }
    }

    @Test func anOfferOfNothingAnswersEverythingButTheArtwork() {
        let plan = WorkCellPlan.make(aspect: 0.7, column: 407, cap: 0, placardLeast: 200) { _ in 16 + 68 }
        #expect(plan.height == 14 + 16 + 68 && plan.artwork == .zero)
    }
}

/// WorkCellLayout with real views.
@MainActor
struct WorkCellLayoutTests {
    private func height(aspect: CGFloat, width: CGFloat, offered: CGFloat) -> CGFloat {
        let cell = WorkCellLayout(aspect: aspect, gap: 12) {
            Color.clear
            Color.clear.frame(height: 51)
        }
        return UIHostingController(rootView: cell).sizeThatFits(in: CGSize(width: width, height: offered)).height
    }

    @Test func itsHeightIsTheArtworkPlusTheRest() {
        #expect(abs(height(aspect: 1, width: 146, offered: 5000) - (132 + 14 + 12 + 51)) < 1)
        // The offered height is the artwork's limit.
        #expect(abs(height(aspect: 1 / 1.414, width: 146, offered: 150) - (150 + 14 + 12 + 51)) < 1)
    }

    /// Phone: a narrower print's placard gets narrower only as far as its words stay on their lines.
    @Test func thePhonesPlacardNeverGetsTallerThanInTheWholeColumn() {
        func cell(offered: CGFloat) -> some View {
            WorkCellLayout(aspect: 1 / 1.414, gap: 12) {
                Color.clear
                Text(verbatim: "Mia · 5 yrs 10 mos").font(.system(size: 13)).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        func height(_ offered: CGFloat) -> CGFloat {
            UIHostingController(rootView: cell(offered: offered)).sizeThatFits(in: CGSize(width: 132, height: offered)).height
        }
        // Everything but the artwork is the same at every size of the artwork.
        let rest = height(0)
        for artwork: CGFloat in [60, 110, 140, 160] { #expect(abs(height(artwork) - artwork - rest) < 1) }
    }
}
