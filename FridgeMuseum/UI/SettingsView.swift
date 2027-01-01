import StoreKit
import SwiftData
import SwiftUI
import UIKit

/// 設定與關於: full version (unlock / restore), children, Photos albums, language, privacy & support, licenses.
struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Query(sort: \Child.createdAt) private var children: [Child]
    /// Museum artworks (kept, not samples), for 已存到照片 X／Y 件.
    @Query(filter: #Predicate<Artwork> { $0.isKept && !$0.isSample && $0.deletedAt == nil }) private var museum: [Artwork]
    @AppStorage(AppModel.Keys.useAlbums) private var useAlbums = true
    @State private var editingChild: Child?
    @State private var showNewChild = false
    @State private var showTrash = false
    @AppStorage(AutoTags.settingKey) private var showAutoTags = true
    @AppStorage(SchoolCalendar.storageKey) private var schoolCalendarRaw = SchoolCalendar.taiwan.rawValue
    @Query(filter: #Predicate<Artwork> { $0.isKept && !$0.isSample && $0.deletedAt != nil }) private var trashed: [Artwork]
    @State private var restoring = false
    @State private var redeemingCode = false
    /// 1.5 測試工具 (TestFlight / Debug only): 7 taps on 版本 turn them on.
    @AppStorage(Diagnostics.enabledKey) private var diagnosticsOn = false
    @AppStorage(Diagnostics.kindScoresKey) private var showsKindScores = false
    @AppStorage(Diagnostics.ultraWideTestKey) private var cameraUltraWide = false
    @State private var versionTaps: [Date] = []
    /// Bumped by 重設評分紀錄 so the test tools' rating rows read UserDefaults again.
    @State private var reviewDiagnosticsRefresh = 0
    /// Screenshot scene `school-calendar` (`only:` it; not in the default list): opens 學期制度 once the sheet is up.
    @State private var demoSchoolCalendar = false
    /// Screenshot scene `license` (round 4, `only:` it): opens the first licence's full text the same way.
    @State private var demoLicense = false

    static let privacyURL = URL(string: "https://albertliuspielbery-cloud.github.io/fridge-museum/privacy.html")!
    static let supportURL = URL(string: "https://albertliuspielbery-cloud.github.io/fridge-museum/support.html")!
    /// 1.6: the App Store's write-a-review page (App ID 6827847598). A link in Settings is fine under 5.6.1; the
    /// automatic prompt is ReviewPrompt.
    static let reviewURL = URL(string: "https://apps.apple.com/app/id6827847598?action=write-review")!

    var body: some View {
        NavigationStack {
            List {
                Section {
                    hero
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets())
                }

                Section {
                    if !app.store.isPurchased && app.store.isUnlocked {
                        // 家庭美術館: the family's Full Version (the owner's purchase).
                        Label {
                            Text("家庭美術館：大家都是完整版")
                        } icon: {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
                        }
                    } else if app.store.isUnlocked {
                        Label {
                            Text("已解鎖完整版")
                        } icon: {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.green)
                        }
                    } else {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("免費版").font(.fmCallout(true))
                                Text(verbatim: quotaSummary).font(.fmCaption()).foregroundStyle(Palette.muted)
                            }
                            Spacer()
                        }
                        Button {
                            dismiss()
                            Task {
                                try? await Task.sleep(for: .milliseconds(350))
                                app.paywall = PaywallRequest(kind: .flat, artworkID: nil, action: .browse)
                            }
                        } label: {
                            Label {
                                Text("解鎖完整版")
                            } icon: {
                                // Fits the 28 pt icon column (T7).
                                Image("ticket").resizable().scaledToFit().frame(width: 28, height: 20)
                            }
                        }
                    }
                    Button {
                        restoring = true
                        Task {
                            do {
                                try await app.store.purchases.restore()
                                app.show(app.store.isUnlocked ? String(localized: "已恢復完整版") : String(localized: "這個 Apple 帳號沒有購買紀錄"))
                            } catch {
                                app.show(String(localized: "無法連線到 App Store，請稍後再試"), style: .problem)
                            }
                            restoring = false
                        }
                    } label: {
                        Label {
                            HStack {
                                Text("恢復購買")
                                if restoring { Spacer(); ProgressView() }
                            }
                        } icon: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                    .disabled(restoring)
                    if !app.store.isUnlocked {
                        // Free Full Version codes (App Store Connect one-time offer codes). Apple's own sheet; the
                        // purchase then arrives through Transaction.updates like any other.
                        Button {
                            // 1.6 評分提示: no rating prompt for the rest of this launch.
                            app.reviewPrompt.noteRedeem()
                            redeemingCode = true
                        } label: {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("兌換代碼")
                                    // Round 3 (T6): 「恢復購買」 never splits across the two lines; when the hint takes
                                    // two lines it breaks after its first sentence (「…自動解鎖；」), not before the quote.
                                    let redeemHint = String(localized: "兌換後通常會自動解鎖；若沒有解鎖，請按「恢復購買」")
                                    let bound = CJKType.bindQuoted(redeemHint)
                                    ViewThatFits(in: .horizontal) {
                                        Text(verbatim: bound).lineLimit(1)
                                        Text(verbatim: CJKType.breakAfterFirstClause(bound)).fixedSize()
                                        Text(verbatim: bound).fixedSize(horizontal: false, vertical: true)
                                    }
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(Text(verbatim: redeemHint))
                                    .font(.fmCaption()).foregroundStyle(Palette.muted)
                                }
                            } icon: {
                                Image(systemName: "gift")
                            }
                        }
                    }
                } header: {
                    Text("完整版").kitchenListHeader()
                } footer: {
                    ClauseText(key: "一次買斷，不是訂閱。支援「家人共享」。").kitchenListFooter()
                }
                .kitchenListRows()

                // 家庭美術館 (1.3.0). A family launch doesn't open the personal store, so it doesn't sync it either.
                FamilySection(museumCount: museum.count)
                if !app.family.isFamilyMode { syncSection }

                Section {
                    ForEach(children) { c in
                        Button { editingChild = c } label: {
                            HStack(spacing: 12) {
                                ChildAvatar(child: c, size: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: c.displayName).font(.fmCallout(true)).foregroundStyle(Palette.ink)
                                    if let b = c.birthday, let age = AgeCalculator.age(birthday: b, at: Date()) {
                                        Text(verbatim: age.localizedLabel).font(.fmCaption()).foregroundStyle(Palette.muted)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.faint)
                            }
                        }
                    }
                    Button { showNewChild = true } label: {
                        Label("新增小朋友", systemImage: "person.badge.plus")
                    }
                } header: {
                    Text("小朋友").kitchenListHeader()
                }
                .kitchenListRows()

                // 學期制度 (1.5.0): how the museum splits the year into terms (this device only, UserDefaults).
                Section {
                    NavigationLink {
                        SchoolCalendarPicker()
                    } label: {
                        LabeledContent {
                            Text(verbatim: (SchoolCalendar(rawValue: schoolCalendarRaw) ?? .taiwan).title)
                        } label: {
                            Text("學期制度")
                        }
                    }
                } footer: {
                    ClauseText(key: "美術館依這個制度分學期、算年級。改了只會重新分組，作品不會被改動。").kitchenListFooter()
                }
                .kitchenListRows()

                Section {
                    FridgeColorPicker()
                } header: {
                    Text("冰箱顏色").kitchenListHeader()
                }
                .kitchenListRows()

                Section {
                    Toggle(isOn: $useAlbums) {
                        Text("存到照片時依小朋友分相簿")
                    }
                } header: {
                    Text("照片").kitchenListHeader()
                } footer: {
                    ClauseText(key: "需要「完整照片取用權限」才能建立「冰箱美術館 – 小明」這樣的相簿；只允許加入照片時，會存到「最近項目」。")
                        .kitchenListFooter()
                }
                .kitchenListRows()

                backupSection

                Section {
                    Toggle(isOn: $showAutoTags) {
                        Text("自動標籤")
                    }
                } footer: {
                    ClauseText(key: "依作品的主要顏色自動加上標籤（例如 #紅色），可以用來篩選作品。全部在這台裝置上判斷。")
                        .kitchenListFooter()
                }
                .kitchenListRows()

                Section {
                    Button { showTrash = true } label: {
                        LabeledContent {
                            Text(verbatim: "\(trashed.count)")
                        } label: {
                            Label("最近刪除", systemImage: "trash")
                        }
                    }
                } footer: {
                    ClauseText(key: "刪掉的作品會在這裡放 30 天，可以復原。").kitchenListFooter()
                }
                .kitchenListRows()

                Section {
                    LabeledContent {
                        Text(verbatim: AppLanguage.pick(zh: "繁體中文", en: "English", ja: "日本語"))
                    } label: {
                        Text("語言")
                    }
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                    } label: {
                        Text("在「設定」中更改語言")
                    }
                } header: {
                    Text("語言").kitchenListHeader()
                } footer: {
                    ClauseText(key: "App 支援繁體中文、英文和日文，預設跟隨 iPhone 的語言。").kitchenListFooter()
                }
                .kitchenListRows()

                Section {
                    OnboardingSettingsRow()
                    Link(destination: Self.privacyURL) { linkRow("隱私權政策", systemImage: "hand.raised") }
                    Link(destination: Self.supportURL) { linkRow("支援與意見回饋", systemImage: "questionmark.bubble") }
                    // A button that opens the link, so rating here also counts as this version's request: someone
                    // who rates on their own isn't asked again by Apple's prompt (ReviewPrompt.noteManualReview).
                    Button {
                        app.reviewPrompt.noteManualReview()
                        openURL(Self.reviewURL)
                    } label: {
                        linkRow("給冰箱美術館評分", systemImage: "star")
                    }
                    .accessibilityRemoveTraits(.isButton)
                    .accessibilityAddTraits(.isLink)
                    .accessibilityHint(Text("會打開 App Store"))
                    NavigationLink {
                        LicensesView()
                    } label: {
                        Label {
                            Text("授權條款")
                        } icon: {
                            Image(systemName: "doc.text").foregroundStyle(Palette.teal)
                        }
                    }
                    LabeledContent {
                        Text(verbatim: "\(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))").monospacedDigit()
                    } label: {
                        // The other rows of 關於 have icons: this one too, so the titles line up (T7).
                        Label {
                            Text("版本")
                        } icon: {
                            Image(systemName: "info.circle").foregroundStyle(Palette.teal)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { versionTapped() }
                } header: {
                    Text("關於").kitchenListHeader()
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        ClauseText(key: "照片只在這支手機上處理；開啟 iCloud 同步時，作品存在你自己的 iCloud，開發者看不到。App 不蒐集任何個人資料。")
                        Text(verbatim: Bundle.main.copyright)
                    }
                    .kitchenListFooter()
                    .padding(.top, 4)
                }
                .kitchenListRows()

                if diagnosticsOn && !DemoMode.isActive { diagnosticsSection }
            }
            .font(.fmCallout())
            .tint(Palette.teal)
            .labelStyle(KitchenListLabelStyle())
            .listSectionSpacing(20)
            // Round 4 (B5): Bibi sits about 16 pt under the title bar (the list's own top margin left 58).
            .contentMargins(.top, 0, for: .scrollContent)
            .padSheetBottomFade()
            .scrollContentBackground(.hidden)
            .background(Wallpaper())
            .fmNavigationTitle(Text("設定"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SheetBarButton(title: Text("完成"), role: .confirm) { dismiss() }
                }
            }
            .sheet(item: $editingChild) { ChildEditorView(child: $0) }
            .sheet(isPresented: $showNewChild) { ChildEditorView(child: nil) }
            .sheet(isPresented: $showTrash) { RecentlyDeletedView() }
            .offerCodeRedemption(isPresented: $redeemingCode) { result in
                Task {
                    await app.store.purchases.refreshEntitlements()
                    if case .success = result, app.store.isUnlocked {
                        app.show(String(localized: "已用代碼解鎖完整版"))
                    }
                }
            }
            .overlay(alignment: .topLeading) { if DemoMode.scene("settings") { ReadyMarker() } }
            .navigationDestination(isPresented: $demoSchoolCalendar) { SchoolCalendarPicker() }
            .navigationDestination(isPresented: $demoLicense) { LicenseText(notice: LicensesView.notices[0]) }
            .task {
                guard DemoMode.scene("school-calendar", "license") else { return }
                try? await Task.sleep(for: .milliseconds(500))
                if DemoMode.scene("license") { demoLicense = true } else { demoSchoolCalendar = true }
            }
        }
        .kitchenSheet()
    }

    /// 1.5 測試工具: only after 7 taps on 版本 in a TestFlight or Debug build (Diagnostics).
    private var diagnosticsSection: some View {
        Section {
            Toggle(isOn: $showsKindScores) {
                Text("顯示畫作／勞作判斷的分數")
            }
            Toggle(isOn: $cameraUltraWide) {
                Text("相機改用 0.5 倍（測試用）")
            }
            reviewDiagnosticsRows
            Button(role: .destructive) {
                Diagnostics.disable()
                diagnosticsOn = false
            } label: {
                Text("關閉測試工具")
            }
        } header: {
            Text("測試工具").kitchenListHeader()
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                Text("只有測試版看得到。相機的設定要關掉相機再打開才會生效。")
                Text("TestFlight 不會跳出評分視窗；會請求的時候，冰冰會說「（測試）這裡會請求評分」。")
            }
            .kitchenListFooter()
        }
        .kitchenListRows()
    }

    /// The last skip's reason and time, or nil.
    @MainActor private static func skipText(_ review: ReviewPrompt.DiagnosticsSnapshot) -> String? {
        guard let code = review.skip else { return nil }
        let reason = ReviewPrompt.describe(skip: code)
        guard let at = review.skippedAt else { return reason }
        return "\(reason) · \(at.formatted(date: .omitted, time: .shortened))"
    }

    /// 1.6 評分提示 in the test tools: the last request, what triggered it, and the last skip (ReviewPrompt).
    @ViewBuilder
    private var reviewDiagnosticsRows: some View {
        let _ = reviewDiagnosticsRefresh
        let review = app.reviewPrompt.diagnostics
        let none = String(localized: "還沒有")
        LabeledContent {
            Text(verbatim: review.requestedAt?.formatted(date: .abbreviated, time: .shortened) ?? none)
                .monospacedDigit()
        } label: {
            Text("上次請求評分")
        }
        LabeledContent {
            Text(verbatim: review.trigger.map { ReviewPrompt.describe(trigger: $0) } ?? none)
                .multilineTextAlignment(.trailing)
        } label: {
            Text("觸發原因")
        }
        LabeledContent {
            Text(verbatim: Self.skipText(review) ?? none)
                .multilineTextAlignment(.trailing)
        } label: {
            Text("最近一次跳過")
        }
        Button {
            app.reviewPrompt.resetForTesting()
            reviewDiagnosticsRefresh += 1
        } label: {
            Text("重設評分紀錄（測試用）")
        }
    }

    /// 7 taps within 4 seconds on 版本: the test tools, if this install may have them (TestFlight / Debug). On an App
    /// Store install nothing happens.
    private func versionTapped() {
        let now = Date()
        versionTaps = versionTaps.filter { now.timeIntervalSince($0) < 4 } + [now]
        guard versionTaps.count >= 7, !diagnosticsOn else { return }
        versionTaps = []
        Task {
            guard await Diagnostics.isAllowed() else { return }
            Diagnostics.enable()
            diagnosticsOn = true
            showsKindScores = UserDefaults.standard.bool(forKey: Diagnostics.kindScoresKey)
            app.show(String(localized: "已開啟測試工具"))
        }
    }

    /// 備份到照片: how many museum artworks are already in Photos, and 全部存到照片 for the rest.
    private var backupSection: some View {
        let total = museum.count
        let saved = museum.filter { $0.lastSavedToPhotosAt != nil }.count
        return Section {
            LabeledContent {
                if let progress = app.saveAllProgress {
                    Text("正在存到照片… \(progress.done)／\(progress.total)").monospacedDigit()
                }
            } label: {
                Text("已存到照片 \(saved)／\(total) 件").monospacedDigit()
            }
            if total > 0 && saved >= total {
                Label {
                    Text("全部都存到照片了")
                } icon: {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.green)
                }
            } else if total > 0 {
                Button {
                    // The album explanation, Photos alerts and the paywall live on the root view: close Settings first.
                    let app = self.app, context = modelContext
                    dismiss()
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        await app.backUpAll(context: context)
                    }
                } label: {
                    Label("全部存到照片", systemImage: "square.and.arrow.down")
                }
                .disabled(app.saveAllProgress != nil)
            }
        } header: {
            Text("備份到照片").kitchenListHeader()
        } footer: {
            Group {
                if app.sync.isActive {
                    ClauseText(key: "作品也同步在你自己的 iCloud。再存一份到照片，更安心。")
                } else {
                    ClauseText(key: "作品只存在這支手機裡。存到照片，手機換了也不怕。")
                }
            }
            .kitchenListFooter()
        }
        .kitchenListRows()
    }

    /// iCloud 同步 (Full Version): the toggle, this launch's status and the last sync. Free version: one row that opens
    /// the paywall. Changes take effect at the next launch (CloudSync).
    private var syncSection: some View {
        let status = app.sync.status(isFullVersion: app.store.isUnlocked)
        return Section {
            if app.store.isUnlocked {
                Toggle(isOn: Binding(get: { app.sync.wantsSync }, set: { app.sync.setWantsSync($0) })) {
                    Label {
                        Text("iCloud 同步")
                    } icon: {
                        Image(systemName: "icloud").foregroundStyle(Palette.teal)
                    }
                }
                LabeledContent {
                    HStack(spacing: 6) {
                        if status == .syncing || status == .starting { ProgressView().controlSize(.small) }
                        Text(verbatim: status.label).multilineTextAlignment(.trailing)
                    }
                } label: {
                    Text("狀態")
                }
                if app.sync.isActive, let last = app.sync.lastSyncedAt {
                    LabeledContent {
                        Text(verbatim: last.formatted(date: .abbreviated, time: .shortened)).monospacedDigit()
                    } label: {
                        Text("上次同步")
                    }
                }
                if let detail = status.detail {
                    ClauseText(detail, japanese: .wraps)
                        .font(.fmCaption())
                        .foregroundStyle(Palette.muted)
                }
            } else {
                Button {
                    dismiss()
                    Task {
                        try? await Task.sleep(for: .milliseconds(350))
                        app.paywall = PaywallRequest(kind: .flat, artworkID: nil, action: .browse)
                    }
                } label: {
                    HStack {
                        Label {
                            Text("iCloud 同步（完整版）")
                        } icon: {
                            Image(systemName: "icloud")
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.faint)
                    }
                }
            }
        } header: {
            Text("iCloud 同步").kitchenListHeader()
        } footer: {
            Group {
                if app.store.isUnlocked {
                    ClauseText(key: "用同一個 Apple 帳號的 iPhone、iPad 都看得到作品。照片只在這支手機上處理；作品存在你自己的 iCloud，開發者看不到。開關在下次打開 App 時生效，關掉同步不會刪掉手機上的作品。")
                } else {
                    ClauseText(key: "完整版可以把作品同步到你自己的 iCloud，換手機、用 iPad 都看得到。")
                }
            }
            .kitchenListFooter()
        }
        .kitchenListRows()
    }

    private var quotaSummary: String {
        let flat = app.store.remaining(.flat), craft = app.store.remaining(.craft)
        return String(localized: "今天還可收 \(flat) 張畫作 · 勞作試用剩 \(craft) 次")
    }

    private var hero: some View {
        HStack(spacing: 14) {
            Image("bibi-wave").resizable().scaledToFit().frame(width: 92, height: 92)
            VStack(alignment: .leading, spacing: 4) {
                Text("冰箱美術館").font(.fmHero).foregroundStyle(Palette.title)
                Text(verbatim: "\(String(localized: "版本")) \(Bundle.main.shortVersion)")
                    .font(.fmFootnote(true)).foregroundStyle(Palette.muted)
                Text("把孩子的作品掛上冰箱").font(.fmFootnote()).foregroundStyle(Palette.muted)
            }
            Spacer(minLength: 0)
        }
        .padding(.bottom, 8)   // the picture has its own air at the top
    }

    private func linkRow(_ title: LocalizedStringKey, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
            Spacer()
            Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(Palette.faint)
                .accessibilityHidden(true)   // decoration: VoiceOver already says "link"
        }
    }
}

/// Third-party notices: the two bundled fonts (SIL OFL 1.1). Everything else is Apple system frameworks.
struct LicensesView: View {
    struct Notice: Identifiable {
        let id: String
        let name: String
        let file: String
        let link: String
    }

    static let notices = [
        Notice(id: "huninn", name: "Huninn（粉圓體）", file: "OFL-Huninn", link: "https://github.com/justfont/Huninn"),
        Notice(id: "chiron", name: "Chiron GoRound TC（昭源甜圓）", file: "OFL-ChironGoRoundTC",
               link: "https://github.com/chiron-fonts/chiron-go-round-tc"),
    ]

    var body: some View {
        List {
            Section {
                ForEach(Self.notices) { n in
                    NavigationLink {
                        LicenseText(notice: n)
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(verbatim: n.name).font(.fmCallout(true))
                            Text("SIL Open Font License 1.1").font(.fmCaption()).foregroundStyle(Palette.muted)
                        }
                    }
                }
            } header: {
                Text("字型").kitchenListHeader()
            } footer: {
                ClauseText(key: "App 內附的字型為了縮小檔案只保留常用字，依 OFL 授權修改與散布。").kitchenListFooter()
            }
            .kitchenListRows()
            Section {
                ClauseText(key: "App 內購（StoreKit）、相機、照片、Vision 與語音辨識都是 Apple 的系統功能，沒有使用第三方程式庫。")
                    .font(.fmFootnote())
            } header: {
                Text("其他").kitchenListHeader()
            }
            .kitchenListRows()
        }
        .font(.fmCallout())
        .listSectionSpacing(20)
        .padSheetBottomFade()
        .scrollContentBackground(.hidden)
        .background(Wallpaper())
        .fmNavigationTitle(Text("授權條款"))
        .navigationBarTitleDisplayMode(.inline)
    }

    static func text(_ file: String) -> String {
        guard let url = Bundle.main.url(forResource: file, withExtension: "txt"),
              let s = try? String(contentsOf: url, encoding: .utf8) else { return "SIL Open Font License 1.1 — https://openfontlicense.org" }
        return s
    }
}

/// One licence in full. Round 4: on iPad the long text fades out at the sheet's bottom edge like the settings lists
/// (`padSheetBottomFade`) instead of being cut through a line.
struct LicenseText: View {
    let notice: LicensesView.Notice

    var body: some View {
        ScrollView {
            Text(verbatim: LicensesView.text(notice.file))
                .font(.system(.footnote, design: .monospaced))
                .textSelection(.enabled)
                .padding()
        }
        .padSheetBottomFade()
        .fmNavigationTitle(Text(verbatim: notice.name))
        .navigationBarTitleDisplayMode(.inline)
        .overlay(alignment: .topLeading) { if DemoMode.scene("license") { ReadyMarker() } }
    }
}

/// 冰箱顏色: five door colors, free for everyone. Applies right away: every view that paints a door observes the key.
struct FridgeColorPicker: View {
    @AppStorage(FridgeColor.storageKey) private var selection = FridgeColor.mint.rawValue

    var body: some View {
        HStack(spacing: 0) {
            ForEach(FridgeColor.allCases) { color in
                let selected = selection == color.rawValue
                Button { selection = color.rawValue } label: {
                    VStack(spacing: 6) {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(color.tones.door)
                            .overlay(alignment: .topLeading) {
                                Capsule().fill(color.tones.hi).frame(width: 4, height: 16).padding(6)
                            }
                            .overlay(alignment: .trailing) {
                                Capsule().fill(color.tones.lo).frame(width: 4, height: 14).padding(.trailing, 6)
                            }
                            .frame(width: 40, height: 52)
                            .padding(4)
                            .overlay {
                                RoundedRectangle(cornerRadius: 13, style: .continuous)
                                    .stroke(selected ? Palette.ink : Color.clear, lineWidth: Border.selection)
                            }
                        Text(verbatim: color.name)
                            .font(.fmCaption2(selected))
                            .foregroundStyle(selected ? Palette.ink : Palette.muted)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: color.name))
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(.vertical, 6)
    }
}

// MARK: Settings-style lists and sheets (UI polish round 3: T7, P1-10)

extension View {
    /// T7: the rows of a settings-style list section (設定, 學期制度, 孩子編輯, 授權條款): cream `surface` rows with
    /// `line` separators. The system's white rows (iOS 18) and glass rows (iOS 26) read cold on the cream wall, like
    /// another app. Put it on each `Section` (the hero row keeps its clear background).
    func kitchenListRows() -> some View {
        listRowBackground(Palette.surface)
            .listRowSeparatorTint(Palette.line)
    }

    /// T7: a section header: 14 pt bold in `muted`, never upper-cased, a little tracking in Chinese.
    func kitchenListHeader() -> some View {
        font(.fmFootnote(true))
            .foregroundStyle(Palette.muted)
            .textCase(nil)
            .tracking(AppLanguage.isChinese ? 0.3 : 0)
    }

    /// T7: a section footer: 14 pt in `muted` with 2 pt between wrapped lines (it used to follow the list's 16 pt).
    func kitchenListFooter() -> some View {
        font(.fmFootnote())
            .foregroundStyle(Palette.muted)
            .lineSpacing(FMFont.relaxedLineSpacing)
    }

    /// P1-10: how every sheet presents itself (the rule lives in the sheet, not at the call site): the `xl` corners,
    /// and the grabber shown unless the sheet can't be swiped away (`interactiveDismissDisabled` → `.hidden`).
    /// A sheet whose content doesn't paint its own background also sets `.presentationBackground(Palette.surface)`.
    func kitchenSheet(dragIndicator: Visibility = .visible) -> some View {
        presentationCornerRadius(Radius.xl)
            .presentationDragIndicator(dragIndicator)
    }

    /// iPad: a form sheet ends mid-screen with rounded corners, so a long list cut at that edge showed half a line of
    /// text in the corner band (1.6 設定: the iCloud footer), as if it spilled out of the sheet. On iPad the list fades
    /// out over 28 pt and draws nothing in the sheet's last 12 pt, with as much room (40 pt) added after its end so
    /// its last footer still scrolls clear. Put it on the List before its `.background`, so the wall stays.
    /// iPhone: unchanged (the sheet runs to the screen's edge).
    @ViewBuilder
    func padSheetBottomFade() -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            let edge: CGFloat = 40
            contentMargins(.bottom, edge, for: .scrollContent)
                .mask {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .clear, location: 0.7)],
                                       startPoint: .top, endPoint: .bottom)
                            .frame(height: edge)
                    }
                    .ignoresSafeArea()
                }
        } else {
            self
        }
    }
}

/// T7: every Label in a settings-style list draws its icon 17 pt semibold (scaling with the text) in a 28 pt column,
/// so the titles of a section line up whatever the symbol (the ticket picture included). The icon keeps its row's
/// colour: the list's teal tint, a destructive red, or an explicit green check.
struct KitchenListLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        Label {
            configuration.title
        } icon: {
            KitchenListIcon { configuration.icon }
        }
        .labelStyle(.titleAndIcon)
    }
}

private struct KitchenListIcon<Content: View>: View {
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 28
    @ViewBuilder var content: Content

    var body: some View {
        content
            .font(.system(.body, weight: .semibold))
            .frame(width: width)
    }
}

/// P1-10: 完成 / 儲存 / 套用 / 使用 (`confirm`: bold, `tealInk`) or 取消 (`cancel`: regular, `muted`) in a sheet's
/// navigation bar. The colour is the button's tint, so a disabled 儲存 still greys out.
enum SheetButtonRole {
    case confirm, cancel
}

struct SheetBarButton: View {
    let title: Text
    var role: SheetButtonRole
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            title.font(role == .confirm ? .fmBody(true) : .fmBody())
        }
        .tint(role == .confirm ? Palette.tealInk : Palette.muted)
    }
}
