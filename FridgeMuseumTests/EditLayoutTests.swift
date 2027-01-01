import CoreGraphics
import Testing
@testable import FridgeMuseum

/// UI round 4 (B4): while 裁切 / 調整 / 筆刷 is open the artwork stays big enough to see what changes (EditLayout.swift,
/// EditView's stage insets).
@MainActor
struct EditLayoutTests {
    private let a4 = CGSize(width: 707, height: 1000)
    /// width ÷ height, from a tall strip to a wide one.
    private let aspects: [CGFloat] = [0.2, 0.25, 0.5, 0.707, 0.9, 1, 1.1, 1.414, 2, 4, 6]

    /// The editor's page below the navigation bar: iPhone 18 Pro (402 × 874), iPhone SE (375 × 667).
    private let phone = CGSize(width: 402, height: 720)
    private let small = CGSize(width: 375, height: 583)
    /// 調整's card: 44 pt title row, three sliders and a switch of 44 pt, 18 pt of padding; with the names above the sliders.
    private let adjustPanel: CGFloat = 238
    private let adjustPanelStacked: CGFloat = 262
    /// 裁切's card with one and two lines under its title.
    private let cropPanel: CGFloat = 136
    private let cropPanelTwoLines: CGFloat = 154

    /// The stage while a panel is open: the page less the knobs (76 + 6), the gaps and the card.
    private func stage(_ page: CGSize, panel: CGFloat) -> CGSize {
        CGSize(width: page.width - 40, height: page.height - 82 - 20 - EditLayout.panelGap - panel)
    }

    private func open(_ image: CGSize, _ stage: CGSize) -> EditLayout.Placement {
        EditLayout.openPlacement(of: image, stage: stage, titlePill: 86, iconPill: 49, pillMargin: EditView.stagePillMargin,
                                 belowPill: EditView.stageTopInset)
    }

    private func onStage(_ p: EditLayout.Placement) -> CGRect { p.artwork.offsetBy(dx: p.viewport.minX, dy: p.viewport.minY) }

    @Test func adjustingKeepsAnUprightDrawingBig() {
        // It was 164 pt tall on the iPhone 18 Pro; the goal was 270.
        #expect(open(a4, stage(phone, panel: adjustPanel)).artwork.height >= 320)
        #expect(open(a4, stage(phone, panel: adjustPanelStacked)).artwork.height >= 290)
        #expect(open(a4, stage(small, panel: adjustPanel)).artwork.height >= 190)
        // 對比 gives up its word for it there…
        #expect(open(a4, stage(phone, panel: adjustPanel)).iconPill)
        // …but not for a wide drawing (below the pill anyway), nor on an iPad (room beside it).
        #expect(!open(CGSize(width: 1414, height: 1000), stage(phone, panel: adjustPanel)).iconPill)
        #expect(!open(a4, CGSize(width: 992, height: 980)).iconPill)
    }

    @Test func theArtworkKeepsClearOfComparesPill() {
        for stage in [stage(phone, panel: adjustPanel), stage(phone, panel: adjustPanelStacked), stage(small, panel: adjustPanel),
                      CGSize(width: 335, height: 190), CGSize(width: 467, height: 700), CGSize(width: 992, height: 980)] {
            for aspect in aspects {
                let p = open(CGSize(width: 1000 * aspect, height: 1000), stage), art = onStage(p)
                let width: CGFloat = p.iconPill ? 49 : 86, margin = EditView.stagePillMargin
                let pill = CGRect(x: stage.width - margin - width, y: margin, width: width, height: EditView.stagePillHeight)
                #expect(!art.intersects(pill.insetBy(dx: -EditLayout.pillClearance + 1, dy: -EditLayout.pillClearance + 1)),
                        "aspect \(aspect) on \(stage)")
                // Inside its viewport, which is inside the stage.
                #expect(CGRect(origin: .zero, size: p.viewport.size).insetBy(dx: -0.01, dy: -0.01).contains(p.artwork))
                #expect(CGRect(origin: .zero, size: stage).contains(p.viewport))
                #expect(art.height > 0 && abs(art.width / art.height - aspect) < 0.001)
            }
        }
    }

    @Test func aWideDrawingSitsInTheMiddleOfTheStage() {
        let stage = stage(phone, panel: adjustPanel)
        for aspect: CGFloat in [1.414, 2, 4] {
            let p = open(CGSize(width: 1000 * aspect, height: 1000), stage)
            #expect(abs(onStage(p).midY - p.viewport.midY) < 0.01)   // clear of the pill there
        }
        // A square one would touch the pill: right under it.
        #expect(abs(onStage(open(CGSize(width: 1000, height: 1000), stage)).minY - EditView.stageTopInset) < 0.01)
    }

    @Test func croppingShowsTheWholePhotoBig() {
        // It was 280 pt tall on the iPhone 18 Pro; the goal was 400.
        let photo = CGSize(width: 3, height: 4)
        let inset = EditView.stageInsets(cropping: true, samplePill: false, canPickParts: false, panelOpen: true)
        for panel in [cropPanel, cropPanelTwoLines] {
            let p = EditLayout.placement(of: photo, stage: stage(phone, panel: panel), top: inset.top, bottom: inset.bottom)
            #expect(p.artwork.height >= 400)
        }
        let p = EditLayout.placement(of: photo, stage: stage(small, panel: cropPanelTwoLines), top: inset.top, bottom: inset.bottom)
        #expect(p.artwork.height >= 270)
    }

    @Test func cornerHandlesStayOnTheStage() {
        // A handle is 30 pt wide while dragged (26 at rest); on the photo's very corner it must lie on the door, inside
        // the door's rounded corner too.
        let radius: CGFloat = 15, inset = EditView.cropStageInset, side = EditLayout.sideInset
        #expect(inset >= radius && side >= radius)
        let corner = Radius.xl
        let reach = hypot(corner - side, corner - inset) + radius   // from the rounded corner's centre to the handle's far edge
        #expect(reach <= corner)
    }

    @Test func insetsWhileAPanelIsOpen() {
        // 筆刷: no pill at all, so the artwork takes the stage's whole height…
        let brush = EditView.stageInsets(cropping: false, samplePill: false, canPickParts: true, panelOpen: true)
        #expect(brush.top == EditLayout.openTopInset && brush.bottom == EditLayout.openBottomInset)
        // …under 範例's pill when there is one.
        let sample = EditView.stageInsets(cropping: false, samplePill: true, canPickParts: false, panelOpen: true)
        #expect(sample.top == EditView.stageTopInset)
        // No panel: as before.
        #expect(EditView.stageInsets(cropping: false, samplePill: false, canPickParts: false).bottom == 36)
    }

    @Test func theButtonsStepAsideOnlyWhenThePanelTakesTheArtworksRoom() {
        #expect(EditLayout.showsActions(panelOpen: false, sideBySide: false))
        #expect(!EditLayout.showsActions(panelOpen: true, sideBySide: false))
        // iPad landscape: the panel has its own column.
        #expect(EditLayout.showsActions(panelOpen: true, sideBySide: true))
        #expect(EditLayout.showsActions(panelOpen: false, sideBySide: true))
    }

    @Test func theNoteUnderProtectColorsShowsOnlyWithRoom() {
        #expect(!EditLayout.showsProtectNote(pageHeight: phone.height, sideBySide: false))
        #expect(!EditLayout.showsProtectNote(pageHeight: small.height, sideBySide: false))
        #expect(EditLayout.showsProtectNote(pageHeight: 1280, sideBySide: false))
        #expect(EditLayout.showsProtectNote(pageHeight: 650, sideBySide: true))
    }

    @Test func bigTypeScrollsInsideThePanelAndTheStageKeepsItsShare() {
        // At the usual sizes the controls (three sliders and a switch, names beside or above) fit under the cap.
        let chrome: CGFloat = 54 + 6 + 16 + 6 + 44 + 32 + 26 + 20
        for page in [phone, small] {
            let cap = EditLayout.panelContentCap(pageHeight: page.height, chrome: chrome)
            #expect(EditLayout.panelContentHeight(content: 176, cap: cap) == 176)
        }
        // AX5: knob names of 53 pt, a title row of 66 pt, two lines of 53 under it. The controls want 420 pt.
        let big: CGFloat = 54 + 6 + 53 + 6 + 66 + 106 + 26 + 20
        for page in [phone, CGSize(width: 320, height: 980), CGSize(width: 1032, height: 1280)] {
            let cap = EditLayout.panelContentCap(pageHeight: page.height, chrome: big)
            let content = EditLayout.panelContentHeight(content: 420, cap: cap)
            #expect(content >= EditLayout.minPanelContent)
            #expect(page.height - big - content >= EditLayout.minStage)
        }
        // iPhone SE at AX5: two rows of the panel always show, whatever is left for the stage.
        #expect(EditLayout.panelContentCap(pageHeight: small.height, chrome: big) == EditLayout.minPanelContent)
    }

    @Test func captionsReserveTheTallestLineOnce() {
        let caption = PanelCaption(text: "a", spoken: "a", heights: ["a", "b", "a"])
        #expect(caption.heights == ["a", "b"])
    }
}
