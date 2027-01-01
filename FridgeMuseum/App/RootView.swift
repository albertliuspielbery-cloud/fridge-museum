import UIKit
import SwiftData
import SwiftUI

enum Route: Hashable {
    case museum
    case detail(UUID)
    case edit(UUID)
}

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @State private var path = NavigationPath()
    @State private var showSettings = false
    /// One-time iCloud sync explanation for Full Version users (CloudSync).
    @State private var showSyncIntro = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The toast banner's bottom edge, from the top of the window, for the fade behind it (P1-6).
    @State private var toastBottom: CGFloat = 0

    var body: some View {
        @Bindable var app = app
        @Bindable var family = app.family
        NavigationStack(path: $path) {
            HomeView(open: open, showSettings: { showSettings = true })
                .inkBackButton()   // iOS 26+: the back chevron in ink, not black (Theme.swift)
                .navigationDestination(for: Route.self) { route in
                    Group {
                        switch route {
                        case .museum:
                            MuseumView(open: open, showSettings: { showSettings = true })
                        case .detail(let id):
                            ArtworkLoader(id: id) { ArtworkDetailView(artwork: $0, open: open) }
                        case .edit(let id):
                            ArtworkLoader(id: id) { EditView(artwork: $0) }
                        }
                    }
                    .inkBackButton()
                }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            if ArchiveStore.isTemporary { TemporaryStoreBanner() }
        }
        .overlay(alignment: .top) {
            ZStack(alignment: .top) {
                if let toast = app.toast {
                    // P1-6 (UI polish round 3): the wall fades in behind the banner, so no half-cut line of text
                    // peeks out under it. Full width, under the banner; it only fades (also with Reduce Motion).
                    // Round 4: not on the phone's home, where the banner covers the freezer door (a celebration) or the
                    // title row (one line of news) whole: nothing is cut, and the wall would fade out half the freezer.
                    if homeSpot == nil {
                        ToastScrim(bannerBottom: toastBottom)
                            .transition(.opacity)
                    }
                    // 1.6: iPad (regular width) keeps the banner at 560 pt, centred; with Reduce Motion it fades in.
                    ToastBanner(toast: toast)
                        .frame(maxWidth: BibiMotion.bannerMaxWidth(regularWidth: horizontalSizeClass == .regular))
                        .padding(.horizontal, 14)
                        .padding(.top, toast.isCelebration ? homeSpot ?? 4 : 4)
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).maxY } action: { toastBottom = $0 }
                        .transition(BibiMotion.bannerSlidesIn(reduceMotion: reduceMotion)
                                    ? AnyTransition.move(edge: .top).combined(with: .opacity) : AnyTransition.opacity)
                        .id(toast.id)
                        .onTapGesture { app.toast = nil }
                }
            }
            // Round 4: between the freezer door and the top of the screen (the home scrolled, another page) the banner
            // glides — the banner only, not the page under it.
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: homeSpot)
        }
        .animation(BibiMotion.bannerSlidesIn(reduceMotion: reduceMotion)
                   ? .spring(duration: 0.35, bounce: 0.3) : .easeInOut(duration: 0.25), value: app.toast)
        .sensoryFeedback(trigger: app.toast) { _, new in
            guard let new else { return nil }
            switch new.style {
            case .hung: return .impact(weight: .light)
            case .problem: return .warning
            case .info: return nil
            }
        }
        .sheet(item: $app.paywall) { request in
            PaywallSheet(request: request)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
        }
        .onboardingTutorial()
        .sheet(isPresented: $showSyncIntro) {
            SyncIntroSheet()
        }
        // 家庭美術館 (1.3.0): an invitation link was opened.
        .sheet(item: $family.invite) { invite in
            FamilyJoinSheet(invite: invite)
        }
        .onChange(of: app.family.notice) { _, notice in
            guard let notice else { return }
            app.family.notice = nil
            app.show(notice.text, seconds: 5)
        }
        .onChange(of: app.family.pendingMessage) { _, message in
            // Settings shows it itself when open.
            guard let message, !showSettings else { return }
            app.family.pendingMessage = nil
            app.show(message, style: .problem, seconds: 6)
        }
        .alert(Text("為每位小朋友建立相簿？"), isPresented: Binding(get: { app.photosPrimer != nil }, set: { if !$0 { app.photosPrimer = nil } }),
               presenting: app.photosPrimer) { primer in
            Button { app.continueSave(after: primer, albums: true, context: modelContext) } label: { Text("建立相簿") }
            Button { app.continueSave(after: primer, albums: false, context: modelContext) } label: { Text("只存到照片") }
            Button(role: .cancel) { app.photosPrimer = nil } label: { Text("取消") }
        } message: { _ in
            Text("要建立「冰箱美術館 – 小明」這樣的相簿，iPhone 會詢問是否允許取用所有照片。App 只會新增作品，不會讀取或上傳你的照片。")
        }
        .alert(Text("沒有照片權限"), isPresented: $app.photosDeniedAlert) {
            Button { openURL(URL(string: UIApplication.openSettingsURLString)!) } label: { Text("打開設定") }
            Button(role: .cancel) {} label: { Text("好") }
        } message: {
            Text("作品還在 App 裡。到「設定 › 冰箱美術館 › 照片」選「僅限加入照片」或「完整取用」，就能存到照片。")
        }
        .onChange(of: app.pendingRoute) { _, route in
            guard let route else { return }
            app.pendingRoute = nil
            path.append(route)
        }
        .onChange(of: app.popToRoot) {
            path = NavigationPath()
        }
        .onChange(of: app.widgetArtworkID) { openWidgetArtwork() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                app.store.refresh()
                if !DemoMode.isActive { app.purgeTrash(context: modelContext) }
            }
            if phase == .background { WidgetSnapshot.shared.flush() }
        }
        .onChange(of: app.store.isPurchased) { offerSyncIntroIfNeeded() }
        .onChange(of: app.paywall) { offerSyncIntroIfNeeded() }
        .onChange(of: showSettings) { offerSyncIntroIfNeeded() }
        .onChange(of: path) { offerSyncIntroIfNeeded() }
        .onChange(of: OnboardingCoordinator.shared.isPresented) { offerSyncIntroIfNeeded() }
        .onChange(of: OnboardingCoordinator.shared.isAddingChild) { offerSyncIntroIfNeeded() }
        .task {
            openWidgetArtwork()
            WidgetSnapshot.shared.start(container: modelContext.container)
            await app.store.load()
            app.processUnfinished(context: modelContext)
            // iCloud: merge duplicates / render synced artworks now and after every import (only when syncing).
            let model = app, context = modelContext
            app.sync.setMaintenance { model.runSyncMaintenance(context: context) }
            offerSyncIntroIfNeeded()
            await DemoMode.prepare(app: app, context: modelContext, path: $path, showSettings: $showSettings)
        }
    }

    /// The phone's home is showing, unscrolled: where its freezer door starts (HomeView.bannerSpot).
    private var homeSpot: CGFloat? { path.isEmpty ? app.homeBannerTop : nil }

    /// Full Version and never asked: explain iCloud sync once, on the home screen with nothing else open.
    private func offerSyncIntroIfNeeded() {
        guard canOfferSyncIntro else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(700))
            if canOfferSyncIntro { showSyncIntro = true }
        }
    }

    private var canOfferSyncIntro: Bool {
        !DemoMode.isActive && !showSyncIntro && !showSettings && app.paywall == nil && app.photosPrimer == nil
            && !OnboardingCoordinator.shared.isPresented && !OnboardingCoordinator.shared.isAddingChild
            && path.isEmpty && !app.family.isFamilyMode && app.sync.shouldOfferIntro(isFullVersion: app.store.isPurchased)
    }

    private func open(_ route: Route) {
        path.append(route)
    }

    /// 主畫面小工具: the tapped artwork's page right on top of the home screen (Settings closed). An artwork that is
    /// gone shows ArtworkLoader's 找不到這件作品. Sheets / the camera opened from elsewhere stay as they are.
    private func openWidgetArtwork() {
        guard let id = app.widgetArtworkID else { return }
        app.widgetArtworkID = nil
        showSettings = false
        var fresh = NavigationPath()
        fresh.append(Route.detail(id))
        path = fresh
    }
}

/// Resolves an artwork id to the model.
struct ArtworkLoader<Content: View>: View {
    @Query private var matches: [Artwork]
    let content: (Artwork) -> Content

    init(id: UUID, @ViewBuilder content: @escaping (Artwork) -> Content) {
        let target = id
        _matches = Query(filter: #Predicate<Artwork> { $0.id == target })
        self.content = content
    }

    var body: some View {
        if let artwork = matches.first {
            content(artwork)
        } else {
            ContentUnavailableView {
                Label("找不到這件作品", systemImage: "photo")
            }
            .background(Wallpaper())
        }
    }
}

/// Shown for the whole session when the database couldn't be opened and works only live in memory.
struct TemporaryStoreBanner: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Color(0xFFD45A, 0xFFD45A))
            Text("作品資料庫打不開，這次收的作品不會被保存。請先存到照片，再重新開啟 App。")
                .font(.fmFootnote(true))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(Color(0xA8341F, 0x8A2A18))
        .accessibilityElement(children: .combine)
    }
}

/// P1-6: behind the toast banner, from the top of the screen to 36 pt under the banner: the wall at 92 % down to the
/// banner's bottom edge, then fading out. Only darker / lighter towards the wall's own colour, never over the banner
/// (it sits under it), so no text loses contrast; it takes no taps and VoiceOver skips it.
struct ToastScrim: View {
    /// The banner's bottom edge, from the top of the window (global coordinates). Negative for a moment while the banner
    /// slides in from above the screen.
    let bannerBottom: CGFloat
    private static let fade: CGFloat = 36

    /// The scrim's height and how much of it (0…1) is solid above the fade. Never negative: a frame can't be.
    static func extent(bannerBottom: CGFloat) -> (height: CGFloat, solid: CGFloat) {
        let height = max(0, bannerBottom + fade)
        return (height, height > 0 ? max(0, bannerBottom) / height : 0)
    }

    var body: some View {
        // Solid from the top of the screen (status bar included) down to the banner's bottom edge, then 36 pt of fade.
        // The gradient hangs from the top of a full-screen frame: a fixed-height view that ignores the safe area only
        // moves up instead of growing.
        let extent = Self.extent(bannerBottom: bannerBottom)
        LinearGradient(stops: [.init(color: Palette.wall.opacity(0.92), location: 0),
                               .init(color: Palette.wall.opacity(0.92), location: extent.solid),
                               .init(color: Palette.wall.opacity(0), location: 1)],
                       startPoint: .top, endPoint: .bottom)
            .frame(height: extent.height)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Top banner. Celebrations get Bibi cheering + crayon lettering (已掛上冰箱！). Round 4: a Chinese message that needs
/// two lines breaks between its clauses (ClauseText).
struct ToastBanner: View {
    let toast: ToastMessage

    var body: some View {
        HStack(spacing: 12) {
            switch toast.style {
            case .hung:
                // 1.6 冰冰動畫: the kept artwork shrinks into Bibi, who wiggles (waves with confetti at a milestone).
                CelebrationBibi(flyImage: toast.flyImage, milestone: toast.milestone)
                    .frame(width: 74, height: 74)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    if let headline = toast.headline {
                        CrayonText(text: headline, size: 30)   // = fmLargeTitle; CrayonText sets its own font
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    if let milestone = toast.milestone {
                        // 1.6: which milestone it is — shown (and read by VoiceOver) with or without the animation.
                        Text("美術館第 \(milestone) 件作品！")
                            .font(.fmFootnote(true))
                            .foregroundStyle(Palette.tealInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    ClauseText(toast.text, japanese: .wraps)
                        .font(.fmFootnote())
                        .foregroundStyle(Palette.muted)
                }
            case .problem:
                Image("bibi-oops").resizable().scaledToFit().frame(width: 52, height: 52)
                ClauseText(toast.text, japanese: .wraps).font(.fmCallout()).foregroundStyle(Palette.ink)
            case .info:
                Image("bibi-head").resizable().scaledToFit().frame(width: 34, height: 26)
                ClauseText(toast.text, japanese: .wraps).font(.fmCallout()).foregroundStyle(Palette.ink)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        // The shadow belongs to the card only (1.6: the confetti and the flying print carry none).
        .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Palette.surface)
            .elevation(.floating))
        .overlay(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).strokeBorder(Palette.line, lineWidth: Border.hairline))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// Wraps the Store team's PaywallView and resumes the pending keep/save after a successful unlock.
struct PaywallSheet: View {
    let request: PaywallRequest
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        PaywallView(kind: request.kind) {
            app.resumeAfterUnlock(request, context: modelContext)
        }
        .overlay(alignment: .topLeading) { if DemoMode.scene("paywall") { ReadyMarker() } }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .presentationBackground(Palette.surface)
        .presentationCornerRadius(Radius.xl)
    }
}
