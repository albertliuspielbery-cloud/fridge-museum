import SwiftData
import SwiftUI
import UIKit

/// Deterministic screens for the screenshot UI tests (FridgeMuseumUITests): launched with `-FMDemo <scenario>`
/// (+ `-FMAppearance dark`, `-AppleLanguages (en)`), the app uses an in-memory store, seeds a small museum from the
/// two sample photos and opens the requested screen. Never active in normal launches.
enum DemoMode {
    static var scenario: String? { value(after: "-FMDemo") }
    static var isActive: Bool { scenario != nil }

    /// True when the current demo scenario is one of `names` (each screen only raises its own ready marker).
    static func scene(_ names: String...) -> Bool {
        guard let scenario else { return false }
        return names.contains(scenario)
    }
    /// The paywall scenario forces the keep/save gate shut.
    static var forcePaywall: Bool { scenario == "paywall" }

    /// 作品頁: `detail`, and the cases UI round 4 has to hold up in (`only:` them; not in the default list) — a landscape
    /// drawing, a long upright strip, a recording with its words, nothing said yet, and long names and words everywhere.
    static var isDetailScene: Bool {
        scene("detail", "detail-wide", "detail-tall", "detail-voice", "detail-empty", "detail-long", "back-menu")
    }

    /// `xcodebuild test` doesn't apply the scheme's StoreKit configuration, so the simulator's sandbox storefront (USA,
    /// $5.99) would show up in the screenshots. Demo launches show the base price (Taiwan, NT$190; StoreKit/API.md).
    static var storePrice: String? { isActive ? "NT$190" : nil }

    static var colorScheme: ColorScheme? {
        switch value(after: "-FMAppearance") {
        case "dark": .dark
        case "light": .light
        default: nil
        }
    }

    /// Demo launches exist only in Debug builds (the screenshot scheme); Release / TestFlight never reads these flags.
    private static func value(after flag: String) -> String? {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
        return args[i + 1]
        #else
        return nil
        #endif
    }

    struct MuseumPreset {
        var child: UUID?
        var kind: ArtworkKind?
        var favorites = false
    }

    /// 美術館 view mode for the museum scenes (museum-small / museum-large); the other museum scenes pin 標準 so a mode
    /// stored by an earlier launch never shows up in their screenshots. nil outside the museum scenes.
    static var museumViewMode: MuseumViewMode? {
        switch scenario {
        case "museum-small": .small
        case "museum-large": .large
        case "museum", "museum-filter", "museum-long", "trash", "duplicates": .standard
        default: nil
        }
    }

    @MainActor
    static func museumPreset(children: [Child]) -> MuseumPreset? {
        guard scenario == "museum-filter" else { return nil }
        return MuseumPreset(child: children.first?.id, kind: .flat)
    }

    // MARK: Editor states

    /// 1.5 自動判斷畫作／勞作 card for UI review (`only: kind-switched,kind-ask`; not in the default shot list): the
    /// craft photo after an automatic switch to 勞作, and the craft photo taken as a drawing with the question.
    static var kindAdvice: KindAdvice? {
        switch scenario {
        case "kind-switched": KindAdvice(mode: .switched, from: .flat, to: .craft)
        case "kind-ask": KindAdvice(mode: .suggested, from: .flat, to: .craft)
        default: nil
        }
    }

    @MainActor
    static func configure(editor model: EditModel, tool: Binding<EditTool?>, compare: Binding<Bool>,
                          activeCorner: Binding<Int?>, showLabel: Binding<Bool>) {
        switch scenario {
        case "edit-flat":
            Task {
                for _ in 0..<150 where model.before == nil { try? await Task.sleep(for: .milliseconds(200)) }
                compare.wrappedValue = true
            }
        case "crop", "crop-loupe":
            tool.wrappedValue = .crop
            Task {
                await model.loadSource()
                if scenario == "crop-loupe" { activeCorner.wrappedValue = 1 }
            }
        case "adjust", "adjust-craft", "adjust-wide":
            tool.wrappedValue = .adjust
        case "brush", "brush-craft":
            tool.wrappedValue = .brush
        case "label":
            Task {
                try? await Task.sleep(for: .milliseconds(600))
                showLabel.wrappedValue = true
            }
        default:
            break
        }
    }

    // MARK: Home states (round 4): arguments of the screenshot variants (ScreenshotTests.variants), for UI review

    /// `-FMDemoHome`: `nochild` (no child profile), `unassigned` (new works go to nobody), `out` (today's free drawings are
    /// used up), `backup` (the 備份提醒 card, which demo runs otherwise never show).
    private static var homeState: String? { value(after: "-FMDemoHome") }
    static var showsBackupCard: Bool { homeState == "backup" }
    /// `-FMDemoChild Charlotte`: the first child's name (long names in the title row and on the placards).
    private static var childName: String? { value(after: "-FMDemoChild") }
    /// `-FMDemoShapes mixed`: the works get other shapes (a wide banner, a square, a tall strip…).
    private static var mixedShapes: Bool { value(after: "-FMDemoShapes") == "mixed" }

    // MARK: Seeding

    @MainActor
    static func prepare(app: AppModel, context: ModelContext, path: Binding<NavigationPath>, showSettings: Binding<Bool>) async {
        guard let scenario else { return }
        app.captureKind = .flat
        app.currentChildID = nil
        resetQuota(app: app)
        if scenario == "home-empty" || scenario == OnboardingCoordinator.demoScene { return }

        let seeded = await seed(app: app, context: context)
        if ["home-full", "success", "milestone", "pending"].contains(scenario) {
            for id in seeded.session { app.store.recordKeep(kind: .flat, artworkID: id) }
            if homeState == "out" { app.store.recordKeep(kind: .flat, artworkID: UUID()) }
        }
        if homeState == "unassigned" { app.currentChildID = nil }
        switch scenario {
        case "home-full":
            app.sessionArtworkIDs = seeded.session
            // iPad screenshots (1.4.0): -FMDemoSessionCount N shows N of the museum's works as this session.
            let n = UserDefaults.standard.integer(forKey: "FMDemoSessionCount")
            if n > 0 {
                let kept = ((try? context.fetch(FetchDescriptor<Artwork>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [])
                    .filter(\.isInMuseum)
                app.sessionArtworkIDs = kept.suffix(n).map(\.id)
            }
        case "success", "milestone":
            app.sessionArtworkIDs = seeded.session
            // 1.6 `milestone` (UI review only, `only: milestone`): the banner at the museum's 10th artwork — still, as
            // every demo screen (bibi-wave + 「美術館第 10 件作品！」, no confetti).
            app.show(String(localized: "這是第 \(seeded.session.count) 張，按快門拍下一張。"), style: .hung(count: seeded.session.count),
                     headline: String(localized: "已掛上冰箱！"), seconds: 600,
                     milestone: scenario == "milestone" ? 10 : nil)
        case "pending":
            app.sessionArtworkIDs = seeded.session
        case "edit-flat", "crop", "crop-loupe", "adjust", "adjust-wide", "brush", "label", "kind-ask":
            path.wrappedValue.append(Route.edit(seeded.pendingFlat))
        case "edit-craft", "brush-craft", "adjust-craft", "kind-switched":
            path.wrappedValue.append(Route.edit(seeded.pendingCraft))
        case "paywall":
            path.wrappedValue.append(Route.edit(seeded.pendingFlat))
            try? await Task.sleep(for: .seconds(2))
            app.paywall = PaywallRequest(kind: .flat, artworkID: seeded.pendingFlat, action: .keep)
        case "museum", "museum-filter", "museum-small", "museum-large":
            path.wrappedValue.append(Route.museum)
        case "museum-long":
            lengthenNames(context: context)
            path.wrappedValue.append(Route.museum)
        case "duplicates":
            // The demo museum reuses the sample photos: give them fingerprints so the look-alikes are found.
            let kept = ((try? context.fetch(FetchDescriptor<Artwork>())) ?? []).filter(\.isInMuseum)
            for a in kept where a.fingerprintData == nil {
                if let thumb = a.thumbnailData { a.fingerprintData = ArtFingerprint.make(fromImageData: thumb)?.encoded }
            }
            try? context.save()
            path.wrappedValue.append(Route.museum)
        case "back-menu":
            // Round 4 (UI review only, `only: back-menu`): 美術館, then an artwork a moment later, as a parent would open
            // it; the UI test then holds the back button, so its menu shows.
            path.wrappedValue.append(Route.museum)
            try? await Task.sleep(for: .seconds(1.5))
            path.wrappedValue.append(Route.detail(seeded.featured))
        case "license":   // round 4, UI review only: a licence's full text (SettingsView opens it)
            showSettings.wrappedValue = true
        case "trash":
            // 最近刪除 (1.4.0): three works deleted a few days ago, then the museum opens the sheet.
            let kept = ((try? context.fetch(FetchDescriptor<Artwork>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [])
                .filter(\.isInMuseum)
            for (i, a) in kept.prefix(3).enumerated() { a.deletedAt = Date().addingTimeInterval(-Double(i * 5 + 2) * 86_400) }
            try? context.save()
            path.wrappedValue.append(Route.museum)
        case "detail", "share-card":
            path.wrappedValue.append(Route.detail(seeded.featured))
        case "detail-wide", "detail-tall", "detail-voice", "detail-empty", "detail-long":
            await dress(seeded.featured, app: app, context: context)
            path.wrappedValue.append(Route.detail(seeded.featured))
        case "settings", "school-calendar":
            showSettings.wrappedValue = true
        default:
            break
        }
    }

    /// The demo quota lives in its own suite (StoreBridge) that survives between launches: every scenario starts from
    /// zero; the fridge scenes then count this visit's drawings as kept today, so Bibi's bubble matches the fridge
    /// (2 kept → 1 left). The paywall scenario forces the gate shut regardless (`forcePaywall`).
    @MainActor
    private static func resetQuota(app: AppModel) {
        #if DEBUG
        app.store.quota.resetForTesting()
        #endif
    }

    /// The featured artwork for 作品頁's edge cases (`isDetailScene`).
    @MainActor
    private static func dress(_ id: UUID, app: AppModel, context: ModelContext) async {
        guard let a = (try? context.fetch(FetchDescriptor<Artwork>()))?.first(where: { $0.id == id }) else { return }
        switch scenario {
        case "detail-wide":
            var turned = a.recipe
            turned.rotateClockwise()
            a.recipe = turned
            await app.rerender(a, context: context)
        case "detail-tall":
            // The middle of the drawing over its whole height: about 1 to 4.
            guard let data = a.renderedImageData, let whole = ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 2400),
                  let strip = whole.cropping(to: CGRect(x: whole.width * 31 / 100, y: 0, width: whole.width * 36 / 100,
                                                        height: whole.height)),
                  let jpeg = ImageEncoding.jpegData(strip, quality: 0.9) else { return }
            a.renderedImageData = jpeg
            a.thumbnailData = jpeg
            a.pixelWidth = strip.width
            a.pixelHeight = strip.height
            a.renderVersion += 1
        case "detail-voice":
            a.voiceNoteData = Data([0])   // only its being there shows
            a.voiceTranscript = AppLanguage.pick(zh: "這個紅色的是最大的氣球，我拿著它，弟弟在旁邊一直跳。",
                                                 en: "The red one is the biggest balloon. I’m holding it and my brother keeps jumping.",
                                                 ja: "この赤いのがいちばん大きいふうせんで、わたしがもってるの。")
        case "detail-empty":
            a.note = ""
            a.medium = ""
        case "detail-long":
            lengthenNames(context: context)
            a.title = AppLanguage.pick(zh: "我和全家人一起去動物園看大象和長頸鹿", en: "Our Whole Family at the Zoo Looking at the Elephants",
                                       ja: "かぞくみんなでどうぶつえんにいってぞうをみたよ")
            a.medium = AppLanguage.pick(zh: "彩色筆、蠟筆、色鉛筆、圖畫紙", en: "Markers, crayons, colored pencils", ja: "サインペン、クレヨン、色えんぴつ、画用紙")
            a.note = AppLanguage.pick(zh: "這是我生日那天，大家一起玩氣球！爸爸把紅色的綁在椅子上，媽媽說要小心，不然會飛走，後來真的飛走了一個。",
                                      en: "It was my birthday and we all played with balloons! Dad tied the red one to a chair so it wouldn’t fly away, but the purple one did.",
                                      ja: "わたしのたんじょうびに、みんなでふうせんであそんだよ！パパが赤いのをいすにむすんだけど、むらさきのはとんでいっちゃった。")
        default:
            return
        }
        try? context.save()
    }

    /// Long names, and more children than fit in one row.
    @MainActor
    private static func lengthenNames(context: ModelContext) {
        let kids = ((try? context.fetch(FetchDescriptor<Child>(sortBy: [SortDescriptor(\.createdAt)]))) ?? [])
        let names: [String] = AppLanguage.pick(zh: ["歐陽小明明", "司徒小美"], en: ["Alexander", "Charlotte"], ja: ["はるとくん", "ひまりちゃん"])
        for (kid, name) in zip(kids, names) { kid.name = name }
        let more: [String] = AppLanguage.pick(zh: ["安安", "小寶"], en: ["Bartholomew", "Ava"], ja: ["さくら", "ゆうと"])
        for (i, name) in more.enumerated() {
            context.insert(Child(name: name, birthday: day(2021 + i, 3, 8), avatarColorHex: Palette.avatarHexes[3 + i * 2]))
        }
        try? context.save()
    }

    struct Seeded {
        var session: [UUID]
        var featured: UUID
        var pendingFlat: UUID
        var pendingCraft: UUID
    }

    private static func sampleData(_ kind: ArtworkKind) -> Data {
        let name = kind == .flat ? "sample-flat" : "sample-craft"
        #if DEBUG
        if let dir = ProcessInfo.processInfo.environment["FM_SEED_DIR"],
           let d = try? Data(contentsOf: URL(fileURLWithPath: dir).appendingPathComponent("\(name).jpg")) {
            return d
        }
        #endif
        if let url = Bundle.main.url(forResource: name, withExtension: "jpg"), let d = try? Data(contentsOf: url) { return d }
        return Data()
    }

    /// The sample flag's tip touches the photo's right edge, so the editor would say 作品碰到照片邊緣 and the cut-out looks
    /// clipped. Demo only: widen the photo on the right with the table's own colour (averaged from the lower-right table
    /// area) so the craft sits inside the frame. The app's edge warning itself is unchanged.
    private static func paddedCraft(_ data: Data) -> Data {
        guard let image = UIImage(data: data), image.size.width > 0, image.size.height > 0 else { return data }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
        // Upright (EXIF orientation applied) so the sampled patch is where it looks.
        let upright = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        let patchRect = CGRect(x: size.width * 0.88, y: size.height * 0.72, width: size.width * 0.1, height: size.height * 0.2).integral
        guard let cg = upright.cgImage, let patch = cg.cropping(to: patchRect) else { return data }
        let side = 8
        var px = [UInt8](repeating: 0, count: side * side * 4)
        let drawn: Bool = px.withUnsafeMutableBytes { buf in
            guard let ctx = CGContext(data: buf.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                      bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(patch, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard drawn else { return data }
        var r = 0.0, g = 0.0, b = 0.0
        for i in 0..<(side * side) {
            r += Double(px[i * 4])
            g += Double(px[i * 4 + 1])
            b += Double(px[i * 4 + 2])
        }
        let count = Double(side * side) * 255
        let fill = UIColor(red: r / count, green: g / count, blue: b / count, alpha: 1)
        let margin = (size.width * 0.08).rounded()
        let padded = CGSize(width: size.width + margin, height: size.height)
        let out = UIGraphicsImageRenderer(size: padded, format: format).image { ctx in
            fill.setFill()
            ctx.fill(CGRect(origin: .zero, size: padded))
            upright.draw(at: .zero)
        }
        return out.jpegData(compressionQuality: 0.92) ?? data
    }

    /// `-FMDemoShapes mixed`: cuts some of the finished pictures to other shapes (fractions of the page), so the home
    /// shows a page and a craft, then a landscape and a tall strip, then a banner and a page.
    @MainActor
    private static func reshape(_ works: [Artwork]) {
        let cuts: [Int: CGRect] = [1: CGRect(x: 0, y: 0.4, width: 1, height: 0.22), 2: CGRect(x: 0.36, y: 0, width: 0.27, height: 1),
                                   3: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)]
        for (i, cut) in cuts where works.indices.contains(i) {
            guard let data = works[i].renderedImageData, let page = UIImage(data: data)?.cgImage else { continue }
            let box = CGRect(x: cut.minX * CGFloat(page.width), y: cut.minY * CGFloat(page.height),
                             width: cut.width * CGFloat(page.width), height: cut.height * CGFloat(page.height)).integral
            guard let piece = page.cropping(to: box),
                  let jpeg = UIImage(cgImage: piece).jpegData(compressionQuality: 0.9) else { continue }
            works[i].renderedImageData = jpeg
            works[i].thumbnailData = jpeg
            works[i].pixelWidth = piece.width
            works[i].pixelHeight = piece.height
        }
    }

    private static func day(_ y: Int, _ m: Int, _ d: Int) -> Date {
        Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? Date()
    }

    @MainActor
    private static func seed(app: AppModel, context: ModelContext) async -> Seeded {
        let kid1 = Child(name: childName ?? AppLanguage.pick(zh: "小明", en: "Mia", ja: "はると"), birthday: day(2020, 5, 3),
                         avatarColorHex: Palette.avatarHexes[0])
        let kid2 = Child(name: AppLanguage.pick(zh: "小美", en: "Leo", ja: "ひまり"), birthday: day(2022, 9, 12),
                         avatarColorHex: Palette.avatarHexes[4])
        let hasChildren = homeState != "nochild"
        if hasChildren {
            context.insert(kid1)
            context.insert(kid2)
        }
        // New photos go to 小明 (the 拍給 chip shows a name, not 未分類).
        app.currentChildID = hasChildren ? kid1.id : nil

        // Process each sample once, then reuse the rendered output for the other demo works.
        let flatData = sampleData(.flat), craftData = paddedCraft(sampleData(.craft))
        let flatSource = Artwork(kind: .flat, child: hasChildren ? kid1 : nil, capturedAt: day(2026, 3, 14), originalImageData: flatData)
        let craftSource = Artwork(kind: .craft, child: hasChildren ? kid1 : nil, capturedAt: day(2025, 10, 8), originalImageData: craftData)
        context.insert(flatSource)
        context.insert(craftSource)
        await app.autoProcess(flatSource, context: context)
        await app.autoProcess(craftSource, context: context)

        /// Sample text in zh / en / ja (AppLanguage.pick).
        struct Text3 {
            var zh: String
            var en: String
            var ja: String
            var value: String { AppLanguage.pick(zh: zh, en: en, ja: ja) }
        }
        struct Spec {
            var title: Text3
            var kind: ArtworkKind
            var child: Child
            var date: Date
            var tags: [Text3]
            var favorite = false
            var medium = Text3(zh: "", en: "", ja: "")
        }
        let tagFamily = Text3(zh: "家人", en: "Family", ja: "家族")
        let tagBirthday = Text3(zh: "生日", en: "Birthday", ja: "誕生日")
        let specs: [Spec] = [
            Spec(title: Text3(zh: "氣球派對", en: "Balloon Party", ja: "ふうせんパーティー"), kind: .flat, child: kid1,
                 date: day(2026, 3, 14), tags: [tagFamily, tagBirthday], favorite: true,
                 medium: Text3(zh: "彩色筆、紙", en: "Markers", ja: "サインペン、画用紙")),
            Spec(title: Text3(zh: "國旗勞作", en: "Flag Craft", ja: "旗の工作"), kind: .craft, child: kid1,
                 date: day(2025, 10, 8),
                 tags: [Text3(zh: "學校", en: "School", ja: "学校"), Text3(zh: "節日", en: "Holidays", ja: "行事")],
                 medium: Text3(zh: "不織布、珠子", en: "Felt & beads", ja: "フェルト、ビーズ")),
            Spec(title: Text3(zh: "我的家", en: "My House", ja: "わたしのおうち"), kind: .flat, child: kid2,
                 date: day(2026, 2, 20), tags: [tagFamily], medium: Text3(zh: "蠟筆、紙", en: "Crayons", ja: "クレヨン、画用紙")),
            Spec(title: Text3(zh: "動物園", en: "At the Zoo", ja: "どうぶつえん"), kind: .flat, child: kid1,
                 date: day(2025, 9, 2), tags: [Text3(zh: "動物", en: "Animals", ja: "動物")]),
            Spec(title: Text3(zh: "生日禮物", en: "Birthday Gift", ja: "誕生日プレゼント"), kind: .craft, child: kid2,
                 date: day(2025, 12, 24), tags: [tagBirthday], favorite: true),
            Spec(title: Text3(zh: "恐龍世界", en: "Dino World", ja: "きょうりゅうの世界"), kind: .flat, child: kid1,
                 date: day(2025, 4, 18), tags: [Text3(zh: "恐龍", en: "Dinosaurs", ja: "恐竜")]),
        ]
        var ids: [UUID] = []
        var works: [Artwork] = []
        for (i, s) in specs.enumerated() {
            let a: Artwork
            if i == 0 {
                a = flatSource
            } else if i == 1 {
                a = craftSource
            } else {
                let src = s.kind == .flat ? flatSource : craftSource
                a = Artwork(kind: s.kind, child: hasChildren ? s.child : nil, capturedAt: s.date,
                            originalImageData: src.originalImageData ?? Data())
                a.recipe = src.recipe
                a.renderedImageData = src.renderedImageData
                a.thumbnailData = src.thumbnailData
                a.pixelWidth = src.pixelWidth
                a.pixelHeight = src.pixelHeight
                a.renderVersion = 1
                a.processingState = src.processingState
                context.insert(a)
            }
            a.child = hasChildren ? s.child : nil
            a.capturedAt = s.date
            a.title = s.title.value
            a.tags = s.tags.map(\.value)
            a.isFavorite = s.favorite
            a.medium = s.medium.value
            a.isKept = true
            a.keptAt = Date().addingTimeInterval(Double(-i) * 3600)
            ids.append(a.id)
            works.append(a)
        }
        if mixedShapes { reshape(works) }
        // 孩子說 on the featured placard.
        flatSource.note = AppLanguage.pick(zh: "這是我生日那天，大家一起玩氣球！",
                                           en: "It was my birthday and we all played with balloons!",
                                           ja: "わたしのたんじょうびに、みんなでふうせんであそんだよ！")

        // Fresh captures still in the editor (上一張還沒收進) — only for the scenarios that show one.
        var pendingFlatID = ids[0], pendingCraftID = ids[1]
        if ["edit-flat", "crop", "crop-loupe", "adjust", "adjust-wide", "brush", "label", "paywall", "pending"].contains(scenario ?? "") {
            let p = Artwork(kind: .flat, child: kid1, capturedAt: Date(), originalImageData: flatData)
            context.insert(p)
            p.isKept = false
            var recipe = flatSource.recipe
            if scenario == "adjust-wide" { recipe.rotateClockwise() }   // UI round 4: a landscape drawing with a panel open
            p.recipe = recipe
            p.renderedImageData = flatSource.renderedImageData
            p.thumbnailData = flatSource.thumbnailData
            p.pixelWidth = flatSource.pixelWidth
            p.pixelHeight = flatSource.pixelHeight
            p.processingState = .done
            pendingFlatID = p.id
        }
        if ["edit-craft", "brush-craft", "adjust-craft", "kind-switched"].contains(scenario ?? "") {
            let p = Artwork(kind: .craft, child: kid2, capturedAt: Date(), originalImageData: craftData)
            context.insert(p)
            p.isKept = false
            p.recipe = craftSource.recipe
            pendingCraftID = p.id
        }
        // 1.5 kind-ask: the craft photo, taken as a drawing (the editor renders it as one, under the question).
        if scenario == "kind-ask" {
            let p = Artwork(kind: .flat, child: kid2, capturedAt: Date(), originalImageData: craftData)
            context.insert(p)
            p.isKept = false
            pendingFlatID = p.id
        }
        try? context.save()
        return Seeded(session: [ids[0], ids[2]], featured: ids[0], pendingFlat: pendingFlatID, pendingCraft: pendingCraftID)
    }
}
