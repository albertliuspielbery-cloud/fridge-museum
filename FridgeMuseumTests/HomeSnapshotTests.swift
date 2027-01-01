import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// TEMPORARY (branch fix/ui4-home-snap, never merged): draws the home in many sizes and states and writes JPEGs next to
/// the repo (build/snaps, uploaded as an artifact), so the layout can be looked at without the shared screenshot run.
@MainActor
struct HomeSnapshotTests {
    struct Device { let name: String; let size: CGSize; let top: CGFloat; let bottom: CGFloat; var pad = false }
    static let pro = Device(name: "pro", size: CGSize(width: 402, height: 874), top: 62, bottom: 34)
    static let se = Device(name: "se", size: CGSize(width: 375, height: 667), top: 20, bottom: 0)
    static let mini = Device(name: "mini", size: CGSize(width: 375, height: 812), top: 50, bottom: 34)
    static let max = Device(name: "max", size: CGSize(width: 440, height: 956), top: 62, bottom: 34)
    static let pad13 = Device(name: "pad13", size: CGSize(width: 1032, height: 1376), top: 24, bottom: 20, pad: true)
    static let pad13L = Device(name: "pad13L", size: CGSize(width: 1376, height: 1032), top: 24, bottom: 20, pad: true)
    static let pad11 = Device(name: "pad11", size: CGSize(width: 834, height: 1210), top: 24, bottom: 20, pad: true)
    static let pad11L = Device(name: "pad11L", size: CGSize(width: 1210, height: 834), top: 24, bottom: 20, pad: true)
    static let padMini = Device(name: "padmini", size: CGSize(width: 744, height: 1133), top: 24, bottom: 20, pad: true)
    static let padMiniL = Device(name: "padminiL", size: CGSize(width: 1133, height: 744), top: 24, bottom: 20, pad: true)
    static let lang = AppLanguage.pick(zh: "zh", en: "en", ja: "ja")
    static let split = Device(name: "split", size: CGSize(width: 678, height: 1032), top: 24, bottom: 20, pad: true)

    private var folder: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("build/snaps/\(Self.lang)")
    }

    private struct Host: View {
        let app: AppModel
        let container: ModelContainer
        var body: some View {
            NavigationStack {
                HomeView(open: { _ in }, showSettings: {})
            }
            .environment(app)
            .environment(app.store.purchases)
            .environment(app.store.quota)
            .font(.fmBody())
            .lineSpacing(FMFont.wrappedLineSpacing)
            .tint(Palette.teal)
            .modelContainer(container)
        }
    }

    private func shoot(_ name: String, _ device: Device, app: AppModel, container: ModelContainer, dark: Bool = false,
                       text: UIContentSizeCategory = .large) async throws {
        print("SHOT \(Self.lang) \(device.name)-\(name) \(Date())")
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1500, height: 1640)
        let root = UIViewController()
        window.rootViewController = root
        let host = UIHostingController(rootView: Host(app: app, container: container))
        host.overrideUserInterfaceStyle = dark ? .dark : .light
        host.traitOverrides.horizontalSizeClass = device.pad ? .regular : .compact
        host.traitOverrides.verticalSizeClass = .regular
        host.traitOverrides.preferredContentSizeCategory = text
        host.additionalSafeAreaInsets = UIEdgeInsets(top: device.top, left: 0, bottom: device.bottom, right: 0)
        root.addChild(host)
        host.view.frame = CGRect(origin: CGPoint(x: 40, y: 120), size: device.size)
        root.view.addSubview(host.view)
        host.didMove(toParent: root)
        window.isHidden = false
        window.layoutIfNeeded()
        try await Task.sleep(for: .milliseconds(900))
        let format = UIGraphicsImageRendererFormat()
        format.scale = device.pad ? 1.5 : 2
        format.opaque = true
        let image = UIGraphicsImageRenderer(size: device.size, format: format).image { _ in
            host.view.drawHierarchy(in: CGRect(origin: .zero, size: device.size), afterScreenUpdates: true)
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try image.jpegData(compressionQuality: 0.88)?.write(to: folder.appendingPathComponent("\(device.name)-\(name).jpg"))
        window.isHidden = true
        window.rootViewController = nil
    }

    /// A museum like DemoMode's, made by hand: a processed page and a craft, and copies of them in other shapes.
    private func museum(app: AppModel, context: ModelContext, children: Bool = true, name: String? = nil) async throws -> [Artwork] {
        func sample(_ n: String) throws -> Data { try Data(contentsOf: try #require(Bundle.main.url(forResource: n, withExtension: "jpg"))) }
        func date(_ y: Int, _ m: Int, _ d: Int) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d, hour: 12))! }
        let a = Child(name: name ?? AppLanguage.pick(zh: "小明", en: "Mia", ja: "はると"), birthday: date(2020, 5, 3), avatarColorHex: Palette.avatarHexes[0])
        let b = Child(name: AppLanguage.pick(zh: "小美", en: "Leo", ja: "ひまり"), birthday: date(2022, 9, 12), avatarColorHex: Palette.avatarHexes[4])
        if children { context.insert(a); context.insert(b) }
        app.currentChildID = children ? a.id : nil
        let page = Artwork(kind: .flat, child: children ? a : nil, capturedAt: date(2026, 3, 14), originalImageData: try sample("sample-flat"))
        let craft = Artwork(kind: .craft, child: children ? a : nil, capturedAt: date(2025, 10, 8), originalImageData: try sample("sample-craft"))
        context.insert(page); context.insert(craft)
        await app.autoProcess(page, context: context)
        await app.autoProcess(craft, context: context)
        let titles = AppLanguage.pick(zh: ["氣球派對", "國旗勞作", "我的家", "動物園", "生日禮物", "恐龍世界"],
                                      en: ["Balloon Party", "Flag Craft", "My House", "At the Zoo", "Birthday Gift", "Dino World"],
                                      ja: ["ふうせんパーティー", "旗の工作", "わたしのおうち", "どうぶつえん", "誕生日プレゼント", "きょうりゅうの世界"])
        var works: [Artwork] = []
        for (i, title) in titles.enumerated() {
            let source = i == 1 || i == 4 ? craft : page
            let w: Artwork
            if i == 0 { w = page } else if i == 1 { w = craft } else {
                w = Artwork(kind: source.kind, child: children ? (i == 2 || i == 4 ? b : a) : nil, capturedAt: date(2025, 9 + i % 3, 2 + i), originalImageData: Data([1]))
                w.recipe = source.recipe
                w.renderedImageData = source.renderedImageData; w.thumbnailData = source.thumbnailData
                w.pixelWidth = source.pixelWidth; w.pixelHeight = source.pixelHeight
                w.renderVersion = 1; w.processingState = .done
                context.insert(w)
            }
            w.title = title; w.isKept = true; w.keptAt = Date().addingTimeInterval(Double(-i) * 3600)
            works.append(w)
        }
        try context.save()
        return works
    }

    private func cut(_ w: Artwork, _ r: CGRect) {
        guard let data = w.renderedImageData, let page = UIImage(data: data)?.cgImage else { return }
        let box = CGRect(x: r.minX * CGFloat(page.width), y: r.minY * CGFloat(page.height), width: r.width * CGFloat(page.width),
                         height: r.height * CGFloat(page.height)).integral
        guard let piece = page.cropping(to: box), let jpeg = UIImage(cgImage: piece).jpegData(compressionQuality: 0.9) else { return }
        w.renderedImageData = jpeg; w.thumbnailData = jpeg; w.pixelWidth = piece.width; w.pixelHeight = piece.height; w.renderVersion += 1
    }

    /// 美術館「選取」's bar: as it was (an HStack) and as it is, on three phones and with large text.
    @Test func drawSelectionBar() async throws {
        let a = Child(name: AppLanguage.pick(zh: "小明", en: "Mia", ja: "はると"), birthday: nil, avatarColorHex: Palette.avatarHexes[0])
        func bar(_ saving: Bool = false) -> MuseumSelectionBar {
            MuseumSelectionBar(count: 2, children: [a], saving: saving, onChild: { _ in }, onTags: {}, onDate: {}, onFavorite: { _ in },
                               onRotate: { _ in }, onSave: {}, onDelete: {})
        }
        struct Sheet: View {
            let width: CGFloat
            let rows: [AnyView]
            var body: some View {
                VStack(spacing: 10) { ForEach(rows.indices, id: \.self) { i in rows[i].frame(width: width) } }
                    .frame(width: 440).font(.fmBody()).tint(Palette.teal).background(Color.gray)
            }
        }
        for (name, width, text) in [("375", 375, UIContentSizeCategory.large), ("402", 402, .large), ("440", 440, .large),
                                    ("375-xxl", 375, .extraExtraLarge), ("402-ax3", 402, .accessibilityExtraLarge)] as [(String, CGFloat, UIContentSizeCategory)] {
            print("SHOT \(Self.lang) bar-\(name) \(Date())")
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            let root = UIViewController()
            window.rootViewController = root
            let host = UIHostingController(rootView: Sheet(width: width, rows: [
                AnyView(HStack(spacing: 0) { bar().items }.padding(.horizontal, 8).padding(.vertical, 6).background(Palette.counter)),
                AnyView(bar()), AnyView(bar(true)),
            ]))
            host.traitOverrides.preferredContentSizeCategory = text
            root.addChild(host)
            host.view.frame = CGRect(x: 0, y: 100, width: 440, height: 360)
            root.view.addSubview(host.view)
            host.didMove(toParent: root)
            window.isHidden = false
            window.layoutIfNeeded()
            try await Task.sleep(for: .milliseconds(500))
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let image = UIGraphicsImageRenderer(size: host.view.bounds.size, format: format).image { _ in
                host.view.drawHierarchy(in: host.view.bounds, afterScreenUpdates: true)
            }
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try image.jpegData(compressionQuality: 0.88)?.write(to: folder.appendingPathComponent("bar-\(name).jpg"))
            window.isHidden = true
            window.rootViewController = nil
        }
    }

    /// The celebration banner in the whole app (RootView): first work, two in a row, scrolled, with the sticky note.
    @Test func drawBanner() async throws {
        let full = Self.lang == "zh"
        let pro = HomeBannerTests.Device(name: "pro", size: Self.pro.size, top: 62, bottom: 34)
        let se = HomeBannerTests.Device(name: "se", size: Self.se.size, top: 20, bottom: 0)
        let big = HomeBannerTests.Device(name: "pro-ax5", size: Self.pro.size, top: 62, bottom: 34, text: .accessibilityExtraExtraExtraLarge)
        let pad = HomeBannerTests.Device(name: "pad13", size: Self.pad13.size, top: 24, bottom: 20, regular: true)
        let still = HomeBannerTests.Device(name: "pro-still", size: Self.pro.size, top: 62, bottom: 34, reduceMotion: true)
        for device in full ? [pro, se, big, pad, still] : [pro, se] {
            let stage = try HomeBannerTests.Stage(device) { _ in RootView() }
            func draw(_ name: String) throws {
                print("SHOT \(Self.lang) \(device.name)-banner-\(name) \(Date())")
                let format = UIGraphicsImageRendererFormat()
                format.scale = device.regular ? 1.5 : 2
                format.opaque = true
                let image = UIGraphicsImageRenderer(size: device.size, format: format).image { _ in
                    stage.host.view.drawHierarchy(in: CGRect(origin: .zero, size: device.size), afterScreenUpdates: true)
                }
                try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                try image.jpegData(compressionQuality: 0.88)?.write(to: folder.appendingPathComponent("\(device.name)-banner-\(name).jpg"))
            }
            try await Task.sleep(for: .milliseconds(700))
            try stage.keepOne()
            try await Task.sleep(for: .milliseconds(180))
            try draw("1-coming")
            try await Task.sleep(for: .milliseconds(1400))
            try draw("2-first")
            try stage.keepOne()
            try await Task.sleep(for: .milliseconds(1500))
            try draw("3-second")
            stage.scroll(to: 40)
            try await Task.sleep(for: .milliseconds(900))
            try draw("4-scrolled")
            stage.scroll(to: 0)
            _ = try stage.capture()
            try stage.keepOne()
            try await Task.sleep(for: .milliseconds(1500))
            try draw("5-note")
            stage.close()
        }
    }

    @Test func draw() async throws {
        let full = Self.lang == "zh"
        let app = AppModel()
        app.store.quota.resetForTesting()
        let empty = ArchiveStore.makeContainer(inMemory: true)
        for d in full ? [Self.pro, Self.se, Self.mini, Self.max, Self.pad13, Self.pad13L, Self.pad11, Self.pad11L, Self.padMini, Self.split]
                      : [Self.pro, Self.se, Self.pad13] {
            try await shoot("empty", d, app: app, container: empty)
        }
        if full {
            try await shoot("empty-dark", Self.pro, app: app, container: empty, dark: true)
            try await shoot("empty-ax3", Self.pro, app: app, container: empty, text: .accessibilityExtraLarge)
        }

        let container = ArchiveStore.makeContainer(inMemory: true)
        let context = container.mainContext
        let works = try await museum(app: app, context: context)
        print("SNAP sizes", works.map { "\($0.pixelWidth)x\($0.pixelHeight)" })
        func session(_ n: Int) { app.sessionArtworkIDs = [works[0], works[2], works[1], works[3], works[4], works[5]].prefix(n).reversed().map(\.id) }
        for w in works.prefix(2) { app.store.recordKeep(kind: .flat, artworkID: w.id) }

        session(2)
        for d in full ? [Self.pro, Self.se, Self.mini, Self.max, Self.pad13, Self.pad13L, Self.pad11, Self.pad11L, Self.padMini, Self.padMiniL, Self.split]
                      : [Self.pro, Self.se, Self.pad13, Self.pad11L, Self.split] {
            try await shoot("two", d, app: app, container: container)
        }
        if full {
            try await shoot("two-dark", Self.pro, app: app, container: container, dark: true)
            try await shoot("two-dark", Self.pad13, app: app, container: container, dark: true)
        }
        try await shoot("two-xxxl", Self.pro, app: app, container: container, text: .extraExtraExtraLarge)
        try await shoot("two-ax5", Self.pro, app: app, container: container, text: .accessibilityExtraExtraExtraLarge)
        try await shoot("two-ax1", Self.se, app: app, container: container, text: .accessibilityMedium)
        if full { try await shoot("two-ax5", Self.pad13, app: app, container: container, text: .accessibilityExtraExtraExtraLarge) }
        session(1)
        for d in full ? [Self.pro, Self.se, Self.pad13, Self.pad13L, Self.pad11] : [Self.pro, Self.se] {
            try await shoot("one", d, app: app, container: container)
        }
        session(5)
        for d in full ? [Self.pro, Self.se, Self.max, Self.pad13, Self.pad13L, Self.pad11, Self.pad11L, Self.padMini] : [Self.pro, Self.se] {
            try await shoot("five", d, app: app, container: container)
        }
        if full {
            session(0)
            for d in [Self.pro, Self.pad13L] { try await shoot("recent", d, app: app, container: container) }
        }
        app.currentChildID = nil
        session(2)
        if full { try await shoot("unassigned", Self.pro, app: app, container: container) }
        app.store.recordKeep(kind: .flat, artworkID: UUID())
        for d in full ? [Self.pro, Self.se, Self.pad13] : [Self.pro, Self.se] { try await shoot("out", d, app: app, container: container) }
        for w in works { w.keptAt = Date().addingTimeInterval(-40 * 86_400) }
        for d in full ? [Self.pro, Self.se, Self.pad13, Self.pad11] : [Self.pro, Self.se] { try await shoot("backup", d, app: app, container: container) }
        for w in works { w.keptAt = Date() }

        // Every shape.
        if full {
            cut(works[1], CGRect(x: 0, y: 0.35, width: 1, height: 0.25))
            cut(works[2], CGRect(x: 0, y: 0.5, width: 1, height: 0.5))
            cut(works[3], CGRect(x: 0.36, y: 0, width: 0.27, height: 1))
            try context.save()
            session(6)
            for d in [Self.pro, Self.se, Self.pad13] { try await shoot("shapes", d, app: app, container: container) }
        }

        // A capture not kept yet on top.
        let p = Artwork(kind: .flat, child: nil, capturedAt: Date(), originalImageData: Data([1]))
        p.recipe = works[0].recipe
        p.renderedImageData = works[0].renderedImageData; p.thumbnailData = works[0].thumbnailData
        p.pixelWidth = works[0].pixelWidth; p.pixelHeight = works[0].pixelHeight; p.processingState = .done
        p.isKept = false
        context.insert(p)
        try context.save()
        session(2)
        for d in full ? [Self.pro, Self.se, Self.max, Self.pad13, Self.pad13L, Self.pad11, Self.pad11L, Self.padMini] : [Self.pro, Self.se] {
            try await shoot("pending", d, app: app, container: container)
        }

        if full {
            let nobody = ArchiveStore.makeContainer(inMemory: true)
            let free = AppModel()
            let loose = try await museum(app: free, context: nobody.mainContext, children: false)
            free.sessionArtworkIDs = loose.prefix(4).map(\.id)
            try await shoot("nochild", Self.pro, app: free, container: nobody)
        }
        let long = ArchiveStore.makeContainer(inMemory: true)
        let named = AppModel()
        let theirs = try await museum(app: named, context: long.mainContext, name: AppLanguage.pick(zh: "歐陽小明明", en: "Charlotte", ja: "はるとくん"))
        named.sessionArtworkIDs = theirs.prefix(4).map(\.id)
        for d in [Self.pro, Self.se] { try await shoot("longname", d, app: named, container: long) }
    }
}
