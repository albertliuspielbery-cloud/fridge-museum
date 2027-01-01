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
    private let card: CGFloat = 141

    /// Where the card ends and where its second line ends, from the navigation bar.
    private func ends(_ artwork: CGSize, width: CGFloat, head: CGFloat, card: CGFloat) -> (head: CGFloat, card: CGFloat) {
        let door = DetailLayout.doorHeight(artwork: artwork.height, door: DetailLayout.stackedDoor(available: width))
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
            let door = DetailLayout.stackedDoor(available: page.width)
            // As wide as the door lets it, and nothing of the door left over but its insets.
            #expect(art.width >= page.width - door.horizontal - 1.5)
            #expect(DetailLayout.doorHeight(artwork: art.height, door: door) <= art.height + door.vertical)
        }
        // A strip still hangs on a door.
        let strip = DetailLayout.stackedArtwork(aspect: 8, width: phone.width, viewport: phone.viewport, head: head, card: card)
        #expect(DetailLayout.doorHeight(artwork: strip.height, door: DetailLayout.stackedDoor(available: phone.width)) == 170)
    }

    @Test func anyShapeStaysInsideItsDoorAndItsShareOfThePage() {
        for page in [phone, small, (width: CGFloat(288), viewport: CGFloat(880)), (width: CGFloat(760), viewport: CGFloat(1212))] {
            for aspect in aspects {
                for (head, card) in [(head, card), (CGFloat(270), CGFloat(520))] {   // the usual type, AX5
                    let art = DetailLayout.stackedArtwork(aspect: aspect, width: page.width, viewport: page.viewport, head: head, card: card)
                    #expect(art.width > 0 && art.height > 0)
                    #expect(art.width <= page.width - DetailLayout.stackedDoor(available: page.width).horizontal)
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
            #expect(art.height >= biggest * DetailLayout.leastWholeCardShare - 1)
        }
    }

    /// The stacked page for a card: where its second line ends, where the words' box starts (12 pt further down) and ends.
    private func page(aspect: CGFloat, width: CGFloat, viewport: CGFloat, head: CGFloat, box: CGFloat)
        -> (artwork: CGFloat, head: CGFloat, boxTop: CGFloat, boxEnd: CGFloat) {
        let c = DetailLayout.column(aspect: aspect, available: width, viewport: viewport) { _ in
            DetailLayout.CardHeights(head: head, card: head + 12 + box + 14)
        }
        let top = DetailLayout.topInset + c.door + DetailLayout.cardGap
        return (c.artwork.height, top + head, top + head + 12, top + head + 12 + box)
    }

    @Test func theButtonsNeverCutTheFirstLineOfTheWords() {
        // iPhone SE, 375 × 812, 18 Pro, 440 pt: names of one to three lines, boxes of one to seven lines.
        for (width, viewport) in [(CGFloat(343), CGFloat(523)), (343, 604), (370, 654), (408, 736)] {
            for aspect: CGFloat in [0.5, 0.7071, 0.8, 1, 1.4142] {
                for head: CGFloat in [65, 83, 111, 138] {
                    for lines in 1...7 {
                        let p = page(aspect: aspect, width: width, viewport: viewport, head: head, box: max(50, 16 + 22 * CGFloat(lines)))
                        let whole = p.boxEnd + 14 <= viewport
                        let hidden = p.boxTop >= viewport + 7
                        // Else at least the first line and the buttons beside it are clear of the bar.
                        #expect(whole || hidden || p.boxTop + 42 <= viewport - DetailLayout.fadeAbove,
                                "\(width)×\(viewport) aspect \(aspect) head \(head) lines \(lines)")
                        #expect(p.head <= viewport - DetailLayout.headClearance)
                    }
                }
            }
        }
    }

    @Test func aLittleRoomLeftGoesToTheDoor() {
        // 375 × 812, a name of two lines and four lines of words: 12 pt are left under the biggest drawing.
        let p = page(aspect: a4, width: 343, viewport: 604, head: 111, box: 104)
        #expect(p.artwork >= 394)
        #expect(p.head > 604 - DetailLayout.headClearance - 1 && p.head <= 604 - DetailLayout.headClearance)
        // The same card under a square drawing shows whole: the door just hugs the paper.
        let square = DetailLayout.column(aspect: 1, available: 343, viewport: 604) { _ in DetailLayout.CardHeights(head: 65, card: 141) }
        #expect(square.door == DetailLayout.doorHeight(artwork: square.artwork.height, door: DetailLayout.stackedDoor(available: 343)))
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
            for aspect in aspects {
                let a = DetailLayout.sideArtwork(aspect: aspect, page: page)
                #expect(a.height <= max(300, page.height * 0.8))
                // The door hugs the paper (56 pt on the right keep it off the handle) and the two columns fit the page.
                let door = DetailLayout.sideDoorWidth(artwork: a)
                #expect(a.width + DetailLayout.sideDoor.horizontal <= door)
                #expect(door == DetailLayout.minSideDoor || door < a.width + DetailLayout.sideDoor.horizontal + 1)
                #expect(door + DetailLayout.columnGap + DetailLayout.columnWidth + 2 * DetailLayout.sidePadding <= page.width + 1)
            }
        }
        // Upright, a phone, a window too narrow for both columns: stacked.
        #expect(!DetailLayout.isSideBySide(CGSize(width: 1032, height: 1282)))
        #expect(!DetailLayout.isSideBySide(CGSize(width: 744, height: 1039)))
        #expect(!DetailLayout.isSideBySide(CGSize(width: 750, height: 650)))
        #expect(!DetailLayout.isSideBySide(CGSize(width: 678, height: 600)))
        #expect(!DetailLayout.isSideBySide(CGSize(width: 402, height: 720)))
        #expect(!DetailLayout.isSideBySide(.zero))
    }

    /// The column for a page, with a card of a fixed height.
    private func column(_ aspect: CGFloat, page: CGSize, card: CGFloat? = nil) -> DetailLayout.Column {
        DetailLayout.column(aspect: aspect, available: page.width - 32, viewport: page.height - 70) { _ in
            DetailLayout.CardHeights(head: head, card: card ?? self.card)
        }
    }

    @Test func anUprightIPadsDoorHugsTheArtwork() {
        let big = CGSize(width: 1032, height: 1282), mini = CGSize(width: 744, height: 1039)
        // A sheet of A4: much wider than the old right-hand column left it (474 and 186 pt), its door just around it.
        for (page, old) in [(big, CGFloat(474)), (mini, CGFloat(186))] {
            let c = column(a4, page: page)
            #expect(c.artwork.width > old * 1.4)
            #expect(c.width < c.artwork.width + DetailLayout.stackedDoor(available: page.width - 32).horizontal + 1)
        }
        // A landscape drawing gets the page's width.
        #expect(column(1.4142, page: big).width >= 999)
        #expect(column(1.4142, page: big).artwork.width > 900)
        // A long strip: a door as wide as the buttons' row, not wider.
        #expect(column(0.25, page: big).width == DetailLayout.minColumn)
        for page in [big, mini, CGSize(width: 678, height: 958), CGSize(width: 1400, height: 1500)] {
            for aspect in aspects {
                let c = column(aspect, page: page), door = DetailLayout.stackedDoor(available: page.width - 32)
                #expect(c.width <= min(page.width - 32, DetailLayout.maxColumn) && c.width >= min(page.width - 32, DetailLayout.minColumn))
                #expect(c.artwork.width + door.horizontal <= c.width + 0.01)
                // The whole card above the buttons (there is always room for it on an iPad).
                let end = DetailLayout.topInset + DetailLayout.doorHeight(artwork: c.artwork.height, door: door) + DetailLayout.cardGap + card
                #expect(end <= page.height - 70)
            }
        }
    }

    @Test func aPhonesColumnIsItsWholeWidth() {
        for (width, height) in [(CGFloat(402), CGFloat(724)), (375, 593), (440, 806), (320, 958)] {
            for aspect in aspects {
                #expect(column(aspect, page: CGSize(width: width, height: height)).width == width - 32)
            }
        }
    }

    @Test func aNarrowerColumnAsksForTheCardAgain() {
        // Long words take more lines in a narrower card: the strip's column measures it at its own width.
        var asked: [CGFloat] = []
        let c = DetailLayout.column(aspect: 0.25, available: 1000, viewport: 1212) { width in
            asked.append(width)
            return DetailLayout.CardHeights(head: 65, card: width < 800 ? 220 : 138)
        }
        #expect(asked == [1000, 560])
        #expect(DetailLayout.topInset + c.artwork.height + 84 + DetailLayout.cardGap + 220 + DetailLayout.cardClearance <= 1212)
        asked = []
        _ = DetailLayout.column(aspect: 0.7071, available: 370, viewport: 654) { width in
            asked.append(width)
            return DetailLayout.CardHeights(head: 65, card: 138)
        }
        #expect(asked == [370])
    }

    @Test func quotesAreAddedOnce() {
        func quoted(_ words: String, cjk: Bool) -> String {
            let marks = ChildWords.quoteMarks(around: words, cjk: cjk)
            return marks.open + words + marks.close
        }
        #expect(quoted("大家一起玩氣球！", cjk: true) == "「大家一起玩氣球！」")
        #expect(quoted("「大家一起玩氣球！」", cjk: true) == "「大家一起玩氣球！」")
        #expect(quoted("We played with balloons!", cjk: false) == "“We played with balloons!”")
        #expect(quoted("“Balloons!”", cjk: false) == "“Balloons!”")
        #expect(quoted("他說「氣球」很大", cjk: true) == "「他說「氣球」很大」")
    }
}
