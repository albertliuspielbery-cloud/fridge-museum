import SwiftData
import SwiftUI

/// The narrow layout's scroll content (round 3, P1-2: where the placard's bottom is measured). File-level, so the
/// geometry closures (Sendable) can read it.
private let detailScrollSpace = "detailScroll"

/// One artwork in the museum: the print on the fridge door, its museum label (title, artist + age, medium, date),
/// tags, the child's voice note, and edit / share / save / delete.
struct ArtworkDetailView: View {
    @Bindable var artwork: Artwork
    let open: (Route) -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false
    @State private var isSaving = false
    @State private var showLabel = false
    /// Delete only after the screen is gone, so no view reads a deleted model.
    @State private var deleteOnDisappear = false
    /// The print, decoded once per render version (downsampled off the main actor), not on every body pass.
    @State private var display: UIImage?
    @State private var labelModel: EditModel?
    /// The page's size: 700 pt and wider (iPad) puts the print on the left and the label column on the right.
    @State private var pageSize: CGSize = .zero
    /// Round 3 (P1-2): the bar's title shows only once the placard (which already says the title) has scrolled up under
    /// the bar. Narrow layout only; on the wide layout the placard never leaves the right column.
    @State private var placardBottom: CGFloat = .infinity
    @State private var titleScrolledAway = false
    /// Round 3 (P2-3): the wide layout's right column — its height, and the height of the label column in it. When the
    /// label column and the buttons fit, the buttons follow the content; otherwise the column scrolls and the buttons
    /// stay pinned at the bottom (the phase-2 look).
    @State private var columnHeight: CGFloat = 0
    @State private var labelColumnHeight: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AutoTags.settingKey) private var showAutoTags = true
    /// 學期制度 (Settings): read in `body`, so the placard's term line follows a change right away.
    @AppStorage(SchoolCalendar.storageKey) private var schoolCalendar = SchoolCalendar.taiwan.rawValue

    private var isWide: Bool { pageSize.width >= 700 }

    private var showsBarTitle: Bool { !isWide && titleScrolledAway }

    /// The wide column's buttons sit right under the label column when everything fits (8 pt above, 24 pt gap, the
    /// buttons' 57 pt with their base, 20 pt below). If large type makes them a little taller than counted, they are
    /// still inside the scroll view, so nothing is cut off.
    private var buttonsFollowContent: Bool {
        columnHeight > 0 && 8 + labelColumnHeight + 24 + Self.actionButtonsHeight + 20 <= columnHeight
    }

    /// The action buttons' height with the capsule's 3 pt base.
    private static let actionButtonsHeight: CGFloat = 57


    var body: some View {
        let _ = schoolCalendar
        Group {
            if isWide { wideLayout } else { narrowLayout }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { pageSize = $0 }
        .ignoresSafeArea(.keyboard)
        .background(Wallpaper())
        // navigationTitle stays for the back button, VoiceOver and the app switcher; the principal title in the
        // kitchen font (as `fmNavigationTitle`) fades in only when the placard has scrolled away (round 3, P1-2).
        .navigationTitle(Text(verbatim: artwork.placardTitle))
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .principal) {
                NavigationTitleText(title: Text(verbatim: artwork.placardTitle))
                    .opacity(showsBarTitle ? 1 : 0)
                    .accessibilityHidden(!showsBarTitle)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: showsBarTitle)
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    artwork.isFavorite.toggle()
                    artwork.touch()
                    try? modelContext.save()
                } label: {
                    Image(systemName: artwork.isFavorite ? "star.fill" : "star")
                        .fontWeight(.semibold)
                        .foregroundStyle(artwork.isFavorite ? Palette.yellow : Palette.ink)
                }
                .accessibilityLabel(artwork.isFavorite ? Text("取消最愛") : Text("加到最愛"))
                .sensoryFeedback(.selection, trigger: artwork.isFavorite)
                Menu {
                    ShareCardMenuItems(artwork: artwork, preview: shareImage)
                    Button { showLabel = true } label: { Label("編輯說明牌", systemImage: "text.below.photo") }
                    if !artwork.isTrashed {
                        Button(role: .destructive) { confirmDelete = true } label: { Label("刪除", systemImage: "trash") }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle").fontWeight(.semibold).foregroundStyle(Palette.ink)
                }
                // iPad: the dialog's popover points at the More button.
                .confirmationDialog(Text("刪除這件作品？"), isPresented: $confirmDelete, titleVisibility: .visible) {
                    Button(role: .destructive) {
                        deleteOnDisappear = true
                        dismiss()
                    } label: {
                        Text("刪除")
                    }
                } message: {
                    Text("會移到「最近刪除」，30 天內可以復原。已存到照片的不受影響。")
                }
                .accessibilityLabel(Text("更多"))
            }
        }
        .task(id: artwork.renderVersion) {
            guard let data = artwork.renderedImageData ?? artwork.thumbnailData else { return }
            let decoded = await Task.detached(priority: .userInitiated) {
                ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 1600).map { RenderedImage(cgImage: $0) }
            }.value
            if let decoded { display = UIImage(cgImage: decoded.cgImage) }
        }
        .onChange(of: showLabel) { _, show in
            if show, labelModel == nil { labelModel = EditModel(artwork: artwork) }
        }
        .onDisappear {
            if deleteOnDisappear {
                deleteOnDisappear = false
                app.delete(artwork, context: modelContext)
            }
        }
        .sheet(isPresented: $showLabel) {
            if let labelModel { LabelSheet(artwork: artwork, model: labelModel) }
        }
        .overlay(alignment: .topLeading) {
            if DemoMode.scene("detail", "back-menu"), artwork.thumbnailData != nil { ReadyMarker() }
        }
        .modifier(ShareCardDemoScene(artwork: artwork))
    }

    /// iPhone and narrow iPad windows: one column, actions pinned at the bottom.
    private var narrowLayout: some View {
        let threshold = placardBottom - 8
        return ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                printPanel(maxPrintHeight: DemoMode.compactDetail ? 250 : 420)
                labelColumn(measuresPlacard: true)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 8)
            .padding(.bottom, 20)
            .frame(maxWidth: Metrics.readableWidth)
            .frame(maxWidth: .infinity)
            .coordinateSpace(.named(detailScrollSpace))
        }
        .scrollIndicators(.hidden)
        // How far the content has scrolled up under the bar (0 at rest), against the placard's bottom in the
        // content: the title shows once the placard's bottom is within 8 pt of the bar.
        .onScrollGeometryChange(for: Bool.self) { geo in
            geo.contentOffset.y + geo.contentInsets.top > threshold
        } action: { _, away in
            titleScrolledAway = away
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
    }

    /// iPad: the print fills the left; the label, tags, the child's words and the actions sit in a column on the right.
    /// Round 3 (P2-3): the column is 380 pt (was 360), and when the label, tags, 孩子說 and the buttons fit its height (most
    /// artworks), the buttons sit 24 pt under the content instead of at the bottom of the page with a gap between.
    /// When they don't (long words from the child, large type) the column scrolls with the buttons pinned below, as
    /// before. The label column keeps its place in both, so nothing in it (the voice note row) is rebuilt when the
    /// buttons move — they move once, without animation, e.g. when a transcript arrives.
    private var wideLayout: some View {
        HStack(alignment: .top, spacing: 24) {
            printPanel(maxPrintHeight: max(300, pageSize.height * 0.72))
                .frame(maxWidth: .infinity)
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: 22) { labelColumn(measuresPlacard: false) }
                            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { labelColumnHeight = $0 }
                        if buttonsFollowContent {
                            actionButtons
                                .padding(.top, 24)
                        }
                    }
                    .padding(.top, 8)
                    .padding(.bottom, 20)
                    .padding(.horizontal, 8)   // room for the cards' and buttons' shadows inside the scroll view's clip…
                }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
                .padding(.horizontal, -8)      // …without moving the content
                if !buttonsFollowContent {
                    actionBar
                }
            }
            .frame(width: 380)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { columnHeight = $0 }
        }
        .padding(.horizontal, 24)
        .padding(.top, 8)
    }

    /// - Parameter measuresPlacard: the narrow layout's bar title waits for the placard to scroll away
    ///   (`placardBottom`). The wide layout has no such title, and measuring there wrote state on every scroll frame.
    @ViewBuilder private func labelColumn(measuresPlacard: Bool) -> some View {
        // Opened from a stale widget link, or trashed on another device while open.
        if artwork.isTrashed {
            HStack(spacing: 12) {
                Image(systemName: "trash").foregroundStyle(Palette.muted)
                Text("這件作品在「最近刪除」裡").font(.fmSubhead(true)).foregroundStyle(Palette.ink)
                Spacer(minLength: 0)
                Button { app.restore([artwork], context: modelContext) } label: { Text("復原") }
                    .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
            }
            .padding(14)
            .surfaceCard()
        }
        // UI polish phase 2: the placard's left edge lines up with the tags and 孩子說 below (16 pt; it used to sit
        // 6 pt further in). The pencil sits 12 pt in, inside the placard's inner frame (4 pt).
        Placard(title: artwork.placardTitle, lines: [artwork.placardArtist, artwork.placardMedium, artwork.placardTerm])
            .background {
                if measuresPlacard {
                    Color.clear.onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(detailScrollSpace)).maxY } action: {
                        placardBottom = $0
                    }
                }
            }
            .overlay(alignment: .topTrailing) {
                Button { showLabel = true } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.tealInk)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Palette.tealSoft))
                }
                .buttonStyle(.plain)
                .padding(12)
                .environment(\.colorScheme, .light)
                .hoverEffect(.lift)
                .accessibilityLabel(Text("編輯說明牌"))
            }
        let autoNames = showAutoTags ? artwork.autoTagNames.filter { !artwork.tags.contains($0) } : []
        if !artwork.tags.isEmpty || !autoNames.isEmpty {
            FlowLayout(spacing: 6) {
                ForEach(artwork.tags, id: \.self) { t in
                    ChipLabel(title: "#\(t)", selected: false)
                }
                // 自動標籤: a dashed outline and muted text, so they read as suggestions the app added (not as disabled).
                ForEach(autoNames, id: \.self) { t in
                    ChipLabel(title: "#\(t)", selected: false, suggested: true)
                        .accessibilityLabel(Text("自動標籤 \(t)"))
                }
            }
        }
        if !artwork.note.isEmpty || artwork.voiceNoteData != nil || !artwork.voiceTranscript.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("孩子說", systemImage: "quote.bubble")
                    .font(.fmSubhead(true)).foregroundStyle(Palette.muted)
                if !artwork.note.isEmpty {
                    Text(verbatim: artwork.note).font(.fmCallout()).foregroundStyle(Palette.ink)
                }
                VoiceNoteRow(artwork: artwork)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .surfaceCard()
        } else {
            VoiceNoteRow(artwork: artwork)
        }
    }

    private func printPanel(maxPrintHeight: CGFloat) -> some View {
        HungPrint(id: artwork.id, tilt: 1.2, tape: .stripe, padding: 10) {
            Group {
                if let display {
                    Image(uiImage: display).resizable().scaledToFit()
                } else {
                    ArtworkImage(artwork: artwork)
                }
            }
            // The paper hugs the artwork: without a width cap a wide page stretched the print into a banner.
            .frame(maxWidth: maxPrintHeight * printAspect, maxHeight: maxPrintHeight)
        }
        // Round 3 (P1-13): on the wide layout a big print reached over the door handle (18–28 pt in from the door's
        // right edge); 56 pt keeps the paper's right edge left of it. iPhone: unchanged (the paper never got there).
        .padding(.leading, 30)
        .padding(.trailing, isWide ? 56 : 30)
        .padding(.top, 34)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity)
        .background(FridgeDoorShape(top: 30, bottom: 30, handleHeight: 90).padding(.trailing, 10))
    }

    /// 編輯 · 分享 · 存到手機.
    private var actionButtons: some View {
        HStack(spacing: 10) {
            Button { open(.edit(artwork.id)) } label: {
                RoundKnob(systemImage: "slider.horizontal.3", size: 54)
            }
            .buttonStyle(KnobPressStyle())
            .accessibilityLabel(Text("編輯"))
            ShareMenuKnob(artwork: artwork, photoItem: shareItem, preview: shareImage)
            Button {
                isSaving = true
                Task {
                    _ = await app.saveToPhotos(artwork, context: modelContext)
                    isSaving = false
                }
            } label: {
                HStack(spacing: 6) {
                    if isSaving { ProgressView().tint(Palette.primaryInk) } else { Image(systemName: "square.and.arrow.down") }
                    Text("存到手機")
                }
            }
            .buttonStyle(PrimaryCapsuleStyle())
            .disabled(isSaving)
        }
    }

    /// The buttons pinned at the bottom over the lit wall, with the content fading out above them.
    private var actionBar: some View {
        actionButtons
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, isWide ? 0 : Metrics.gutter)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background {
            // UI polish phase 2: the scrolling content fades out over 20 pt above the bar instead of being cut along
            // a line. Bar and fade are the lit wall at this height (WallBand, 94 %): a flat wall colour read as a
            // lighter band against the wall's light, which darkens a little toward the bottom. The band lets taps
            // through; the clear shape under it keeps the bar itself taking them (as before), so a tap between the
            // buttons never reaches the content underneath. iPad: only in the label column.
            ZStack {
                Rectangle().fill(.clear).contentShape(Rectangle())
                WallBand(opacity: 0.94, fade: 20)
                    .padding(.top, -20)
                    .allowsHitTesting(false)
            }
            .ignoresSafeArea(edges: .bottom)
            .accessibilityHidden(true)
        }
    }

    /// Width ÷ height of the print (the decoded image, else the stored pixel size, else a sheet of paper).
    private var printAspect: CGFloat {
        if let display, display.size.height > 0 { return display.size.width / display.size.height }
        if artwork.pixelWidth > 0, artwork.pixelHeight > 0 { return CGFloat(artwork.pixelWidth) / CGFloat(artwork.pixelHeight) }
        return 0.75
    }

    private var shareItem: ShareableArtwork? {
        ShareableArtwork(artwork: artwork, recipe: artwork.recipe, app: app)
    }

    private var shareImage: Image {
        if let display { return Image(uiImage: display) }
        return Image("bibi-proud")
    }
}
