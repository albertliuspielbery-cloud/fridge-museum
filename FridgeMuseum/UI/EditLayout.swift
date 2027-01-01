import CoreGraphics

/// The editor's layout numbers (UI round 4, B4): while 裁切 / 調整 / 筆刷 is open the artwork stays big enough to see what
/// changes. Pure functions, tested in EditLayoutTests (iPhone 18 Pro, iPhone SE, iPad, AX5, very long and very wide
/// works); the views are EditView's stage and panel.
enum EditLayout {
    // MARK: What steps aside

    /// 收進這次 / 存到手機 step aside while a panel is open, so the artwork gets their room; the panel's 完成 brings them
    /// back. Side by side (iPad landscape) the panel has its own column and takes nothing from the artwork, so the
    /// buttons stay where they are.
    static func showsActions(panelOpen: Bool, sideBySide: Bool) -> Bool {
        !panelOpen || sideBySide
    }

    /// 「淡黃蠟筆、水彩、鉛筆不會被洗掉」 under 保護淡色: only where it costs the artwork nothing worth mentioning (iPad). On
    /// phones VoiceOver reads it as the slider's hint.
    static func showsProtectNote(pageHeight: CGFloat, sideBySide: Bool) -> Bool {
        sideBySide || pageHeight >= 900
    }

    // MARK: The artwork on the stage

    /// While a panel is open nothing sits under the artwork and only 對比 in the corner above it.
    static let openTopInset: CGFloat = 20
    static let openBottomInset: CGFloat = 24
    /// The artwork's distance from the stage's sides.
    static let sideInset: CGFloat = 20
    /// Between the artwork and a pill beside it.
    static let pillClearance: CGFloat = 6

    /// Where things go on the stage.
    struct Placement: Equatable, Sendable {
        /// The part of the stage the artwork is drawn, zoomed and cropped in (stage coordinates).
        var viewport: CGRect
        /// The artwork at 1×, in the viewport's coordinates.
        var artwork: CGRect
        /// 對比 shows its icon alone: with its word beside it, the artwork would be smaller.
        var iconPill = false
    }

    /// The artwork centred between the top and bottom insets (no panel open, 裁切's corners, 筆刷).
    static func placement(of image: CGSize, stage: CGSize, top: CGFloat, bottom: CGFloat) -> Placement {
        let viewport = CGRect(x: sideInset, y: top, width: max(1, stage.width - 2 * sideInset),
                              height: max(1, stage.height - top - bottom))
        return Placement(viewport: viewport, artwork: fitRect(image, in: viewport.size))
    }

    /// The artwork while a panel is open and 對比 sits in the stage's top right corner. The artwork goes wherever it is
    /// biggest: beside the pill (an upright drawing: the whole height of the stage) or below it (a wide one). When only
    /// the pill's icon leaves room beside it, the pill drops its word.
    /// - Parameters:
    ///   - titlePill: the pill's width with its word; `iconPill`: with the icon alone.
    ///   - pillMargin: the pill's distance from the stage's edges; `belowPill`: where the artwork starts under it.
    static func openPlacement(of image: CGSize, stage: CGSize, titlePill: CGFloat, iconPill: CGFloat,
                              pillMargin: CGFloat, belowPill: CGFloat) -> Placement {
        let viewport = CGRect(x: sideInset, y: openTopInset, width: max(1, stage.width - 2 * sideInset),
                              height: max(1, stage.height - openTopInset - openBottomInset))
        func beside(_ pill: CGFloat) -> CGRect {
            let side = max(sideInset, pillMargin + pill + pillClearance)
            return centred(image, in: CGRect(x: side, y: openTopInset, width: stage.width - 2 * side, height: viewport.height))
        }
        var below = centred(image, in: CGRect(x: sideInset, y: belowPill, width: viewport.width,
                                              height: stage.height - belowPill - openBottomInset))
        // A wide drawing that clears the pill anyway sits in the middle of the stage, not of what is left under the pill.
        below.origin.y = max(belowPill, viewport.midY - below.height / 2)
        func bigger(_ a: CGRect, _ b: CGRect) -> CGRect { a.height > b.height ? a : b }
        let withTitle = bigger(beside(titlePill), below), withIcon = bigger(beside(iconPill), below)
        let dropsTitle = withIcon.height > withTitle.height * 1.04
        return Placement(viewport: viewport,
                         artwork: (dropsTitle ? withIcon : withTitle).offsetBy(dx: -viewport.minX, dy: -viewport.minY),
                         iconPill: dropsTitle)
    }

    private static func centred(_ image: CGSize, in area: CGRect) -> CGRect {
        fitRect(image, in: CGSize(width: max(0, area.width), height: max(0, area.height))).offsetBy(dx: area.minX, dy: area.minY)
    }

    // MARK: The panel

    /// The door's thickness shows 5 pt under the stage: this much more between it and an open panel.
    static let panelGap: CGFloat = 4

    /// A slider between its name and its value needs this much to be worth dragging; with less the name goes above it.
    static let minInlineSlider: CGFloat = 132
    /// Between a slider and its name, and its value.
    static let sliderGap: CGFloat = 12
    /// A slider's row, at least.
    static let sliderRow: CGFloat = 44

    /// Whether a panel's sliders sit between their names and values.
    /// - Parameters: the longest name's width and the widest value's.
    static func slidersSitInline(width: CGFloat, names: CGFloat, values: CGFloat) -> Bool {
        width - names - values - 2 * sliderGap >= minInlineSlider
    }

    /// The stage never gets shorter than this (or a third of the page), whatever the panel would like.
    static let minStage: CGFloat = 190
    static let minStageShare: CGFloat = 0.34
    /// …and the panel never shows less than two rows of its controls.
    static let minPanelContent: CGFloat = 96

    /// The most height the panel's controls may take; they scroll inside the card beyond it (accessibility text sizes —
    /// at the usual sizes everything fits).
    /// - Parameter chrome: what else is stacked under the stage — the tool knobs, the card's title row and padding, the
    ///   gaps (growing with Dynamic Type). The line under the title scrolls with the controls.
    static func panelContentCap(pageHeight: CGFloat, chrome: CGFloat) -> CGFloat {
        let stage = max(minStage, pageHeight * minStageShare)
        return max(minPanelContent, (pageHeight - stage - chrome).rounded(.down))
    }

    /// The controls' height inside the card: their own, or the cap.
    static func panelContentHeight(content: CGFloat, cap: CGFloat) -> CGFloat {
        min(content, cap)
    }
}
