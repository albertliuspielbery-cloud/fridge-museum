import CoreGraphics
import Testing
@testable import FridgeMuseum

/// UI round 4 (B3): 作品頁 draws the artwork as big as the page lets it, with its card still above the buttons
/// (DetailLayout.swift).
@MainActor
struct DetailLayoutTests {
    private let a4: CGFloat = 0.7071
    private let aspects: [CGFloat] = [0.1, 0.25, 0.5, 0.7071, 0.9, 1, 1.4142, 2.5, 5, 10]
    /// Between the navigation bar and the buttons' bar: iPhone 18 Pro (402 × 874), iPhone SE (375 × 667).
    private let phone = (width: CGFloat(370), viewport: CGFloat(654))
    private let small = (width: CGFloat(343), viewport: CGFloat(523))
    /// The card: title and second line; with one line of the child's words.
    private let head: CGFloat = 65
    private let card: CGFloat = 138

    /// Where the card ends and where its second line ends, from the navigation bar.
    private func ends(_ artwork: CGSize, width: CGFloat, head: CGFloat, card: CGFloat) -> (head: CGFloat, card: CGFloat) {
        let door = DetailLayout.doorHeight(artwork: artwork.height, door: DetailLayout.stackedDoor(width: width))
        let top = DetailLayout.topInset + door + DetailLayout.cardGap
        return (top + head, top + card)
    }

    @Test func anUprightDrawingAndItsWholeCardFitAnIPhone() {
        // One, two and three lines from the child.
        for words: CGFloat in [0, 21, 42] {
            let art = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head, card: card + words)
            let end = ends(art, width: phone.width, head: head, card: card + words).card
            #expect(end + DetailLayout.cardClearance <= phone.viewport)
            #expect(art.height >= 360 && art.width >= 255)
        }
        let art = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head, card: card)
        #expect(art.height >= 410 && art.width >= 290)
    }

    @Test func aSmallPhoneShowsTheTitleAndTheSecondLine() {
        let art = DetailLayout.stackedArtwork(aspect: a4, width: small.width, viewport: small.viewport, head: head, card: card + 21)
        let end = ends(art, width: small.width, head: head, card: card + 21)
        #expect(end.head + DetailLayout.headClearance <= small.viewport)
        #expect(end.card > small.viewport)      // the words wait under the fold…
        #expect(art.height >= 340)              // …because the drawing would have been under 80 % of its size
    }

    @Test func aWideDrawingGetsALowDoor() {
        for page in [phone, small] {
            let art = DetailLayout.stackedArtwork(aspect: 1.4142, width: page.width, viewport: page.viewport, head: head, card: card)
            let door = DetailLayout.stackedDoor(width: page.width)
            // As wide as the door lets it, and nothing of the door left over but its insets.
            #expect(art.width >= page.width - door.horizontal - 1.5)
            #expect(DetailLayout.doorHeight(artwork: art.height, door: door) <= art.height + door.vertical)
        }
        // A strip still hangs on a door.
        let strip = DetailLayout.stackedArtwork(aspect: 8, width: phone.width, viewport: phone.viewport, head: head, card: card)
        #expect(DetailLayout.doorHeight(artwork: strip.height, door: DetailLayout.stackedDoor(width: phone.width)) == 170)
    }

    @Test func anyShapeStaysInsideItsDoorAndItsShareOfThePage() {
        for page in [phone, small, (width: CGFloat(288), viewport: CGFloat(880)), (width: CGFloat(760), viewport: CGFloat(1212))] {
            for aspect in aspects {
                for (head, card) in [(head, card), (CGFloat(270), CGFloat(520))] {   // the usual type, AX5
                    let art = DetailLayout.stackedArtwork(aspect: aspect, width: page.width, viewport: page.viewport, head: head, card: card)
                    #expect(art.width > 0 && art.height > 0)
                    #expect(art.width <= page.width - DetailLayout.stackedDoor(width: page.width).horizontal)
                    #expect(art.height <= page.viewport * DetailLayout.maxShare)
                    #expect(abs(art.width - art.height * aspect) <= max(1, aspect))
                }
            }
        }
        // Not known yet (0): a sheet of paper.
        #expect(DetailLayout.stackedArtwork(aspect: 0, width: 370, viewport: 654, head: head, card: card).width > 200)
    }

    @Test func accessibilityTypeLeavesTheArtworkItsShare() {
        for page in [phone, small] {
            let art = DetailLayout.stackedArtwork(aspect: a4, width: page.width, viewport: page.viewport, head: 300, card: 600)
            #expect(art.height >= (page.viewport * DetailLayout.minShare).rounded(.down))
        }
    }

    @Test func longerWordsNeverMakeTheDrawingTiny() {
        let biggest = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head, card: head).height
        for lines in 0..<20 {
            let art = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head,
                                                  card: card + CGFloat(lines) * 21)
            #expect(art.height >= biggest * DetailLayout.wholeCardShare - 1)
        }
    }

    @Test func aNoticeAboveTheCardTakesItsRoomFromTheDrawing() {
        let plain = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head, card: card)
        let trashed = DetailLayout.stackedArtwork(aspect: a4, width: phone.width, viewport: phone.viewport, head: head, card: card, extra: 70)
        #expect(trashed.height < plain.height)
        #expect(ends(trashed, width: phone.width, head: head, card: card).card + 70 <= phone.viewport)
    }

    @Test func noRowIsCutByTheButtonsBar() {
        let v: CGFloat = 654
        // Clear above, clear below: where it follows.
        #expect(DetailLayout.rowTop(following: 560, height: 18, viewport: v) == 560)
        #expect(DetailLayout.rowTop(following: 700, height: 36, viewport: v) == 700)
        // Across the edge: behind the bar.
        for y: CGFloat in [620, 636, 650, 660] {
            let top = DetailLayout.rowTop(following: y, height: 36, viewport: v)
            #expect(top == y || top >= v + DetailLayout.fadeBelow)
            #expect(top + 36 <= v - DetailLayout.fadeAbove || top >= v + DetailLayout.fadeBelow)
        }
        // Right after a card that ends just above the bar, the next row is behind it.
        #expect(DetailLayout.rowTop(following: v - DetailLayout.cardClearance + DetailLayout.extrasGap, height: 18, viewport: v)
                >= v + DetailLayout.fadeBelow)
    }

    @Test func iPadsStackWhenUprightAndSitSideBySideInLandscape() {
        // 13-inch, 11-inch, mini in landscape (below the bars).
        for page in [CGSize(width: 1376, height: 958), CGSize(width: 1194, height: 760), CGSize(width: 1133, height: 650)] {
            #expect(DetailLayout.isSideBySide(page))
            let art = DetailLayout.sideArtwork(aspect: a4, page: page)
            #expect(art.height == (page.height * 0.8).rounded(.down))
            // Clear of the handle: the paper ends 56 pt from the door's side panel.
            let door = page.width - 2 * DetailLayout.sidePadding - DetailLayout.columnGap - DetailLayout.columnWidth
            for aspect in aspects {
                let a = DetailLayout.sideArtwork(aspect: aspect, page: page)
                #expect(a.width + 2 * DetailLayout.sideDoor.mat <= door - DetailLayout.sideDoor.leading - DetailLayout.sideDoor.trailing + 0.01)
                #expect(a.height <= max(300, page.height * 0.8))
            }
        }
        // Upright, half of a Split View, a phone: stacked — and a sheet of A4 gets wider than the old column left it.
        for (page, old) in [(CGSize(width: 1032, height: 1282), CGFloat(474)), (CGSize(width: 744, height: 1039), CGFloat(186))] {
            #expect(!DetailLayout.isSideBySide(page))
            let width = min(page.width - 32, 760)
            let art = DetailLayout.stackedArtwork(aspect: a4, width: width, viewport: page.height - 70, head: head, card: card)
            #expect(art.width > old * 1.3)
        }
        #expect(!DetailLayout.isSideBySide(CGSize(width: 678, height: 600)))
        #expect(!DetailLayout.isSideBySide(CGSize(width: 402, height: 720)))
        #expect(!DetailLayout.isSideBySide(.zero))
    }

    @Test func quotesAreAddedOnce() {
        #expect(ChildWords.quoted("大家一起玩氣球！", cjk: true) == "「大家一起玩氣球！」")
        #expect(ChildWords.quoted("「大家一起玩氣球！」", cjk: true) == "「大家一起玩氣球！」")
        #expect(ChildWords.quoted("We played with balloons!", cjk: false) == "“We played with balloons!”")
        #expect(ChildWords.quoted("“Balloons!”", cjk: false) == "“Balloons!”")
        #expect(ChildWords.quoted("他說「氣球」很大", cjk: true) == "「他說「氣球」很大」")
    }
}
