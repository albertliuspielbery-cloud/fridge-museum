import SwiftData
import SwiftUI

/// The stacked page's scroll content (round 3, P1-2: where the card's title ends is measured). File-level, so the geometry
/// closures (Sendable) can read it.
private let detailScrollSpace = "detailScroll"

/// One artwork in the museum: the print on the fridge door, its card (title, who and when, the child's words with the
/// voice note), its term and tags, and edit / share / save / delete.
/// UI round 4 (B3): the artwork is as big as the page lets it be (DetailLayout) with one card under it, everything of the
/// card still above the buttons.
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
    /// The page's size: a landscape iPad puts the print on the left and the card in a column on the right.
    @State private var pageSize: CGSize = .zero
    /// Round 3 (P1-2): the bar's title shows only once the card's title has scrolled up under the bar. Stacked page only;
    /// side by side the card never leaves the right column.
    @State private var placardBottom: CGFloat = .infinity
    @State private var titleScrolledAway = false
    /// Round 3 (P2-3): the wide layout's right column — its height, and the height of the label column in it. When the
    /// label column and the buttons fit, the buttons follow the content; otherwise the column scrolls and the buttons
    /// stay pinned at the bottom (the phase-2 look).
    @State private var columnHeight: CGFloat = 0
    @State private var labelColumnHeight: CGFloat = 0
    /// Here, not in the card: turning an iPad swaps the layouts (round 4), and a recording must go on.
    @State private var recorder = VoiceNoteRecorder()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage(AutoTags.settingKey) private var showAutoTags = true
    /// 學期制度 (Settings): read in `body`, so the placard's term line follows a change right away.
    @AppStorage(SchoolCalendar.storageKey) private var schoolCalendar = SchoolCalendar.taiwan.rawValue

    private var isWide: Bool { DetailLayout.isSideBySide(pageSize) }

    private var showsBarTitle: Bool { !isWide && titleScrolledAway }

    /// The wide column's buttons sit right under the label column when everything fits (8 pt above, 24 pt gap, the
    /// buttons' 57 pt with their base, 20 pt below). If large type makes them a little taller than counted, they are
    /// still inside the scroll view, so nothing is cut off.
    private var buttonsFollowContent: Bool {
        columnHeight > 0 && 8 + labelColumnHeight + 24 + Self.actionButtonsHeight + 20 <= columnHeight
    }

    /// The action buttons' height with the capsule's 3 pt base.
    private static let actionButtonsHeight: CGFloat = 57

    private static let cardID = "detail-card"

    var body: some View {
        let _ = schoolCalendar
        // The size in the same pass (not from `pageSize`, which arrives after it): no first frame in the other layout.
        GeometryReader { page in
            if DetailLayout.isSideBySide(page.size) { wideLayout(page.size) } else { narrowLayout }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { pageSize = $0 }
        .onChange(of: isWide) { titleScrolledAway = false }   // the other layout starts at its top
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
            // iPad draws it up to 950 pt tall (round 4): the whole 2400 px render.
            let pixels = UIDevice.current.userInterfaceIdiom == .pad ? 2400 : 1600
            let decoded = await Task.detached(priority: .userInitiated) {
                ImageMetadata.uprightThumbnail(of: data, maxPixelSize: pixels).map { RenderedImage(cgImage: $0) }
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
            if DemoMode.isDetailScene || DemoMode.scene("back-menu"), artwork.thumbnailData != nil { ReadyMarker() }
        }
        .modifier(ShareCardDemoScene(artwork: artwork))
    }

    /// iPhone, an upright iPad and narrow iPad windows: the door, the card, the rest, with the buttons pinned at the
    /// bottom. DetailColumn sizes the artwork for the page and the card in one pass.
    private var narrowLayout: some View {
        let threshold = placardBottom - 8
        return GeometryReader { geo in
            ScrollViewReader { scroll in
                ScrollView {
                    DetailColumn(aspect: printAspect, viewport: geo.size.height) {
                        // The width DetailColumn gets (the padding below), so both mean the same door.
                        printOnDoor(DetailLayout.stackedDoor(available: geo.size.width - 2 * Metrics.gutter), handle: false)
                            .detailPart(.door)
                        if artwork.isTrashed {
                            trashNotice.detailPart(.notice)
                        }
                        infoCard(measuresTitle: true, onNewWords: {
                            // After a recording: the words grew the card; on a small phone they may sit under the bar.
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) {
                                scroll.scrollTo(Self.cardID, anchor: .bottom)
                            }
                        })
                        .id(Self.cardID)
                        .detailPart(.card)
                        cardTitle
                            .padding(.horizontal, Self.cardPadding)
                            .padding(.top, Self.cardTop)
                            .hidden()
                            .accessibilityHidden(true)
                            .detailPart(.cardHead)
                        termLine.detailPart(.extra)
                        if hasTags {
                            tagFlow.detailPart(.extra)
                        }
                    }
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 20)
                    .frame(maxWidth: .infinity)
                    .coordinateSpace(.named(detailScrollSpace))
                }
                .scrollIndicators(.hidden)
                // How far the content has scrolled up under the bar (0 at rest), against where the card's title ends in
                // the content: the bar's title shows once that is within 8 pt of the bar.
                .onScrollGeometryChange(for: Bool.self) { geo in
                    geo.contentOffset.y + geo.contentInsets.top > threshold
                } action: { _, away in
                    titleScrolledAway = away
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { actionBar }
    }

    /// A landscape iPad: the print on a door that hugs it, and its card, term, tags and the actions in a column to its
    /// right, the two together in the middle of the page (round 4).
    /// Round 3 (P2-3): the column is 380 pt, and when everything fits its height (most artworks) the buttons sit 24 pt
    /// under the content instead of at the bottom of the page with a gap between. When it doesn't (long words from the
    /// child, large type) the column scrolls with the buttons pinned below. The label column keeps its place in both, so
    /// nothing in it (the voice note) is rebuilt when the buttons move — they move once, without animation.
    private func wideLayout(_ page: CGSize) -> some View {
        let size = DetailLayout.sideArtwork(aspect: printAspect, page: page)
        let door = DetailLayout.sideDoor
        return HStack(alignment: .top, spacing: DetailLayout.columnGap) {
            printOnDoor(door, handle: true)
                .frame(width: DetailLayout.sideDoorWidth(artwork: size),
                       height: DetailLayout.doorHeight(artwork: size.height, door: door))
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        VStack(alignment: .leading, spacing: DetailLayout.cardGap) {
                            if artwork.isTrashed { trashNotice }
                            infoCard(measuresTitle: false)
                            VStack(alignment: .leading, spacing: DetailLayout.extrasSpacing) {
                                termLine
                                if hasTags { tagFlow }
                            }
                        }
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
                .padding(.horizontal, -8)      // …without moving the content (round 4: nor its top, level with the door)
                .padding(.top, -8)
                if !buttonsFollowContent {
                    actionBar
                }
            }
            .frame(width: DetailLayout.columnWidth)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { columnHeight = $0 }
        }
        .padding(.horizontal, DetailLayout.sidePadding)
        .padding(.top, 8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }

    /// Opened from a stale widget link, or trashed on another device while open.
    private var trashNotice: some View {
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

    // MARK: The card

    private static let cardPadding: CGFloat = 16
    private static let cardTop: CGFloat = 12

    /// One card (it used to be a label and a 孩子說 card with everything else between): the title with the pencil, who, when
    /// and what it is made of, and the child's words. Cream paper at night too, like every label.
    /// - Parameter measuresTitle: the stacked page's bar title waits for the card's title to scroll away
    ///   (`placardBottom`); side by side there is none, and measuring would write state while the column scrolls.
    private func infoCard(measuresTitle: Bool, onNewWords: @escaping () -> Void = {}) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        return VStack(alignment: .leading, spacing: 12) {
            cardTitle
                .background {
                    if measuresTitle {
                        Color.clear.onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(detailScrollSpace)).maxY } action: {
                            placardBottom = $0
                        }
                    }
                }
            ChildWords(artwork: artwork, recorder: recorder, onNewWords: onNewWords)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Self.cardPadding)
        .padding(.top, Self.cardTop)
        .padding(.bottom, 14)
        .background(shape.fill(LinearGradient(colors: [Palette.card, Palette.card.mix(with: Color(0xF3E6CF, 0xF3E6CF), by: 0.35)],
                                              startPoint: .top, endPoint: .bottom)))
        .paperCard()
    }

    /// The card's first lines: 氣球派對 (＋ pencil) / 小明 · 5歲10個月 · 彩色筆、紙 · 2026/03/14.
    private var cardTitle: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top, spacing: 10) {
                Text(verbatim: artwork.placardTitle)
                    .font(.fmTitle)
                    .foregroundStyle(Palette.placardRed)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.vertical, 3.5)   // one line (27 pt) is as tall as the pencil, which stays by the first of several
                Spacer(minLength: 0)
                Button { showLabel = true } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(Palette.tealInk)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Palette.tealSoft))
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                        .padding(-5)   // 44 pt for the finger, 34 in the layout
                }
                .buttonStyle(KnobPressStyle())
                .hoverEffect(.lift)
                .accessibilityLabel(Text("編輯說明牌"))
            }
            ArtworkFacts(artist: artwork.placardArtist, medium: artwork.placardMedium)
        }
    }

    // MARK: Under the card

    /// 「114學年 下學期 · 大班」.
    private var termLine: some View {
        DotLine(line: artwork.placardTerm)
            .font(.fmSubhead())
            .foregroundStyle(Palette.muted)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var autoNames: [String] {
        showAutoTags ? artwork.autoTagNames.filter { !artwork.tags.contains($0) } : []
    }

    private var hasTags: Bool { !artwork.tags.isEmpty || !autoNames.isEmpty }

    private var tagFlow: some View {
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

    // MARK: The print

    /// The print on its door, filling the size it is given (DetailColumn, `wideLayout`): the paper hugs the artwork, so a
    /// wide drawing gets a low door instead of an empty one.
    private func printOnDoor(_ door: DetailLayout.Door, handle: Bool) -> some View {
        HungPrint(id: artwork.id, tilt: 1.2, tape: .stripe, padding: door.mat) {
            Group {
                if let display {
                    Image(uiImage: display).resizable()
                } else {
                    ArtworkImage(artwork: artwork)
                }
            }
            .aspectRatio(printAspect, contentMode: .fit)
        }
        .modifier(PrintLanding())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(artwork.placardTitle), \(artwork.kind.title)"))
        .accessibilityAddTraits(.isImage)
        .padding(.top, door.top)
        .padding(.bottom, door.bottom)
        .padding(.leading, door.leading)
        .padding(.trailing, door.trailing)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            Group {
                if handle {
                    FridgeDoorShape(top: 30, bottom: 30, handleHeight: 90)
                } else {
                    // The highlight strip is narrow and close to the edge: it shows beside the paper, not under it.
                    GeometryReader { geo in
                        DoorSurface(top: 30, bottom: 30, handleHeight: nil,
                                    strip: CGRect(x: 7, y: 26, width: 6, height: min(190, geo.size.height * 0.4)))
                    }
                }
            }
            .padding(.trailing, DetailLayout.doorSide)
        }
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
                    // Accessibility text sizes: the words alone, a little smaller before they would be cut.
                    if isSaving { ProgressView().tint(Palette.primaryInk) } else if !dynamicTypeSize.isAccessibilitySize {
                        Image(systemName: "square.and.arrow.down")
                    }
                    Text("存到手機").minimumScaleFactor(dynamicTypeSize.isAccessibilitySize ? 0.5 : 0.8)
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
            // The scrolling content fades out just above the buttons and is gone behind them (round 4, B3: nothing shows
            // through any more, and the fade is 14 pt — DetailColumn keeps whole rows out of it at rest). Bar and fade are
            // the lit wall at this height (WallBand): a flat wall colour read as a lighter band against the wall's light,
            // which darkens a little toward the bottom. The band lets taps through; the clear shape under it keeps the
            // bar itself taking them, so a tap between the buttons never reaches the content underneath. iPad landscape:
            // only in the label column.
            ZStack {
                Rectangle().fill(.clear).contentShape(Rectangle())
                WallBand(opacity: 1, fade: DetailLayout.fadeAbove + DetailLayout.fadeBelow)
                    .padding(.top, -DetailLayout.fadeAbove)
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

// MARK: The print lands

/// Opening the page (round 4): the print settles onto the door as if it had just been pressed there, from 103 % to its
/// size, once a visit — coming back from the editor doesn't repeat it. It starts while the page is still sliding in and
/// ends with it. Only the scale is animated, not the picture arriving or the card's size; with Reduce Motion, and in
/// screenshots, the print is simply there.
private struct PrintLanding: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var landed = false

    func body(content: Content) -> some View {
        let lifted = !landed && BibiMotion.isAllowed(reduceMotion: reduceMotion)
        content
            .animation(.spring(duration: 0.35, bounce: 0.25).delay(0.15)) { $0.scaleEffect(lifted ? 1.03 : 1) }
            .onAppear { landed = true }
    }
}

// MARK: The card's lines

/// A label line with “ · ” in it: whole when it fits on one line, else each part on a line of its own, without the dot.
/// VoiceOver reads the whole line either way.
struct DotLine: View {
    var line: String
    var spacing: CGFloat = 2

    var body: some View {
        let parts = Placard.parts(of: line)
        if parts.count > 1 {
            // One Text with line breaks: no ForEach in a ViewThatFits (see RowOrStack).
            ViewThatFits(in: .horizontal) {
                Text(verbatim: line).lineLimit(1)
                Text(verbatim: parts.joined(separator: "\n")).lineLimit(2 * parts.count).lineSpacing(spacing)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: line))
        } else {
            Text(verbatim: line).lineLimit(2)
        }
    }
}

/// The card's second line: who (bold), then what it is made of and when — 「小明 · 5歲10個月 · 彩色筆、紙 · 2026/03/14」 on one
/// line when it fits, else who / what and when, each breaking at its dots.
struct ArtworkFacts: View {
    var artist: String
    var medium: String

    var body: some View {
        let who = broken(artist), what = broken(medium)
        // Plain Texts with line breaks in them: nothing in a ViewThatFits should have to be built while laying out (see
        // RowOrStack).
        ViewThatFits(in: .horizontal) {
            facts(artist, " · ", medium).lineLimit(1)
            facts(artist, "\n", medium)
            facts(artist, "\n", what)
            facts(who, "\n", what).fixedSize(horizontal: false, vertical: true)
        }
        .lineSpacing(2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(artist) · \(medium)"))
    }

    private func facts(_ who: String, _ joint: String, _ what: String) -> Text {
        Text(verbatim: who).font(.fmFootnote(true)).foregroundStyle(Palette.cardInk)
            + Text(verbatim: joint + what).font(.fmFootnote()).foregroundStyle(Palette.cardMuted)
    }

    /// Each part on a line of its own, without the dots.
    private func broken(_ line: String) -> String { Placard.parts(of: line).joined(separator: "\n") }
}

// MARK: 孩子說的話

/// The child's words and, at the trailing edge, ▶ and the microphone: centred on each other while there are two or three
/// lines, the buttons beside the first line of a longer text — in the middle of it they could wait under the fold.
private struct WordsRow: Layout {
    /// The height of a line.
    var line: CGFloat
    var spacing: CGFloat = 10

    private func sizes(width: CGFloat?, subviews: Subviews) -> (words: CGSize, buttons: CGSize) {
        let buttons = subviews[1].sizeThatFits(.unspecified)
        let words = subviews[0].sizeThatFits(ProposedViewSize(width: width.map { max(0, $0 - buttons.width - spacing) }, height: nil))
        return (words, buttons)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 2 else { return .zero }
        let (words, buttons) = sizes(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width ?? words.width + spacing + buttons.width, height: max(words.height, buttons.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 2 else { return }
        let (words, buttons) = sizes(width: bounds.width, subviews: subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY - words.height / 2), proposal: ProposedViewSize(words))
        let y = words.height > 2 * max(buttons.height, line) ? max(0, (line - buttons.height) / 2) : (bounds.height - buttons.height) / 2
        subviews[1].place(at: CGPoint(x: bounds.maxX - buttons.width, y: bounds.minY + y), proposal: ProposedViewSize(buttons))
    }
}

/// The child's words on the card (round 4, B3): the note in quotes with ▶ (a recording is there) and the microphone beside
/// it; what the recording was heard as, under the note with a small sound wave instead of quotes (so it doesn't read as a
/// second sentence of the note); the recorder's message under both. With nothing yet, the whole box is 「錄下孩子的介紹」.
/// The box keeps its height while recording, playing and transcribing.
struct ChildWords: View {
    @Bindable var artwork: Artwork
    let recorder: VoiceNoteRecorder
    /// A new recording was turned into words.
    var onNewWords: () -> Void = {}
    @Environment(\.modelContext) private var modelContext
    @State private var confirmReplace = false
    /// One line of the note (fmQuote), growing with Dynamic Type.
    @ScaledMetric(relativeTo: .subheadline) private var quoteLine: CGFloat = 20
    /// The column in front of the words: the opening mark (a full-width 「 fills it) and, under it, the sound wave — so the
    /// note and the transcript start on one edge.
    @ScaledMetric(relativeTo: .subheadline) private var markWidth: CGFloat = 15
    @ScaledMetric(relativeTo: .subheadline) private var waveSize: CGFloat = 10

    private var note: String { artwork.note.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var heard: String { artwork.voiceTranscript.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var hasVoice: Bool { artwork.voiceNoteData != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if note.isEmpty && heard.isEmpty && !hasVoice {
                recordBox
            } else {
                wordsBox
            }
            if let message = recorder.message {
                Text(verbatim: message)
                    .font(.fmCaption())
                    .foregroundStyle(Palette.warn)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
        .confirmationDialog(Text("要重新錄音嗎？"), isPresented: $confirmReplace, titleVisibility: .visible) {
            Button(role: .destructive) { Task { await recorder.start() } } label: { Text("重新錄音") }
            Button(role: .cancel) {} label: { Text("取消") }
        } message: {
            Text("新的錄音會取代原本的。")
        }
    }

    /// Nothing yet: one big button.
    private var recordBox: some View {
        let recording = recorder.isRecording
        return Button(action: toggleRecording) {
            HStack(spacing: 10) {
                disc(recording ? "stop.fill" : "mic.fill", fill: recording ? Palette.accentRed : Palette.surface2,
                     ink: recording ? Palette.onAccent : Palette.cardInk)
                Text(recording ? "停止錄音" as LocalizedStringKey : "錄下孩子的介紹")
                    .font(.fmSubhead(true))
                    .foregroundStyle(recording ? Palette.accentRed : Palette.cardInk)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(8)
            .background(box(edge: recording ? Palette.accentRed.opacity(0.5) : Palette.cardLine))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }

    private var wordsBox: some View {
        WordsRow(line: quoteLine) {
            VStack(alignment: .leading, spacing: 6) {
                let main = note.isEmpty ? heard : note
                if main.isEmpty {
                    // Only the sound: say what ▶ does.
                    Text(recorder.isPlaying ? "暫停" as LocalizedStringKey : "播放錄音")
                        .font(.fmSubhead(true))
                        .foregroundStyle(Palette.cardInk)
                        .accessibilityHidden(true)   // ▶ says it
                } else {
                    quote(main)
                        .font(.fmQuote)
                        .foregroundStyle(Palette.cardInk)
                        .lineSpacing(4)
                        .accessibilityLabel(Text("孩子說：「\(main)」"))
                }
                if !note.isEmpty, !heard.isEmpty, heard != note {
                    HStack(alignment: .firstTextBaseline, spacing: 0) {
                        Image(systemName: "waveform").font(.system(size: waveSize, weight: .bold))
                            .frame(width: markWidth, alignment: .leading)
                        lines(of: heard)
                            .lineSpacing(FMFont.relaxedLineSpacing)
                    }
                    .font(.fmFootnote())
                    .foregroundStyle(Palette.cardMuted)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(String(localized: "錄音")): \(heard)"))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 10) {
                if recorder.isTranscribing { ProgressView().tint(Palette.cardMuted) }
                if let data = artwork.voiceNoteData, !recorder.isRecording {
                    roundButton(recorder.isPlaying ? "pause.fill" : "play.fill", fill: Palette.teal, ink: Palette.onAccent,
                                label: recorder.isPlaying ? Text("暫停") : Text("播放錄音")) {
                        if recorder.isPlaying { recorder.stopPlaying() } else { recorder.play(data) }
                    }
                }
                roundButton(recorder.isRecording ? "stop.fill" : "mic.fill",
                            fill: recorder.isRecording ? Palette.accentRed : Palette.surface2,
                            ink: recorder.isRecording ? Palette.onAccent : Palette.cardInk,
                            label: recorder.isRecording ? Text("停止錄音") : Text("錄下孩子的介紹"), action: toggleRecording)
            }
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .background(box(edge: Palette.cardLine))
    }

    /// The words in quotes. The opening mark hangs in front of them, so a second line starts under the first word, not
    /// under the mark (a full-width 「 is half empty: the lines looked out of step).
    private func quote(_ words: String) -> some View {
        let marks = Self.quoteMarks(around: words)
        return HStack(alignment: .firstTextBaseline, spacing: 0) {
            if !marks.open.isEmpty { Text(verbatim: marks.open).fixedSize().frame(width: markWidth, alignment: .trailing) }
            lines(of: words + marks.close)
        }
        .accessibilityElement(children: .ignore)
    }

    /// Two lines break between the clauses (ClauseText) — not for words the parent typed on several lines.
    @ViewBuilder
    private func lines(of text: String) -> some View {
        if text.contains(where: \.isNewline) {
            Text(verbatim: text).fixedSize(horizontal: false, vertical: true)
        } else {
            ClauseText(text)
        }
    }

    /// A recording that is there is only replaced after a question: the microphone is a small button next to ▶ now.
    private func toggleRecording() {
        if recorder.isRecording {
            recorder.finish(for: artwork, context: modelContext, onWords: onNewWords)
        } else if hasVoice {
            recorder.stopPlaying()
            confirmReplace = true
        } else {
            Task { await recorder.start() }
        }
    }

    private func box(edge: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.s, style: .continuous)
        return shape.fill(Color.white.opacity(0.72))
            .overlay(shape.strokeBorder(edge, lineWidth: Border.hairline))
    }

    private func disc(_ symbol: String, fill: Color, ink: Color) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 14, weight: .bold))
            .foregroundStyle(ink)
            .frame(width: 34, height: 34)
            .background(Circle().fill(fill))
            .accessibilityHidden(true)   // the button says it
    }

    private func roundButton(_ symbol: String, fill: Color, ink: Color, label: Text, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            disc(symbol, fill: fill, ink: ink)
                .frame(width: 44, height: 44)
                .contentShape(Circle())
                .padding(-5)   // 44 pt for the finger, 34 in the layout (10 pt apart: the areas meet, they don't overlap)
        }
        .buttonStyle(KnobPressStyle())
        .hoverEffect(.lift)
        .accessibilityLabel(label)
    }

    /// 「…」 in Chinese and Japanese, “…” in English — none when the parent already typed them.
    static func quoteMarks(around words: String, cjk: Bool = AppLanguage.isCJK) -> (open: String, close: String) {
        if let first = words.first, let last = words.last, "\u{300C}\u{300E}\u{201C}\"".contains(first),
           "\u{300D}\u{300F}\u{201D}\"".contains(last) { return ("", "") }
        return cjk ? ("\u{300C}", "\u{300D}") : ("\u{201C}", "\u{201D}")
    }
}
