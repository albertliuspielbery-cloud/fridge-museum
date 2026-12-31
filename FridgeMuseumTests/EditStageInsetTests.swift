import Foundation
import Testing
@testable import FridgeMuseum

/// UI polish round 3 (P1-3): the editor stage's pills keep clear of the artwork, and 裁切 sits evenly.
/// Round 3 (T6): placard lines split at their “ · ” when they don't fit on one line.
@MainActor
struct EditStageInsetTests {
    /// The gap between a pill's edge (margin + minimum height) and the artwork area.
    private func gap(_ inset: CGFloat) -> CGFloat { inset - EditView.stagePillMargin - EditView.stagePillHeight }

    @Test func topPillsKeepClearOfTheArtwork() {
        // 不要這張 / 範例 and 對比 at the top: at least 8 pt (it was 2).
        #expect(gap(EditView.stageTopInset) >= 8)
    }

    @Test func partPickingPillsKeepClearOfTheArtwork() {
        // 點選要留的部分 / 全部保留 at the bottom of a craft that can pick parts.
        #expect(gap(EditView.stageBottomInset(canPickParts: true)) >= 8)
        // No pill down there otherwise: the artwork keeps its room.
        #expect(EditView.stageBottomInset(canPickParts: false) == 36)
    }

    @Test func cropSitsEvenlyWithoutAPillAbove() {
        let crop = EditView.stageInsets(cropping: true, samplePill: false, canPickParts: false)
        #expect(crop.top == crop.bottom)
        // 範例's pill stays at the top while cropping the sample: the usual room above it.
        let sample = EditView.stageInsets(cropping: true, samplePill: true, canPickParts: false)
        #expect(gap(sample.top) >= 8)
        // Not cropping: the usual insets.
        let normal = EditView.stageInsets(cropping: false, samplePill: false, canPickParts: true)
        #expect(normal.top == EditView.stageTopInset)
        #expect(normal.bottom == EditView.stageBottomInset(canPickParts: true))
    }

    @Test func placardLinesSplitAtTheirDots() {
        #expect(Placard.parts(of: "蠟筆、紙 · 2026/02/20") == ["蠟筆、紙", "2026/02/20"])
        #expect(Placard.parts(of: "114學年 下學期 · 大班") == ["114學年 下學期", "大班"])
        #expect(Placard.parts(of: "Mia · 5 yrs 3 mos") == ["Mia", "5 yrs 3 mos"])
        // No dot: one part (the line wraps as before).
        #expect(Placard.parts(of: "小畫家") == ["小畫家"])
        // A middle dot without spaces (a name) is not a separator.
        #expect(Placard.parts(of: "Anne·Marie") == ["Anne·Marie"])
    }
}
