import PhotosUI
import SwiftData
import SwiftUI

/// Home = the kitchen: a fridge door with Bibi on the freezer (speech bubble = today's quota), this visit's works
/// taped to the main door with crayon placards, and the counter dock (mode switch, shutter, Photos, museum).
/// Round 4: the works take the biggest place. On the phone one title row, a lower freezer, prints as wide as their
/// column (PhoneDoorLayout); on iPad prints as tall as the door has room for (PadWallLayout). See HomeLayout.swift.
struct HomeView: View {
    /// Repaints the fridge door when 冰箱顏色 changes in Settings.
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    /// Top of the scroll view and of the counter on screen. They are all this screen measures for its layout: nothing on
    /// the page can move them (HomePageLayout does the rest in one pass).
    @State private var scrollTop: CGFloat = 0
    @State private var counterTop: CGFloat = 0
    /// The home's size: decides the iPad layouts below (iPhone and narrow Split View keep the phone layout).
    @State private var homeSize: CGSize = .zero
    @Query(sort: \Child.createdAt) private var children: [Child]

    /// iPad home (1.4.0, UI/UX review): the iPhone composition scaled up — a big fridge with big prints — and, in a
    /// wide landscape window, a French-door fridge whose right door is the museum.
    private enum PadHome { case portrait, landscape }

    private var pad: PadHome? {
        // Before the first measurement on an iPad (or a first one without any height), start with the portrait layout
        // instead of flashing the phone one.
        if homeSize.height <= 0 { return horizontalSizeClass == .regular ? .portrait : nil }
        guard horizontalSizeClass == .regular, homeSize.width >= 700 else { return nil }
        return homeSize.width >= 1100 && homeSize.width > homeSize.height ? .landscape : .portrait
    }

    private static let padSideMargin: CGFloat = 48

    /// From the top of the page to the counter; nil until both are measured.
    private var room: CGFloat? { counterTop > scrollTop ? counterTop - scrollTop : nil }

    /// The iPad home's sizes: a smaller iPad gives up title row, freezer and margins for the works (PadSizes).
    private var padSizes: PadSizes { .make(landscape: pad == .landscape, room: room ?? 0) }
    let open: (Route) -> Void
    let showSettings: () -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// iPad: 到美術館看全部 and the closed 拍照小技巧, growing with the text (PadDoorPlan).
    @ScaledMetric(relativeTo: .callout) private var closedFoot = PadDoorPlan.closedFoot
    /// iPad: for the placards' least widths. 「小明 · 5歲10個月」 on one line takes 122 pt at the default text size.
    @ScaledMetric(relativeTo: .caption) private var textScale: CGFloat = 1
    @Query(sort: \Artwork.createdAt, order: .reverse) private var artworks: [Artwork]

    @State private var showCamera = false
    @State private var showPhotoPicker = false
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var openAfterCamera: UUID?
    @State private var confirmDiscardPending = false
    /// The content is scrolled away from the top.
    @State private var isScrolled = false

    /// A short phone (iPhone SE: 469 pt between the status bar and the counter; iPhone 13 mini has 550): the freezer and
    /// the gaps give a little room to the works.
    private var isTight: Bool { pad == nil && room.map { $0 < 520 } == true }

    /// The phone's page: above the title row, the row itself (Settings' 44 pt; the capsule and the magnets are lower), and
    /// between it and the fridge.
    private static let phoneTop: CGFloat = Space.xxs
    private static let titleRow: CGFloat = 44
    private var phoneGap: CGFloat { isTight ? 10 : Space.s }

    /// The phone's freezer door. Bibi and the bubble (62 pt) keep their size.
    private var freezerHeight: CGFloat { isTight ? 84 : 100 }

    /// On the phone's home, not scrolled, the celebration banner (已掛上冰箱！) takes the freezer door's place — right above
    /// the work it is about — instead of covering the title row and half of Bibi's face: the freezer's top, from the top
    /// of the scroll view. nil anywhere else: the banner's usual place at the top of the screen.
    /// Added up, not measured: a measured top would be a new value in every frame while the page animates (the privacy
    /// line leaves with the first work, just when the banner comes). Something was kept, so that line is never there.
    private var bannerSpot: CGFloat? {
        pad == nil && !isScrolled ? Self.phoneTop + Self.titleRow + phoneGap : nil
    }

    /// Tells RootView, which draws the banner.
    private func placeBanner() {
        if app.homeBannerTop != bannerSpot { app.homeBannerTop = bannerSpot }
    }

    private var museum: [Artwork] {
        artworks.filter(\.isInMuseum).sorted { ($0.keptAt ?? $0.createdAt) > ($1.keptAt ?? $1.createdAt) }
    }

    /// This device's captures not kept yet (another device's, arriving through iCloud, stay with that device).
    private var pending: [Artwork] { artworks.filter(\.isOwnPending) }

    /// Museum artworks not saved to Photos yet (備份提醒).
    private var unsaved: [Artwork] { museum.filter(BackupReminder.needsBackup) }

    /// The backup card: never with the sticky note (that comes first), never in demo screenshots; stays up while
    /// 全部存到照片 runs so its progress shows.
    private var showsBackupCard: Bool {
        guard pending.isEmpty, !DemoMode.isActive || DemoMode.showsBackupCard else { return false }
        if DemoMode.showsBackupCard { return !unsaved.isEmpty }
        if app.saveAllProgress != nil { return !unsaved.isEmpty }
        return BackupReminder.shouldShow(unsavedKeptDates: unsaved.map { $0.keptAt ?? $0.createdAt }, now: Date(),
                                         launchedAt: app.launchedAt, snoozedUntil: app.backupSnoozedUntil)
    }

    private var session: [Artwork] {
        app.sessionArtworkIDs.reversed().compactMap { id in artworks.first { $0.id == id && $0.isInMuseum } }
    }

    var body: some View {
        let _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        ScrollView {
            HomePageLayout(room: room, top: pad == nil ? Self.phoneTop : Space.xs, gap: pad == nil ? phoneGap : padSizes.headerGap,
                           side: pad == nil ? Metrics.gutter : Self.padSideMargin,
                           floor: pad == nil ? 0 : padSizes.floor, bottom: pad == nil ? Space.xl : padSizes.floor) {
                Group {
                    if pad == nil { header } else { padHeader }
                }
                Group {
                    if pad == .landscape {
                        padDoubleFridge
                    } else if pad == .portrait {
                        Fridge {
                            padFreezer(compact: false)
                        } main: {
                            padMainDoor(museumPane: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                        }
                    } else {
                        Fridge(freezerHandle: freezerHeight - 46,
                               freezerStrip: CGRect(x: 7, y: 24, width: 6, height: freezerHeight - 44),
                               mainStrip: CGRect(x: 7, y: 16, width: 6, height: 112)) {
                            freezer
                        } main: {
                            mainDoor
                        }
                    }
                }
            }
            .frame(maxWidth: pad == nil ? Metrics.readableWidth : .infinity)
            .frame(maxWidth: .infinity)
        }
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > 12 } action: { _, scrolled in
            isScrolled = scrolled
        }
        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { scrollTop = $0 }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { homeSize = $0 }
        .ignoresSafeArea(.keyboard)  // a sheet's keyboard must not reshuffle the fridge underneath
        .scrollIndicators(.hidden)
        .background(Wallpaper())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            CounterDock(
                kind: Bindable(app).captureKind,
                museumThumb: museum.first,
                museumCount: museum.count,
                sessionCount: session.count,
                width: homeSize.width,
                onPhotos: { showPhotoPicker = true },
                onShutter: { showCamera = true },
                onMuseum: { open(.museum) }
            )
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { counterTop = $0 }
        }
        .toolbar(.hidden, for: .navigationBar)
        // Again with every banner: of two changes in one frame (a window that changes its size) onChange leaves out the
        // second, and an iPad once kept the phone's place.
        .onChange(of: bannerSpot, initial: true) { placeBanner() }
        .onChange(of: app.toast) { placeBanner() }
        .onChange(of: app.captureKind) { app.persistPreferences() }
        .onChange(of: app.cameraRequest) { showCamera = true }
        .photosPicker(isPresented: $showPhotoPicker, selection: $pickerItems, maxSelectionCount: 10, matching: .images)
        .onChange(of: pickerItems) { _, items in
            guard !items.isEmpty else { return }
            Task { await importItems(items) }
        }
        .fullScreenCover(isPresented: $showCamera, onDismiss: {
            if let id = openAfterCamera {
                openAfterCamera = nil
                open(.edit(id))
            }
        }) {
            CameraScreen { id in
                openAfterCamera = id
                showCamera = false
            }
        }
        .overlay(alignment: .topLeading) {
            if demoReady { ReadyMarker() }
        }
        .alert(pending.count > 1 ? Text("不要這 \(pending.count) 張作品？") : Text("不要這張作品？"),
               isPresented: $confirmDiscardPending) {
            Button(role: .destructive) {
                app.discardPending(context: modelContext)
            } label: {
                Text(pending.count > 1 ? "全部不要" as LocalizedStringKey : "不要了")
            }
            Button(role: .cancel) {} label: { Text("取消") }
        } message: {
            Text(pending.count > 1 ? "這 \(pending.count) 張會從 App 裡刪掉，不會存到手機。" as LocalizedStringKey
                 : "這張會從 App 裡刪掉，不會存到手機。")
        }
    }

    private var demoReady: Bool {
        if DemoMode.scene("home-empty") { return SamplePhotos.shared.isSettled }
        if DemoMode.scene("success", "milestone") { return app.toast != nil && museum.allSatisfy { $0.thumbnailData != nil } && museum.count >= 6 }
        if DemoMode.scene("home-full", "pending") { return museum.count >= 6 && museum.allSatisfy { $0.thumbnailData != nil } }
        return false
    }

    // MARK: Header

    /// Phone: one row — the magnets, who new works go to, Settings (top-right, iOS convention). Siblings in one HStack,
    /// so the title can never sit on top of the button.
    private var header: some View {
        VStack(alignment: .leading, spacing: Space.xs) {
            HStack(alignment: .center, spacing: Space.xs) {
                HomeTitleRow(children: children)
                settingsButton(size: Self.titleRow)
            }
            if showsPrivacyLine { privacyLine(font: .fmCaption()) }
        }
        .padding(.horizontal, Metrics.gutter + 2)
    }

    /// Only while the fridge is empty: a parent opening the app for the first time should see it; once there are works the
    /// room is theirs (Settings › 關於 and › iCloud 同步 say the same).
    private var showsPrivacyLine: Bool { museum.isEmpty }

    /// iPad: one row — the big wordmark (on an empty fridge with the privacy line under it) on the left, 拍給 and Settings
    /// on the right.
    private var padHeader: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                MagnetWordmark(size: padSizes.wordmark)
                if showsPrivacyLine { privacyLine(font: .fmCallout()) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            CaptureChildMenu(style: .pad)
            settingsButton(size: 56)
        }
        .padding(.top, padSizes.headerTop)
        .padding(.horizontal, Self.padSideMargin + 4)
    }

    private func settingsButton(size: CGFloat) -> some View {
        Button(action: showSettings) {
            Image(systemName: "gearshape")
                .font(.system(size: size * 0.41, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: size, height: size)
                .background(Circle().fill(Palette.surface))
                .overlay(Circle().strokeBorder(Palette.line, lineWidth: Border.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.lift)
        .accessibilityLabel(Text("設定"))
    }

    private func privacyLine(font: Font) -> some View {
        Label {
            // With iCloud sync on this session, "never uploaded" would no longer be true.
            let line = app.sync.isActive ? String(localized: "照片只在手機上處理，作品存在你自己的 iCloud")
                                         : String(localized: "照片只在這支手機上處理，不會上傳")
            // One line: a point smaller if that does it (English on an iPhone SE left 「uploaded」 alone); otherwise after
            // the first clause (Japanese), otherwise as it comes.
            ViewThatFits(in: .horizontal) {
                Text(verbatim: line).lineLimit(1)
                Text(verbatim: line).font(.fmCaption2()).lineLimit(1)
                Text(verbatim: CJKType.breakAfterFirstClause(line)).fixedSize()
                Text(verbatim: line).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: line))
        } icon: {
            Image(systemName: app.sync.isActive ? "icloud" : "lock")
        }
        .font(font)
        .foregroundStyle(Palette.muted)
        .labelStyle(TightLabelStyle())
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Freezer — Bibi + quota bubble

    private var bibiFace: String {
        if app.toast?.isCelebration == true { return "bibi-face-joy" }
        if app.store.isOut(app.captureKind) { return "bibi-face-hope" }
        return "bibi-face-smile"
    }

    private var freezer: some View {
        // Accessibility text sizes: a smaller face, so the words get the room, and they may break anywhere (kept together,
        // 「1 張畫作喔！」 is wider than the bubble and fell apart letter by letter).
        let large = dynamicTypeSize.isAccessibilitySize
        let words = app.store.bubbleText(for: app.captureKind)
        return HStack(spacing: isTight ? Space.xs : Space.s) {
            Image(bibiFace)
                .resizable()
                .scaledToFit()
                .frame(width: large ? 84 : isTight ? 96 : 116)
                .padding(.leading, large ? 14 : 20)
                .accessibilityHidden(true)
                .animation(.easeInOut(duration: 0.2), value: bibiFace)
            // UI polish 12/31: 「收 1 張」 stays on one line (CJKType.bindNumbers); VoiceOver gets the plain text.
            // Round 3: the number lets go of the word before it and keeps the words after it —
            // 「今天還能再收／1 張畫作喔！」. Round 4: every line breaks between phrases (StoreBridge.bubbleLine).
            // On a short phone a smaller face, words a point smaller and 8 pt wider: English and Japanese took a third line
            // there, which cost the works below 20 pt.
            Text(verbatim: large ? words : app.store.bubbleLine(for: app.captureKind))
                .font(isTight ? .fmSubhead(true) : .fmCallout(true))
                .foregroundStyle(Palette.bubbleInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 26)
                .padding(.trailing, isTight ? Space.s : Space.m)
                .padding(.vertical, 12)
                // On a phone the bubble reaches to the handle; in an iPad window it is as wide as its words, next to Bibi.
                .frame(maxWidth: horizontalSizeClass == .regular ? nil : 220, alignment: .leading)
                .background(SpeechBubble().fill(Palette.bubble).elevation(.card))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 36)
                .dynamicTypeSize(...DynamicTypeSize.accessibility3)  // beyond it a long word no longer fits its line
                .accessibilityLabel(Text(verbatim: words))
        }
        .padding(.vertical, 10)
        .frame(minHeight: freezerHeight)
    }

    // MARK: Main door

    /// The phone's main door. PhoneDoorLayout places everything in one pass: the first row ends above the counter, the next
    /// one peeks over it, and nothing shows only its top edge there.
    private var mainDoor: some View {
        // 40 on the right clears the handle.
        PhoneDoorLayout(margins: EdgeInsets(top: isTight ? Space.m : Space.l, leading: Space.m, bottom: Space.xl, trailing: Space.xxxl),
                        columns: phoneColumns, tight: isTight) {
            // The oldest pending capture: 繼續 steps through them in the order they were taken (連拍).
            if let p = pending.last {
                PendingCard(artwork: p, extra: pending.count - 1, resume: resumePending,
                            discard: { confirmDiscardPending = true }, keepAll: keepAllPending)
                    .doorPiece(.note)
            } else if showsBackupCard {
                BackupCard(count: unsaved.count, progress: app.saveAllProgress,
                           saveAll: { Task { await app.backUpAll(context: modelContext) } },
                           later: { withAnimation { app.snoozeBackupReminder() } })
                    .transition(.opacity)
                    .doorPiece(.note)
            }
            if !session.isEmpty {
                workWall(title: String(localized: "這次收的作品"), items: Array(session.prefix(6)), count: session.count)
            } else if !museum.isEmpty {
                workWall(title: String(localized: "最近掛上的"), items: Array(museum.prefix(4)), count: nil)
            } else {
                emptyHeadline.doorPiece(.headline)
                sampleTiles().doorPiece(.samples)   // their photos take the room that is left above the counter
                howToRow.doorPiece(.howTo)
            }
            if !museum.isEmpty {
                museumButton.doorPiece(.museum)
            }
            TipsCard().doorPiece(.tips)
        }
    }

    /// Two prints to a row; one with accessibility text sizes (the placards need the width); four in a narrow iPad window.
    private var phoneColumns: Int {
        if dynamicTypeSize.isAccessibilitySize { return 1 }
        return horizontalSizeClass == .regular ? 4 : 2
    }

    /// The title and the works, as pieces of the phone's main door.
    @ViewBuilder
    private func workWall(title: String, items: [Artwork], count: Int?) -> some View {
        CrayonHeader(title: title, count: count)
            .doorPiece(.title)
        ForEach(items) { a in
            Button { open(.detail(a.id)) } label: {
                FridgeWork(artwork: a, processing: app.processingIDs.contains(a.id))
                    .contentShape(Rectangle())
            }
            .buttonStyle(PaperPressStyle())
            .hoverEffect(.lift)  // iPad pointer
            .doorPiece(.work(aspect: a.aspectRatio))
        }
    }

    // MARK: iPad home (1.4.0)

    private static let magnets = ["mag-tomato", "mag-lemon", "mag-berry", "mag-cloud"]

    private var currentChild: Child? { children.first { $0.id == app.currentChildID } }

    /// The freezer, scaled up: a big Bibi, a bigger bubble right beside him, and the current child's name in magnets by
    /// the handle. Round 3 (P2-1): the bubble used to sit at the far end with a gap after the magnets — a speech bubble
    /// far from whoever speaks. Bubble 12 pt from Bibi (≤ 420 portrait / 520 landscape), ≥ 24 pt to the magnets, the
    /// magnets ≥ 24 pt from the handle. Without a child the right side stays empty.
    private func padFreezer(compact: Bool) -> some View {
        HStack(alignment: .center, spacing: 0) {
            Image(bibiFace)
                .resizable()
                .scaledToFit()
                .frame(width: padSizes.face)
                .padding(.leading, compact ? 40 : 34)
                .accessibilityHidden(true)
                .animation(.easeInOut(duration: 0.2), value: bibiFace)
            Text(verbatim: app.store.bubbleLine(for: app.captureKind))
                .font(.fm(22, bold: true, relativeTo: .title3))   // iPad bubble: bigger than fmCallout on purpose
                .foregroundStyle(Palette.bubbleInk)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 34)
                .padding(.trailing, 22)
                .padding(.vertical, 16)
                .background(SpeechBubble(tail: 16).fill(Palette.bubble).elevation(.card))
                .frame(maxWidth: compact ? 520 : 420, alignment: .leading)
                .padding(.leading, 12)
                .accessibilityLabel(Text(verbatim: app.store.bubbleText(for: app.captureKind)))
            Spacer(minLength: 24)
            if currentChild != nil {
                nameMagnets
                    .padding(.trailing, compact ? 56 : 64)
            } else {
                // Keeps the bubble clear of the handle (18–28 pt in from the edge) on smaller iPads.
                Color.clear.frame(width: 26, height: 1)
            }
        }
        .padding(.vertical, padSizes.freezerMargin)
    }

    /// 拍給 as fridge magnets: the first two characters of the current child's name (nothing when unassigned).
    @ViewBuilder private var nameMagnets: some View {
        if let child = currentChild {
            // Chinese names: the first two characters (小明); other names: the initial (E).
            let name = child.displayName
            let isHan = name.unicodeScalars.first.map { (0x4E00...0x9FFF).contains($0.value) } ?? false
            let letters = isHan ? Array(name.prefix(2)) : Array(name.prefix(1).uppercased())
            let colors = [Palette.red, Palette.blue]
            HStack(spacing: 6) {
                ForEach(Array(letters.enumerated()), id: \.offset) { i, ch in
                    Text(verbatim: String(ch))
                        .font(.fmDisplay(30, relativeTo: .title))
                        .foregroundStyle(Color(0xFFFFFF, 0x1E2340))
                        .frame(width: 50, height: 50)
                        .background {
                            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.black.opacity(0.14)).offset(y: 3)
                            RoundedRectangle(cornerRadius: 11, style: .continuous).fill(colors[i % 2])
                        }
                        .rotationEffect(.degrees(i == 0 ? -6 : 5))
                        .offset(y: i == 0 ? -8 : 6)
                }
            }
            .dynamicTypeSize(.large)   // like the title's magnets, they don't grow with the text
            .accessibilityHidden(true)
        }
    }

    /// The main door on iPad portrait (and the left door in landscape): big prints, then 到美術館 + 拍照小技巧.
    /// The works take the height the rest leaves (PadDoorLayout), so the fridge ends at the counter.
    private func padMainDoor(museumPane: Bool) -> some View {
        PadDoorLayout(gap: padSizes.doorGap, closedFoot: closedFoot) {
            if let p = pending.last {
                PendingCard(artwork: p, extra: pending.count - 1, resume: resumePending,
                            discard: { confirmDiscardPending = true }, keepAll: keepAllPending)
                    .padDoorPiece(.note)
            } else if showsBackupCard {
                BackupCard(count: unsaved.count, progress: app.saveAllProgress,
                           saveAll: { Task { await app.backUpAll(context: modelContext) } },
                           later: { withAnimation { app.snoozeBackupReminder() } })
                    .transition(.opacity)
                    .padDoorPiece(.note)
            }
            Group {
                if !session.isEmpty {
                    padWall(title: String(localized: "這次收的作品"), items: session, count: session.count)
                } else if !museum.isEmpty && !museumPane {
                    padWall(title: String(localized: "最近掛上的"), items: museum, count: nil)
                } else if !museum.isEmpty {
                    padWall(title: String(localized: "這次收的作品"), items: [], count: nil)
                } else {
                    // Centred in the tall iPad door: the extra height goes above and below, not all under the tips card.
                    emptyFridge
                        .frame(maxHeight: .infinity, alignment: .center)
                }
            }
            .padDoorPiece(.works)
            if !museumPane {
                HStack(alignment: .top, spacing: PadWallPlan.gap) {  // under the two columns of prints
                    if !museum.isEmpty {
                        museumButton
                    }
                    TipsCard().frame(maxWidth: .infinity)
                }
                .padDoorPiece(.foot)
            }
        }
        .padding(.leading, 34)
        .padding(.trailing, 50)
        .padding(.vertical, padSizes.doorMargin)
    }

    /// Big prints by count: 1 → one big print and a dashed slot for the next; 2 → two big prints side by side;
    /// 3+ → the newest as the hero and the next four small (the rest wait in the museum).
    /// Round 4: the prints hug their artworks and take the height the door has left, so the fridge stays on one screen
    /// (PadWallLayout). On a 13-inch iPad that is 480 pt of artwork upright (was 440) and about 360 sideways (was 300).
    private func padWall(title: String, items: [Artwork], count: Int?) -> some View {
        VStack(alignment: .leading, spacing: padSizes.titleGap) {
            CrayonHeader(title: title, count: count, size: padSizes.title)
            PadWallLayout(tallest: pad == .landscape ? 380 : 480, shortest: pad == .landscape ? 120 : 220) {
                ForEach(items.prefix(items.count > 2 ? 1 : 2)) { bigWork($0).wallPiece(.big(aspect: $0.aspectRatio)) }
                if items.count < 2 { nextSlot.wallPiece(.slot) }
                if items.count > 2 {
                    ForEach(Array(items.dropFirst().prefix(4).enumerated()), id: \.element.id) { i, a in
                        // Landscape is short: the small prints drop their placards so the door fits.
                        smallWork(a, magnet: Self.magnets[i % Self.magnets.count], placard: pad != .landscape)
                            .wallPiece(.small)
                    }
                }
            }
        }
    }

    private func bigWork(_ a: Artwork) -> some View {
        Button { open(.detail(a.id)) } label: {
            FridgeWork(artwork: a, processing: app.processingIDs.contains(a.id), compactPlacard: false,
                       placardLeast: 200 * textScale)
                .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle())
        .hoverEffect(.lift)
    }

    private func smallWork(_ a: Artwork, magnet: String, placard: Bool = true) -> some View {
        Button { open(.detail(a.id)) } label: {
            FridgeWork(artwork: a, processing: app.processingIDs.contains(a.id), showsPlacard: placard, magnet: magnet,
                       placardLeast: 122 * textScale)
                .contentShape(Rectangle())
        }
        .buttonStyle(PaperPressStyle())
        .hoverEffect(.lift)
    }

    /// The empty spot next to a lone print, as tall as its paper: 下一張貼這裡 (opens the camera).
    private var nextSlot: some View {
        Button { showCamera = true } label: {
            VStack(spacing: 10) {
                Image(systemName: "plus").font(.system(size: 34, weight: .semibold))
                Text("下一張貼這裡").font(.fmTitle)
                Text("點這裡拍下一張").font(.fmSubhead())
            }
            .foregroundStyle(Palette.doorMuted)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Palette.doorMuted.opacity(0.55), style: StrokeStyle(lineWidth: 3, dash: [12, 9]))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .hoverEffect(.highlight)
    }

    /// 到美術館看全部 N 件 (phone and iPad).
    private var museumButton: some View {
        let large = dynamicTypeSize.isAccessibilitySize   // two lines rather than 「到美術館看全…」
        return Button { open(.museum) } label: {
            HStack(spacing: 8) {
                Image(systemName: "building.columns")
                Text("到美術館看全部 \(museum.count) 件")
                    .lineLimit(large ? 2 : 1)
                    .minimumScaleFactor(large ? 0.6 : 0.8)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold))
            }
        }
        .buttonStyle(SecondaryCapsuleStyle())
        .hoverEffect(.lift)
    }

    /// iPad landscape: a French-door fridge. Freezer across the top; this session on the left door (60 %), the
    /// current child's museum on the right door (40 %).
    private var padDoubleFridge: some View {
        let rightWidth = max(320, (homeSize.width - Self.padSideMargin * 2) * 0.4)
        return VStack(spacing: 7) {
            padFreezer(compact: true)
                .frame(maxWidth: .infinity)
                .background(DoorSurface(top: 40, bottom: 12, handleHeight: 50, castsGapShadow: true))
            HStack(alignment: .top, spacing: 10) {
                // Round 3 (P1-1): the left door draws no side panel towards the seam (it showed at the seam's ends as a
                // step) and both inner lower corners are 12, so the 10 pt seam is one clean channel onto the cabinet.
                padMainDoor(museumPane: true)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .background(DoorSurface(top: 12, bottom: 40, handleHeight: 120, sideOffset: CGSize(width: 0, height: 4),
                                            bottomTrailing: 12))
                museumDoor
                    .frame(width: rightWidth)
                    .frame(maxHeight: .infinity, alignment: .top)
                    .background(DoorSurface(top: 12, bottom: 40, handleHeight: 120, bottomLeading: 12))
            }
        }
        // The cabinet behind all three doors (the seams show it, not the wall). It reaches the bottom of the doors' side
        // panels (`sideOffset` 4 pt down), so the seam between the lower doors runs onto the counter with no wall wedge.
        .background { FridgeCabinet().padding(1.5).padding(.bottom, -5.5) }
        .padding(.trailing, 10)
        .overlay(alignment: .topLeading) {
            Image("fridge-bow").resizable().scaledToFit().frame(width: 44).offset(x: 10, y: -12)
                .accessibilityHidden(true)
        }
    }

    /// The right door: 小明的美術館 · N 件, the six newest prints, then 到美術館 and 拍照小技巧.
    private var museumDoor: some View {
        let mine = currentChild.map { c in museum.filter { $0.child?.id == c.id } } ?? museum
        let items = mine.isEmpty ? museum : mine
        let title = (currentChild != nil && !mine.isEmpty) ? String(localized: "\(currentChild!.displayName)的美術館")
                                                         : String(localized: "美術館")
        return VStack(alignment: .leading, spacing: padSizes.titleGap) {
            CrayonHeader(title: title, count: items.count, size: padSizes.title - 4)
            if items.isEmpty {
                // In the middle of the door, not a small line under the title over a bare one.
                VStack(spacing: Space.s) {
                    Image(colorScheme == .dark ? "bibi-sleep" : "bibi-empty")
                        .resizable().scaledToFit().frame(height: padSizes.largeTiles ? 120 : 88)
                        .accessibilityHidden(true)
                    Text("收進美術館的作品，會掛在這扇門上。")
                        .font(padSizes.largeTiles ? .fmBody() : .fmCallout())
                        .foregroundStyle(Palette.doorMuted)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                PrintGridLayout(columns: 3) {
                    ForEach(Array(items.prefix(6).enumerated()), id: \.element.id) { i, a in
                        smallWork(a, magnet: Self.magnets[i % Self.magnets.count], placard: false)
                    }
                }
                museumButton
            }
        }
        .padding(.leading, 26)
        .padding(.trailing, 44)
        .padding(.vertical, padSizes.doorMargin)
    }

    /// The empty iPad door: headline, the 看範例 tiles (their photos as tall as the door has room for), the how-to with
    /// Bibi. (The phone hangs the same three on PhoneDoorLayout, so they fit above the counter.)
    private var emptyFridge: some View {
        VStack(spacing: 12) {
            emptyHeadline
            sampleTiles(tallest: SampleStrip.padTallest, large: padSizes.largeTiles)
                .padding(.top, Space.m)
            howToRow
                .padding(.top, Space.s)
        }
        .frame(maxWidth: .infinity)
    }

    private var emptyHeadline: some View {
        let headline = String(localized: "冰箱還空空的，拍第一張作品掛上來吧")
        // One line when it fits (iPad: also a little smaller — English left 「it up!」 alone); otherwise break after the
        // first clause, so no character is left alone on the second line (UI polish 12/31: the 18 pt token moved 「來」 up
        // and left 「吧」 alone).
        return ViewThatFits(in: .horizontal) {
            Text(verbatim: headline).lineLimit(1)
            if pad != nil {
                Text(verbatim: headline).font(.fmDisplay(padSizes.title * 0.84, relativeTo: .title)).lineLimit(1)
            }
            Text(verbatim: CJKType.breakAfterFirstClause(headline))
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(pad == nil ? .fmHeadlineD : .fmDisplay(padSizes.title, relativeTo: .title))  // iPad: the door titles' size
        .foregroundStyle(Palette.doorInk)
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: headline))
    }

    /// Side by side, equally tall: their photos share the height the tiles are offered, the words below keep theirs.
    private func sampleTiles(tallest: CGFloat = SampleStrip.tallest, large: Bool = false) -> some View {
        HStack(alignment: .top, spacing: large ? PadWallPlan.gap : Space.s) {
            SampleTile(kind: .flat, tallest: tallest, large: large) { openSample(.flat) }
            SampleTile(kind: .craft, tallest: tallest, large: large) { openSample(.craft) }
        }
    }

    private var howToRow: some View {
        let large = pad != nil && padSizes.largeTiles
        return HStack(alignment: .center, spacing: large ? Space.m : pad == nil ? Space.xs : 10) {
            Image(colorScheme == .dark ? "bibi-sleep" : "bibi-empty")
                .resizable().scaledToFit().frame(height: large ? 88 : 64)
                // Phone: without the picture's empty margin Bibi stands under the tile's edge, and the words get 12 pt more
                // (English left 「here.」 alone on a fourth line).
                .padding(.leading, pad == nil ? -10 : 0)
                .accessibilityHidden(true)
            // Round 4: between its clauses; Japanese as in round 3 (T6): a quoted name never splits across two lines.
            ClauseText(String(localized: "按下方快門拍一張。整理好按「收進這次」，作品就會掛在這裡。"), japanese: .wrapsKeepingQuotes)
                .font(pad == nil ? .fmFootnote() : large ? .fmBody() : .fmCallout())
                .foregroundStyle(Palette.doorMuted)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: pad == nil ? .infinity : nil, alignment: .leading)  // iPad: Bibi and the words in the middle
        }
    }

    // MARK: Actions

    private func openSample(_ kind: ArtworkKind) {
        if let a = app.openSample(kind, context: modelContext) { open(.edit(a.id)) }
    }

    /// 繼續: opens the oldest pending capture; with several, the editor steps on to the next after each one.
    private func resumePending() {
        if let id = app.startPendingWalk(context: modelContext) { open(.edit(id)) }
    }

    /// 全部收進: keeps every pending capture (unassigned ones go to the current capture child); stops at the paywall.
    private func keepAllPending() {
        let child = app.currentChildID.flatMap { id in try? modelContext.fetch(FetchDescriptor<Child>(predicate: #Predicate { $0.id == id })).first }
        app.keepAllPending(child: child, context: modelContext)
    }

    private func importItems(_ items: [PhotosPickerItem]) async {
        pickerItems = []
        var first: UUID?
        var failed = 0
        let child = app.currentChildID.flatMap { id in try? modelContext.fetch(FetchDescriptor<Child>(predicate: #Predicate { $0.id == id })).first }
        // Hold background exports while the photos load (can take a while from iCloud); the first one opens in the
        // editor and the rest are processed after it closes.
        app.beginImport()
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self), UIImage(data: data) != nil {
                let date = ImageMetadata.captureDate(of: data) ?? Date()
                let a = app.ingest(data, kind: app.captureKind, child: child, capturedAt: date, context: modelContext)
                if first == nil { first = a.id }
            } else {
                failed += 1
            }
        }
        app.endImport(opening: first, context: modelContext)
        if failed > 0 { app.show(String(localized: "這張照片打不開，請換一張再試一次。"), style: .problem) }
        if let first { open(.edit(first)) }
    }
}

struct TightLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            configuration.icon
            configuration.title
        }
    }
}

extension Bundle {
    var shortVersion: String { (infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0" }
    var buildNumber: String { (infoDictionary?["CFBundleVersion"] as? String) ?? "1" }
    /// NSHumanReadableCopyright (single source: APP_COPYRIGHT in project.yml).
    var copyright: String { (infoDictionary?["NSHumanReadableCopyright"] as? String) ?? String(localized: "copyright.fallback") }
}

/// A finished work on the fridge door: the print, hugging its artwork, over its placard (WorkCellLayout; the door or the
/// wall it hangs on offers how tall the artwork may be).
struct FridgeWork: View {
    let artwork: Artwork
    var processing = false
    /// iPad home (1.4.0): big prints with a bigger placard, or small ones held by a fruit magnet.
    var compactPlacard = true
    var showsPlacard = true
    var magnet: String? = nil
    /// The placard is as wide as the print, but at least this; nil (phone): at least as wide as its words (WorkCellLayout).
    var placardLeast: CGFloat? = nil

    /// Drawings hang by tape; a craft — a photo of a thing — by a face magnet, always the same one.
    private var holder: String? {
        if let magnet { return magnet }
        guard artwork.kind == .craft else { return nil }
        let faces = ["mag-berry", "mag-cloud", "mag-lemon", "mag-tomato"]
        return faces[Int((wobble(artwork.id, salt: 11) + 1) * 1.999)]
    }

    var body: some View {
        let card = WorkCellLayout(aspect: artwork.aspectRatio, gap: compactPlacard ? PhoneDoorPlan.placardGap : Space.m,
                                  placardLeast: placardLeast) {
            // Round 4: hung almost straight, with less tape: the artwork fills its paper now.
            HungPrint(id: artwork.id, tilt: 1.2, magnet: holder, tapeWidth: compactPlacard ? 62 : 86,
                      magnetWidth: compactPlacard ? 28 : 36) {
                FridgeArtworkImage(artwork: artwork)
                    .aspectRatio(artwork.aspectRatio, contentMode: .fit)
            }
            .overlay(alignment: .bottomTrailing) {
                if processing { ProgressView().padding(10) }
            }
            if showsPlacard { Placard(onFridge: artwork, compact: compactPlacard) }
        }
        // Without a placard (small prints on the iPad home) VoiceOver still needs the artwork's name.
        if showsPlacard {
            card.accessibilityElement(children: .combine)
        } else {
            card.accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: artwork.placardTitle))
        }
    }
}

/// The artwork on a fridge print: its thumbnail (480 px) at once. Round 4's prints are bigger than that — 561 px on a
/// phone, 843 for a single work, 960 on an iPad, where the lines looked soft — so a decode at the print's own size takes
/// its place when it is ready (in the background, like the museum's 大圖). Same shape: nothing moves.
private struct FridgeArtworkImage: View {
    let artwork: Artwork
    @Environment(\.displayScale) private var displayScale
    /// Measured from the print, used for nothing but the decode.
    @State private var pixels = 0
    @State private var sharp: Sharp?

    private struct Sharp {
        var version: Int
        var image: UIImage
    }

    private struct Need: Equatable {
        var version: Int
        var pixels: Int
    }

    var body: some View {
        let scale = displayScale
        Group {
            if let sharp, sharp.version == artwork.renderVersion {
                Image(uiImage: sharp.image).resizable().scaledToFit()
            } else {
                ArtworkImage(artwork: artwork)
            }
        }
        .onGeometryChange(for: Int.self) { PrintFit.pixels(for: $0.size, scale: scale) } action: { pixels = $0 }
        .task(id: Need(version: artwork.renderVersion, pixels: pixels)) {
            let version = artwork.renderVersion
            guard pixels > 0 else { sharp = nil; return }
            if MuseumImageLoader.shared.cached(artwork, maxPixel: pixels) == nil {
                // The first drawing goes first; then the file (not there yet on a device iCloud is still filling).
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled, AppModel.isAlive(artwork), artwork.renderedImageData != nil else { return }
            }
            let image = await MuseumImageLoader.shared.image(for: artwork, maxPixel: pixels)
            if let image, !Task.isCancelled { sharp = Sharp(version: version, image: image) }
        }
    }
}

/// Thumbnail (or rendered image) of an artwork, filling its frame.
struct ArtworkImage: View {
    let artwork: Artwork

    var body: some View {
        if let img = ThumbnailCache.shared.image(for: artwork) {
            Image(uiImage: img).resizable().scaledToFit()
        } else if artwork.processingState == .failed {
            Image("bibi-oops").resizable().scaledToFit().padding(20).background(Palette.surface2)
        } else {
            // Round 3 (P2-7): while it loads, a blank sheet of paper (white, a dashed margin) instead of a beige block.
            Rectangle().fill(Palette.print)
                .overlay {
                    Rectangle()
                        .strokeBorder(Palette.cardLine, style: StrokeStyle(lineWidth: Border.hairline, dash: Border.dash))
                        .padding(10)
                }
                .overlay(ProgressView().tint(Palette.faint))
        }
    }
}

extension Artwork {
    /// Width / height of the finished image (for layout before the thumbnail decodes).
    var aspectRatio: CGFloat {
        guard pixelWidth > 0, pixelHeight > 0 else { return 0.75 }
        return CGFloat(pixelWidth) / CGFloat(pixelHeight)
    }
}

/// 上一張還沒收進 — a sticky note with tape, so a captured-but-not-kept artwork is never forgotten.
struct PendingCard: View {
    let artwork: Artwork
    var extra: Int = 0
    let resume: () -> Void
    /// 不要了 / 全部不要 (HomeView asks first).
    let discard: () -> Void
    /// 全部收進 (shown when more than one capture is pending).
    let keepAll: () -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        // Accessibility text sizes: the little print stands over the words, which then have the whole width
        // (「上一張／還沒收／進」 beside it).
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
                                                         : AnyLayout(HStackLayout(alignment: .center, spacing: 14))
        layout {
            // Its little print hugs the artwork as well (round 4); the text keeps its place whatever the shape.
            let photo = PrintFit.artwork(aspect: artwork.aspectRatio, width: 64, cap: 76)
            ArtworkImage(artwork: artwork)
                .frame(width: photo.width, height: photo.height)
                .padding(4)
                .background(Palette.print)
                .rotationEffect(.degrees(-4))
                .elevation(.printSmall)
                .frame(width: 72)
            VStack(alignment: .leading, spacing: 4) {
                Text(extra > 0 ? "還有 \(extra + 1) 張還沒收進" as LocalizedStringKey : "上一張還沒收進")
                    .font(.fmBody(true))
                    .foregroundStyle(Palette.noteInk)
                // Round 3 (T6): one line when it fits, otherwise after the first clause (not 「…才／不會不見」).
                ClauseText(String(localized: "存到手機或收進這次，才不會不見"))
                    .font(.fmFootnote())
                    .foregroundStyle(Palette.noteInk.opacity(0.8))
                // Side by side when they fit; stacked on narrow phones / long English labels. (The pills carry 4 pt of
                // tap area above and below — CardPillStyle — which is the gap above and between them.)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        resumeButton
                        if extra > 0 { keepAllButton }
                        discardButton
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        resumeButton
                        if extra > 0 { keepAllButton }
                        discardButton
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(14)
        // Round 3 (P2-5): paper — a little lighter at the top by day, and its lower corners lift like the prints'.
        .background(
            Rectangle()
                .fill(LinearGradient(colors: [PaperFinish.noteTop, Palette.note], startPoint: .top, endPoint: .bottom))
                .modifier(PaperLift())
        )
        .rotationEffect(.degrees(-0.8))
        .overlay(alignment: .topTrailing) { Tape(style: .check, width: 96, angle: 4).offset(x: -24, y: -10) }
        // .contain (not .combine) so VoiceOver can reach 繼續 and 不要了 separately.
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("還沒收進的作品"))
    }

    private var resumeButton: some View {
        Button(action: resume) { Text("繼續") }
            .buttonStyle(CardPillStyle(look: .filled(Palette.noteAction, ink: .white)))
    }

    private var keepAllButton: some View {
        Button(action: keepAll) { Text("全部收進") }
            .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
    }

    private var discardButton: some View {
        Button(action: discard) {
            Text(extra > 0 ? "全部不要" as LocalizedStringKey : "不要了")
        }
        .buttonStyle(CardPillStyle(look: .outlined(Palette.noteInk, fill: nil)))
    }
}

/// 備份提醒 — a cream card: 還有 N 張只在 App 裡, with 全部存到照片 / 之後再說. Shows progress while saving.
struct BackupCard: View {
    let count: Int
    var progress: AppModel.SaveAllProgress?
    let saveAll: () -> Void
    let later: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                Image("bibi-think").resizable().scaledToFit().frame(width: 46, height: 46)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text("還有 \(count) 張只在 App 裡")
                        .font(.fmBody(true))
                        .foregroundStyle(Palette.cardInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("存到照片，手機換了也不怕")
                        .font(.fmFootnote())
                        .foregroundStyle(Palette.cardMuted)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            if let progress {
                HStack(spacing: 10) {
                    ProgressView(value: Double(progress.done), total: Double(max(progress.total, 1)))
                        .tint(Palette.teal)
                    Text("正在存到照片… \(progress.done)／\(progress.total)")
                        .font(.fmCaption(true))
                        .foregroundStyle(Palette.cardMuted)
                        .monospacedDigit()
                        .fixedSize()
                }
                .accessibilityElement(children: .combine)
            } else {
                // Side by side when they fit; stacked on narrow phones / large text (the pills' own 4 pt tap margins
                // are the gap).
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        saveButton
                        laterButton
                    }
                    VStack(alignment: .leading, spacing: 0) {
                        saveButton
                        laterButton
                    }
                }
            }
        }
        .padding(Space.card)
        .paperCard()
        .overlay(alignment: .topTrailing) { Tape(style: .mint, width: 74, angle: 5).offset(x: -24, y: -10) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("備份提醒"))
    }

    private var saveButton: some View {
        Button(action: saveAll) {
            Label {
                Text("全部存到照片").lineLimit(1)
            } icon: {
                Image(systemName: "square.and.arrow.down")
            }
            .labelStyle(TightLabelStyle())
        }
        .buttonStyle(CardPillStyle(look: .filled(Palette.teal)))
        .accessibilityHint(Text("存到照片，手機換了也不怕"))
    }

    private var laterButton: some View {
        Button(action: later) { Text("之後再說") }
            .buttonStyle(CardPillStyle(look: .outlined(Palette.cardInk, fill: nil)))
    }
}

/// 看範例畫作 / 看範例勞作 — a cream tile with a face magnet.
/// Round 3 (P2-4, to show the owner first): the sample photo itself as a header strip (the bundled sample drawing /
/// craft, approved for public use 10/28 — not new art), as tall as there is room for (SampleStrip: 48–112 pt on iPhone,
/// 120–280 on iPad); decoded once (SamplePhotos).
struct SampleTile: View {
    let kind: ArtworkKind
    /// How tall the photo may get; it takes what the tile is offered beyond its words.
    var tallest: CGFloat = SampleStrip.tallest
    /// iPad: the words a size up, with the photo.
    var large = false
    let action: () -> Void

    var body: some View {
        let photos = SamplePhotos.shared   // round 4: decoded off the main thread; until then the strip is surface2
        let missing = photos.isMissing(kind)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 0) {
                if !missing {
                    // Inside the card's 1 pt edge, concentric with its 16 pt corners.
                    Rectangle().fill(Palette.surface2)
                        .frame(minHeight: SampleStrip.least, idealHeight: SampleStrip.usual, maxHeight: tallest)
                        .frame(maxWidth: .infinity)
                        .overlay {
                            if let photo = photos.image(kind) {
                                // Taller than the strip: what is clipped off must not take taps either.
                                Image(uiImage: photo).resizable().scaledToFill().allowsHitTesting(false)
                            }
                        }
                        .clipShape(UnevenRoundedRectangle(topLeadingRadius: Radius.m - 1, topTrailingRadius: Radius.m - 1,
                                                          style: .continuous))
                        .overlay(alignment: .bottom) { Rectangle().fill(Palette.cardLine).frame(height: 1) }
                        .padding([.top, .horizontal], 1)
                        .accessibilityHidden(true)
                }
                // As tall as the longer of the two tiles' words, so both photos end on one line, and both links.
                ZStack(alignment: .topLeading) {
                    words(.flat).hidden()
                    words(.craft).hidden()
                }
                .fixedSize(horizontal: false, vertical: true)
                .overlay(alignment: .topLeading) { words(kind) }
                // Chinese: 8 on the trailing side (round 4), so on a 375 pt phone 「AI 去掉桌面，換上」 still fits its line,
                // as it did before the comma was full width.
                .padding(large ? Space.m : 12)
                .padding(.trailing, AppLanguage.isChinese && !large ? -4 : 0)
                .padding(.top, missing ? 8 : 0)
            }
            .paperCard()
            .overlay(alignment: .topTrailing) {
                Image(kind == .flat ? "mag-cloud" : "mag-berry").resizable().scaledToFit().frame(width: large ? 46 : 36)
                    .offset(x: 6, y: large ? -20 : -16)
            }
        }
        .buttonStyle(.plain)
        .task { await photos.load(kind) }
    }

    private func words(_ kind: ArtworkKind) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: kind.longTitle).font(large ? .fmTitle : .fmHeadlineD).foregroundStyle(Palette.cardInk)
            // Round 3 (T6): one line when it fits, otherwise after the first clause (not 「拉／正」).
            ClauseText(kind == .flat ? String(localized: "找出紙張四角，拉正、修平光線")
                                     : String(localized: "AI 去掉桌面，換上乾淨背景和陰影"))
                .font(large ? .fmSubhead() : .fmCaption()).foregroundStyle(Palette.cardMuted)
            Spacer(minLength: 10)
            HStack(spacing: 4) {
                Text(kind == .flat ? "看範例畫作" as LocalizedStringKey : "看範例勞作")
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
            }
            .font(large ? .fmSubhead(true) : .fmCaption(true))
            .foregroundStyle(Palette.color(for: kind))
            .environment(\.colorScheme, .light)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// The bundled sample photos for the 看範例 tiles, decoded once (ImageIO, `pixels`) — in the background (round 4: two
/// JPEGs on the main thread held up the first drawing of the empty fridge, a new parent's first screen).
@MainActor
@Observable
final class SamplePhotos {
    static let shared = SamplePhotos()
    /// What they (3 : 4) are decoded at: an iPad's tile is up to 411 pt wide.
    private static var pixels: Int { UIDevice.current.userInterfaceIdiom == .pad ? 1100 : 480 }

    private var images: [ArtworkKind: UIImage] = [:]
    private var missing: Set<ArtworkKind> = []
    private var started: Set<ArtworkKind> = []

    /// nil until `load` has finished (or when the file can't be read: `isMissing`).
    func image(_ kind: ArtworkKind) -> UIImage? { images[kind] }

    /// The file couldn't be read: the tile goes without its strip.
    func isMissing(_ kind: ArtworkKind) -> Bool { missing.contains(kind) }

    /// Nothing left to wait for (the screenshots' ready marker).
    var isSettled: Bool { ArtworkKind.allCases.allSatisfy { images[$0] != nil || missing.contains($0) } }

    func load(_ kind: ArtworkKind) async {
        guard started.insert(kind).inserted else { return }
        let name = kind == .flat ? "sample-flat" : "sample-craft"
        let pixels = Self.pixels
        let decoded = await Task.detached(priority: .userInitiated) { () -> RenderedImage? in
            guard let url = Bundle.main.url(forResource: name, withExtension: "jpg"),
                  let data = try? Data(contentsOf: url) else { return nil }
            return ImageMetadata.uprightThumbnail(of: data, maxPixelSize: pixels).map { RenderedImage(cgImage: $0) }
        }.value
        if let decoded {
            images[kind] = UIImage(cgImage: decoded.cgImage)
        } else {
            missing.insert(kind)
        }
    }
}

/// A Chinese / Japanese text that may need a second line (round 3, T6): one line when it fits; otherwise broken between
/// its clauses when every line then fits; otherwise wrapped. English: one line or wrapped, as usual. VoiceOver reads the
/// text once, as written.
/// Round 4, Chinese only: every way to break between clauses is tried, the fewest and most even lines first
/// (`CJKType.clauseBreaks`), and a text that still has to wrap keeps its numbers, names, words and last characters
/// together (`CJKType.wrapping`), so nothing is left alone on the last line.
struct ClauseText: View {
    /// What Japanese does with a text that needs a second line: what it did before round 4, text by text.
    enum Japanese {
        /// Breaks after its first clause when both halves fit, else wraps.
        case firstClause
        /// Wraps.
        case wraps
        /// Wraps, but never inside a short quoted name (`CJKType.bindQuoted`).
        case wrapsKeepingQuotes
    }

    let text: String
    private var japanese = Japanese.firstClause
    /// The most lines the wrapped text may take (nil: as many as it needs).
    private var maxLines: Int?
    /// `init(key:)`: what Japanese and English draw.
    private var plain: Text?

    init(_ text: String, japanese: Japanese = .firstClause, maxLines: Int? = nil) {
        self.text = text
        self.japanese = japanese
        self.maxLines = maxLines
    }

    /// A text from the catalog by its key (one without values in it). Japanese and English draw exactly `Text("…")`:
    /// unlike a String it is tagged with its language, which gives Japanese the spacing around Latin letters.
    init(key: String) {
        text = String(localized: String.LocalizationValue(key))
        plain = Text(LocalizedStringKey(key))
    }

    private var breaks: [String] {
        if AppLanguage.isChinese { return CJKType.clauseBreaks(text, maxLines: maxLines ?? 4) }
        return japanese == .firstClause ? [CJKType.breakAfterFirstClause(text)] : []
    }

    /// The last choice: the text as it wraps when none of `breaks` fits.
    private var wrapped: String {
        if AppLanguage.isChinese { return CJKType.wrapping(text) }
        return japanese == .wrapsKeepingQuotes ? CJKType.bindQuoted(text) : text
    }

    var body: some View {
        if let plain, !AppLanguage.isChinese {
            plain
        } else {
            // Finished Texts only, no ForEach and no view of our own: see Text.choices.
            ViewThatFits(in: .horizontal) {
                Text(verbatim: text).lineLimit(1)
                Text.choices(breaks).fixedSize()
                Text(verbatim: wrapped)
                    .lineLimit(maxLines)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: text))
        }
    }
}

/// 拍照小技巧 — a taped cream card that unfolds.
struct TipsCard: View {
    @Environment(AppModel.self) private var app
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(.spring(duration: 0.3)) { expanded.toggle() }
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "lightbulb").foregroundStyle(Palette.teal)
                    Text("拍照小技巧").font(.fmCallout(true)).foregroundStyle(Palette.cardInk)
                    Spacer()
                    Image(systemName: expanded ? "minus" : "plus").font(.system(size: 16, weight: .bold)).foregroundStyle(Palette.green)
                }
                // Round 3 (P2-8): on iPad the closed card is 57 pt, as tall as 到美術館看全部 beside it (54 + its 3 pt base).
                .frame(minHeight: sizeClass == .regular ? 29 : nil)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    tip("拍畫作時盡量讓整張紙入鏡，四周留一點桌面。")
                    tip("拍勞作時放在素色桌面上，四周留空。")
                    tip("光線均勻最好；不用開閃光燈，App 會幫你修平光線。")
                    tip(app.sync.isActive ? "所有處理都在這支手機上完成；作品同步到你自己的 iCloud，開發者看不到。"
                        : "所有處理都在這支手機上完成，不會上傳。")
                }
                .transition(.opacity)
            }
        }
        .padding(Space.card)
        .paperCard()
        .overlay(alignment: .topLeading) { Tape(style: .mint, width: 74, angle: -6).offset(x: 24, y: -10) }
    }

    private func tip(_ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Circle().fill(Palette.teal).frame(width: 6, height: 6)
            ClauseText(key: key).font(.fmFootnote()).foregroundStyle(Palette.cardMuted)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Counter dock

/// The kitchen counter: a wooden edge (cat + crayon cup), the 平面畫作 / 立體勞作 switch, the big shutter,
/// Photos on the left and the museum on the right.
/// UI polish phase 2: a real worktop — a lit wooden edge with grain and a lip shadow, a soft worktop gradient, a shutter
/// set in a groove, square keys on a base, and the cat and crayon cup standing on the counter. Same height as before.
/// Round 4: a bar, so like the system's bars its words stop growing at the largest ordinary text size (at the
/// accessibility sizes it took half the screen and still cut 「平面畫作」 to 「平…」); holding a key shows its name large.
struct CounterDock: View {
    @Binding var kind: ArtworkKind
    var museumThumb: Artwork?
    var museumCount: Int
    var sessionCount: Int
    /// The screen's (0: not known yet).
    var width: CGFloat = 0
    let onPhotos: () -> Void
    let onShutter: () -> Void
    let onMuseum: () -> Void
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// On each side of the counter.
    private static let side: CGFloat = 22
    private static let largestText = DynamicTypeSize.xxxLarge

    /// How the switch fits between the cat and the crayon cup, from the width of its words at this text size.
    private var switchFit: (margin: CGFloat, props: Bool) {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(min(dynamicTypeSize, Self.largestText)))
        let size = UIFontMetrics(forTextStyle: .body).scaledValue(for: 17, compatibleWith: traits)   // KindSwitch: fmBody
        let font = UIFont(name: FMFont.bold, size: size) ?? .boldSystemFont(ofSize: size)
        let words = ArtworkKind.allCases.map { ($0.longTitle as NSString).size(withAttributes: [.font: font]).width.rounded(.up) }
        return SwitchRowFit.make(width: max(width - 2 * Self.side, 0), words: words.reduce(0, +))
    }

    var body: some View {
        let fit = switchFit
        let museumImage = museumThumb.flatMap { ThumbnailCache.shared.image(for: $0) }
        // Round 3 (P2-2): on iPad bigger keys (66, icons 24), and the cat and the crayon cup close to the switch instead
        // of at the far ends of the 640 pt counter. The shutter stays 92 (it is already the centre of attention).
        let regular = sizeClass == .regular
        let iconSize: CGFloat = regular ? 24 : 21
        VStack(spacing: 0) {
            WoodEdge().frame(height: 12)
            VStack(spacing: 10) {
                // The cat and the crayon cup live on the counter itself, beside the switch — never over the fridge
                // door, so they can't cover artworks or placards. Round 4: they leave when the switch's words need the
                // room (SwitchRowFit).
                HStack(alignment: .bottom, spacing: 0) {
                    if fit.props {
                        Image("cat-peek").resizable().scaledToFit().frame(width: 52, height: 34)
                            .background(alignment: .bottom) { ContactShadow(width: 40, height: 5) }
                            .allowsHitTesting(false).accessibilityHidden(true)
                        propSpacer(regular)
                    }
                    KindSwitch(kind: $kind, sidePadding: fit.margin)
                    if fit.props {
                        propSpacer(regular)
                        Image("prop-crayons").resizable().scaledToFit().frame(width: 22, height: 36)
                            .background(alignment: .bottom) { ContactShadow(width: 18, height: 4) }
                            .allowsHitTesting(false).accessibilityHidden(true)
                            .padding(.trailing, 8)
                    }
                }
                HStack(alignment: .center) {
                    SideButton(title: String(localized: "相簿"), action: onPhotos) {
                        Image(systemName: "photo.on.rectangle").font(.system(size: iconSize, weight: .semibold))
                    }
                    Spacer()
                    ShutterButton(highlight: sessionCount > 0, action: onShutter)
                    Spacer()
                    SideButton(title: String(localized: "美術館"), framed: museumImage != nil, action: onMuseum) {
                        if let museumImage {
                            Image(uiImage: museumImage).resizable().scaledToFill()
                        } else {
                            Image(systemName: "building.columns").font(.system(size: iconSize, weight: .semibold))
                        }
                    }
                    .overlay(alignment: .topTrailing) {
                        if museumCount > 0 {
                            // UI polish 12/31: a 2 pt counter-coloured ring, so the badge's edge reads on any thumbnail.
                            Text(verbatim: "\(museumCount)")
                                .font(.fmCaption2(true))
                                .foregroundStyle(Palette.cardInk)
                                .padding(.horizontal, 6)
                                .frame(minWidth: 22, minHeight: 22)
                                .background(Capsule().fill(Palette.yellow))
                                .overlay(Capsule().strokeBorder(Palette.counter, lineWidth: 2))
                                .elevation(.raised)
                                .offset(x: 6, y: -6)
                                .accessibilityHidden(true)
                        }
                    }
                }
            }
            // iPad: the buttons stay within reach of each other instead of sitting in the far corners.
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .padding(.horizontal, Self.side)
            .padding(.top, 8)   // round 3: 8 (was 12), with the phone home's other tightenings
            .padding(.bottom, 4)
            .background(
                LinearGradient(colors: [CounterFinish.topTop, CounterFinish.topBottom], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea(edges: .bottom)
            )
            .overlay(alignment: .top) {
                // The wooden edge's lip, over the worktop.
                LinearGradient(colors: [CounterFinish.lipShadow, CounterFinish.lipShadow.opacity(0)],
                               startPoint: .top, endPoint: .bottom)
                    .frame(height: 6)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .dynamicTypeSize(...Self.largestText)
        .overlay(alignment: .top) {
            // Round 3 (P1-9): the counter stands in front of the fridge — a faint shade on whatever passes just above
            // its edge, instead of a hard cut.
            LinearGradient(colors: [CounterFinish.castShadow.opacity(0), CounterFinish.castShadow],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: 10)
                .offset(y: -10)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    /// Between the switch and the cat / crayon cup: on iPad at most 40 pt, so they stay beside it.
    @ViewBuilder private func propSpacer(_ regular: Bool) -> some View {
        if regular {
            Spacer(minLength: 16).frame(maxWidth: 40)
        } else {
            Spacer(minLength: 4)
        }
    }
}

/// The counter's wooden edge (12 pt): lit from above, with a 1 pt highlight on top and three fixed grain lines.
private struct WoodEdge: View {
    var body: some View {
        LinearGradient(stops: [.init(color: CounterFinish.woodTop, location: 0),
                               .init(color: CounterFinish.woodMid, location: 0.55),
                               .init(color: CounterFinish.woodBottom, location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .overlay {
                Canvas { ctx, size in
                    // Gentle waves (0.6 pt high, 90 pt long), each line its own fixed phase — never random.
                    for (y, phase) in [(3.5, 0.0), (6.0, 2.2), (8.5, 4.1)] as [(CGFloat, CGFloat)] {
                        var path = Path()
                        var x: CGFloat = 0
                        path.move(to: CGPoint(x: 0, y: y + 0.6 * sin(phase)))
                        while x < size.width {
                            x += 3
                            path.addLine(to: CGPoint(x: x, y: y + 0.6 * sin(2 * .pi * x / 90 + phase)))
                        }
                        ctx.stroke(path, with: .color(CounterFinish.woodGrain), lineWidth: 0.75)
                    }
                }
            }
            .overlay(alignment: .top) {
                Rectangle().fill(CounterFinish.woodHighlight).frame(height: 1)
            }
            .accessibilityHidden(true)
    }
}

/// A soft spot where something stands on the worktop.
private struct ContactShadow: View {
    var width: CGFloat
    var height: CGFloat

    var body: some View {
        Ellipse().fill(CounterFinish.contact)
            .frame(width: width, height: height)
            .offset(y: height * 0.3)
    }
}

struct SideButton<Icon: View>: View {
    let title: String
    /// A picture fills the key (the museum's newest print): a thin white mat inside the edge, like a frame.
    var framed = false
    let action: () -> Void
    @ViewBuilder var icon: Icon
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        let regular = sizeClass == .regular
        let side: CGFloat = regular ? 66 : 58
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        Button(action: action) {
            // UI polish phase 2: the round knobs' family — a lit face with a 1 pt edge on a base 2.5 pt below (the base
            // and the press are in KeyPressStyle). Round 3 (P1-4): the edge is `controlEdge` (darker than the face at
            // night, no pale rim).
            icon
                .foregroundStyle(Palette.ink)
                .frame(width: side, height: side)
                .background(shape.fill(LinearGradient(colors: [CounterFinish.keyTop, CounterFinish.keyBottom],
                                                      startPoint: .top, endPoint: .bottom)))
                .clipShape(shape)
                .overlay {
                    if framed {
                        RoundedRectangle(cornerRadius: Radius.m - 1, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.6), lineWidth: 1)
                            .padding(1)
                    }
                }
                .overlay(shape.strokeBorder(Palette.controlEdge, lineWidth: Border.hairline))
        }
        .buttonStyle(KeyPressStyle(title: title, regular: regular))
        .hoverEffect(.lift)  // iPad pointer
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityShowsLargeContentViewer { Text(verbatim: title) }
    }
}

/// The counter's square keys (round 3, P1-5): pressed, the face sinks 1.5 pt into its base (which stays), the key
/// shrinks to 97 % and darkens a touch (easeOut 0.12). Reduce Motion: it only darkens. The name sits under the key
/// (iPad: `fmFootnote`), on one line.
private struct KeyPressStyle: ButtonStyle {
    let title: String
    let regular: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let moves = pressed && !reduceMotion
        let shape = RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
        VStack(spacing: 5) {
            configuration.label
                .offset(y: moves ? 1.5 : 0)
                .background(shape.fill(Palette.surfaceBase).offset(y: 2.5))
                .scaleEffect(moves ? 0.97 : 1)
                .brightness(pressed ? (reduceMotion ? -0.04 : -0.02) : 0)
                .elevation(.raised)
                .animation(.easeOut(duration: 0.12), value: pressed)
            Text(verbatim: title)
                .font(regular ? .fmFootnote(true) : .fmCaption(true))
                .foregroundStyle(Palette.muted)
                .lineLimit(1)
                .minimumScaleFactor(0.7)   // at the largest text size 「Museum」 broke into 「Museu／m」
        }
        .frame(width: regular ? 84 : 72)
        .contentShape(Rectangle())
    }
}

struct ShutterButton: View {
    var highlight = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                // The rim, lit from above, with a crisp edge and (round 3) a light along the inside of its upper half.
                Circle()
                    .fill(LinearGradient(colors: [CounterFinish.shutterRimTop, CounterFinish.shutterRimBottom],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Circle().strokeBorder(CounterFinish.shutterRimEdge, lineWidth: 1))
                    .overlay(
                        Circle().inset(by: 1)
                            .strokeBorder(LinearGradient(stops: [.init(color: CounterFinish.shutterRimLight, location: 0),
                                                                 .init(color: CounterFinish.shutterRimLight.opacity(0), location: 0.5)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    )
                    .frame(width: 92, height: 92)
                    .elevation(.card)
                if highlight {
                    Circle().strokeBorder(Palette.yellow, lineWidth: 4).frame(width: 92, height: 92)
                }
                // The groove the red button sits in (round 3: with a soft inner shadow under its top edge).
                Circle().fill(Elevation.groove(CounterFinish.shutterGroove, radius: 2, y: 1.5)).frame(width: 80, height: 80)
                Circle().fill(Palette.primaryDeep).frame(width: 74, height: 74).offset(y: 3)
                Circle()
                    .fill(RadialGradient(colors: [Palette.primary.mix(with: .white, by: 0.18), Palette.primary,
                                                  Palette.primary.mix(with: Palette.primaryDeep, by: 0.35)],
                                         center: UnitPoint(x: 0.5, y: 0.3), startRadius: 0, endRadius: 46))
                    .overlay {
                        // Round 3 (T2): a soft specular highlight with no edge (was a hard-edged ellipse, like a sticker).
                        // Where it meets the camera glyph it is ≤ 20 %: white on the lightened red stays ~3.9 : 1.
                        let specular = CounterFinish.shutterSpecular
                        Rectangle()
                            .fill(EllipticalGradient(stops: [.init(color: specular, location: 0),
                                                             .init(color: specular.opacity(0.20 / 0.55), location: 0.5),
                                                             .init(color: specular.opacity(0), location: 1)],
                                                     center: .center, startRadiusFraction: 0, endRadiusFraction: 0.5))
                            .frame(width: 58, height: 30)
                            .offset(y: -19)
                    }
                    .overlay {
                        // Light bouncing back along the lower rim: a glazed-porcelain edge.
                        Circle().inset(by: 1)
                            .strokeBorder(LinearGradient(stops: [.init(color: CounterFinish.shutterBounce.opacity(0), location: 0.55),
                                                                 .init(color: CounterFinish.shutterBounce, location: 1)],
                                                         startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                    }
                    .clipShape(Circle())
                    .frame(width: 74, height: 74)
                Image(systemName: "camera.fill").font(.system(size: 27, weight: .semibold))
                    .foregroundStyle(Palette.primaryInk)
                    .elevation(.emboss(CounterFinish.shutterEmboss))
            }
        }
        .buttonStyle(ShutterPressStyle())
        .accessibilityLabel(Text("拍一張作品"))
    }
}

/// Pressed: 94 % and a touch darker (round 3). Reduce Motion: only darker.
struct ShutterPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.94 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
