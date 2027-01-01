import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// UI round 4: the reviewer's small fixes.
@MainActor
struct UIRound4Tests {
    // MARK: Faded row ends (MuseumView's FadingHScroll)

    @Test func rowEndsOnlyChangeWhenAFadeTurnsOnOrOff() {
        func ends(_ offset: CGFloat) -> HScrollEnds { HScrollEnds(offset: offset, width: 400, contentWidth: 700) }
        #expect(!ends(0).scrolled && !ends(0).atEnd)
        // The whole middle of the scroll is one value, so nothing is written while it moves.
        #expect(Set([20, 90, 151, 250, 298].map { ends($0).scrolled }) == [true])
        #expect(ends(20) == ends(298))
        #expect(ends(300).scrolled && ends(300).atEnd)
        // Rubber-banding past either end.
        #expect(!ends(-40).scrolled && !ends(-40).atEnd)
        #expect(ends(340).atEnd)
        // A row that fits has nothing hidden.
        let fits = HScrollEnds(offset: 0, width: 400, contentWidth: 380)
        #expect(!fits.scrolled && fits.atEnd)
    }

    // MARK: The wall behind the banner (RootView)

    @Test func theBannersScrimNeverHasANegativeHeight() {
        for bottom in [-400, -36, -20, 0, 1, 130] as [CGFloat] {
            let e = ToastScrim.extent(bannerBottom: bottom)
            #expect(e.height >= 0)
            #expect(e.solid >= 0 && e.solid <= 1)
        }
        let usual = ToastScrim.extent(bannerBottom: 144)
        #expect(usual.height == 180)
        #expect(usual.solid == 0.8)
    }

    // MARK: Editor stage pills

    @Test func stagePillsTakeTapsOver44PointsAndStayClearOfTheArtwork() {
        #expect(EditView.stagePillHeight + 2 * EditView.stagePillTapSlop >= 44)
        // The taps reach less far than the artwork, and the margin stays positive (the pill keeps its place).
        #expect(EditView.stagePillMargin >= EditView.stagePillTapSlop)
        let reach = EditView.stagePillMargin + EditView.stagePillHeight + EditView.stagePillTapSlop
        #expect(reach < EditView.stageTopInset)
        #expect(reach < EditView.stageBottomInset(canPickParts: true))
    }

    // MARK: 看範例 photos

    @Test func samplePhotosLoadInTheBackgroundOnce() async {
        let photos = SamplePhotos()
        #expect(!photos.isSettled)
        #expect(photos.image(.flat) == nil && !photos.isMissing(.flat))
        await photos.load(.flat)
        #expect(!photos.isSettled)
        await photos.load(.craft)
        #expect(photos.isSettled)
        for kind in ArtworkKind.allCases {
            let size = photos.image(kind)?.size ?? .zero
            #expect(max(size.width, size.height) > 100 && max(size.width, size.height) <= 480)
        }
        let first = photos.image(.flat)
        await photos.load(.flat)
        #expect(photos.image(.flat) === first)
    }

    // MARK: The other languages

    /// The tests run in English, and Japanese takes the same branches: there ClauseText lays out exactly like the Text it
    /// replaced, whatever the width.
    @Test(.enabled(if: !AppLanguage.isChinese)) func otherLanguagesKeepTheirLayout() {
        func size(_ view: some View, _ width: CGFloat) -> CGSize {
            UIHostingController(rootView: view.font(.fmFootnote()).fixedSize(horizontal: false, vertical: true))
                .sizeThatFits(in: CGSize(width: width, height: 4000))
        }
        func same(_ a: CGSize, _ b: CGSize) -> Bool { abs(a.width - b.width) < 0.5 && abs(a.height - b.height) < 0.5 }
        let key = "作品只存在這支手機裡。存到照片，手機換了也不怕。"
        let texts = ["Couldn’t open this photo. Try another one, or take a new one.",
                     "この写真を開けませんでした。「写真に保存」からもう一度お試しください。"]
        for width in stride(from: 120 as CGFloat, through: 700, by: 20) {
            #expect(same(size(ClauseText(key: key), width), size(Text(LocalizedStringKey(key)), width)), "\(width)")
            for text in texts {
                #expect(same(size(ClauseText(text, japanese: .wraps), width), size(Text(verbatim: text), width)),
                        "\(width): \(text)")
            }
        }
    }

    // MARK: Choices of line breaks (ClauseText, the paywall)

    /// The first choice whose lines all fit is drawn, wherever it stands in the list; when none fits, the text wraps.
    @Test func theFirstChoiceThatFitsIsDrawn() {
        let text = "一二三，四五六七，八九十"   // 12 characters, 20 pt each
        let view = ViewThatFits(in: .horizontal) {
            Text(verbatim: text).lineLimit(1)
            Text.choices(["一二三，四五六七，\n八九十", "一二三，\n四五六七，\n八九十"]).fixedSize()   // 9 and 5 wide
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        }
        .font(.custom("ChironGoRoundTC-Regular", fixedSize: 20))
        func size(_ width: CGFloat) -> CGSize {
            UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 4000))
        }
        let line = size(400).height
        #expect(abs(size(400).width - 240) < 1)
        #expect(abs(size(200).width - 180) < 1)
        #expect(abs(size(200).height - 2 * line) < 2)
        #expect(abs(size(120).width - 100) < 1)
        #expect(abs(size(120).height - 3 * line) < 2)
        #expect(size(70).width <= 70)
        #expect(size(70).height > 3 * line + 2)
    }

    @Test func thereIsRoomForEveryWayToBreakAText() {
        // Three pauses inside: seven ways. The paywall adds at most three (its sentences).
        #expect(CJKType.clauseBreaks("一二三，四五六，七八九，十", chinese: true).count + 3 <= Text.choiceLimit)
    }

    // MARK: Back button

    @Test func theBackMenuNamesThePages() {
        #expect(BackButtonTint.Controller.title("美術館") == "美術館")
        // The home has no title: the app's name.
        let app = String(localized: "冰箱美術館")
        #expect(!app.isEmpty)
        #expect(BackButtonTint.Controller.title(nil) == app)
        #expect(BackButtonTint.Controller.title("  ") == app)
    }

    /// The title is there for the menu and VoiceOver, but not on the item itself: iPad would draw it.
    @Test func thePageTitleStaysOffTheBar() throws {
        guard #available(iOS 26, *) else { return }
        let page = UIViewController()
        page.title = "美術館"
        let navigation = UINavigationController(rootViewController: page)
        let controller = BackButtonTint.Controller()
        page.addChild(controller)
        controller.didMove(toParent: page)
        let item = page.navigationItem
        let back = try #require(item.backBarButtonItem)
        #expect((back.title ?? "").isEmpty)
        #expect(back.accessibilityLabel == "美術館")
        #expect(item.backButtonTitle == "美術館")
        #expect(item.backButtonDisplayMode == .minimal)
        // Renamed later: the same item, the new name.
        page.title = "我的美術館"
        controller.apply()
        #expect(item.backBarButtonItem === back)
        #expect(item.backButtonTitle == "我的美術館" && back.accessibilityLabel == "我的美術館")
        #expect(navigation.viewControllers == [page])
    }
}
