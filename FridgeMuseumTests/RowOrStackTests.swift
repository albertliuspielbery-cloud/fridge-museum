import SwiftUI
import Testing
@testable import FridgeMuseum

/// The Layouts that stand in for a ViewThatFits with a ForEach in it (UI round 4; why: RowOrStack.swift): the museum's
/// children and filters on iPad, the craft panel's swatches, the editor's sliders.
@MainActor
struct RowOrStackTests {
    private func size(_ view: some View, width: CGFloat) -> CGSize {
        UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: width, height: 2000))
    }

    @Test func bothInOneRowWhenTheyFitElseStacked() {
        let pair = RowOrStack(gap: 12, stackGap: 6) {
            Color.red.frame(width: 100, height: 20)
            Color.blue.frame(width: 150, height: 30)
        }
        #expect(size(pair, width: 300).height == 30)
        #expect(size(pair, width: 262).height == 30)   // 100 + 12 + 150
        #expect(size(pair, width: 250).height == 56)   // 20 + 6 + 30
        #expect(RowOrStack.fitsOneRow(width: 262, first: 100, second: 150, gap: 12))
        #expect(!RowOrStack.fitsOneRow(width: 261, first: 100, second: 150, gap: 12))
    }

    @Test func aFlexibleSecondTakesTheRestOfTheRow() {
        // The iPad museum: the chips scroll in what the children leave, as long as that is enough of it.
        let header = RowOrStack(gap: 1, stackGap: -4, secondNeeds: 420, stackedInset: 26) {
            Color.red.frame(width: 500, height: 52)
            Color.green.frame(maxWidth: 1, maxHeight: 26)
            Color.blue.frame(maxWidth: .infinity).frame(height: 52)
        }
        #expect(size(header, width: 1032) == CGSize(width: 1032, height: 52))
        #expect(size(header, width: 921).height == 52)
        #expect(size(header, width: 900).height == 100)
    }

    @Test func aViewCanBeCentredOnTheOther() {
        // 背景 is level with the swatches' circles (36 pt), not with circle and name together.
        let row = RowOrStack(gap: 12, stackGap: 6, firstCentre: 18) {
            Color.red.frame(width: 40, height: 20)
            Color.blue.frame(width: 200, height: 54)
        }
        #expect(size(row, width: 300).height == 54)
        #expect(size(row, width: 240).height == 80)
    }

    @Test func slidersSitBetweenNameAndValueOrUnderTheName() {
        func rows(_ names: [String]) -> SliderRows {
            SliderRows(rows: names.map { SliderRow(id: $0, title: $0, value: .constant(0.5)) })
        }
        // Three rows of 44 pt, so 調整 needs no scrolling on an iPhone.
        #expect(size(rows(["紙張變白", "保護淡色", "色彩鮮豔"]), width: 322).height == 132)
        // A name that leaves the sliders too little room puts every name above its slider.
        let stacked = size(rows(["Whiten", "Keep the very lightest of the colors", "Vivid"]), width: 322).height
        #expect(stacked > 132 && stacked < 220)
        #expect(EditLayout.slidersSitInline(width: 322, names: 70, values: 56))
        #expect(!EditLayout.slidersSitInline(width: 295, names: 120, values: 56))
    }
}
