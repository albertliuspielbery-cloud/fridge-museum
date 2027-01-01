import Darwin
import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// 已掛上冰箱！ over the home (round 4): every keep ends here, so the whole app runs through it — an empty fridge that gets
/// its first work, one after another, scrolling under the banner, with the sticky note — and has to come to rest.
@MainActor
@Suite(.serialized)
struct HomeBannerTests {
    struct Device: Sendable, CustomTestStringConvertible {
        var name: String
        var size: CGSize
        var top: CGFloat
        var bottom: CGFloat
        var regular = false
        var text: UIContentSizeCategory = .large
        var reduceMotion = false
        var testDescription: String { name }
    }

    nonisolated static let pro = Device(name: "18 Pro", size: CGSize(width: 402, height: 874), top: 62, bottom: 34)
    nonisolated static let devices = [
        pro,
        Device(name: "SE", size: CGSize(width: 375, height: 667), top: 20, bottom: 0),
        Device(name: "18 Pro, Reduce Motion", size: pro.size, top: 62, bottom: 34, reduceMotion: true),
        Device(name: "18 Pro, AX5", size: pro.size, top: 62, bottom: 34, text: .accessibilityExtraExtraExtraLarge),
        Device(name: "iPad", size: CGSize(width: 1032, height: 1376), top: 24, bottom: 20, regular: true),
        Device(name: "iPad, sideways", size: CGSize(width: 1376, height: 1032), top: 24, bottom: 20, regular: true),
    ]

    /// The app (or one of its screens) in a window of its own, with its own in-memory museum.
    @MainActor
    final class Stage {
        let app: AppModel
        let container = ArchiveStore.makeContainer(inMemory: true)
        let window: UIWindow
        let host: UIViewController
        private let suite = "HomeBannerTests-\(UUID().uuidString)"
        var context: ModelContext { container.mainContext }

        init<Screen: View>(_ device: Device, screen: (AppModel) -> Screen) throws {
            let app = AppModel(milestoneDefaults: try #require(UserDefaults(suiteName: suite)))
            app.store.familyAccess.grant()   // no quota in the way
            OnboardingCoordinator.shared.isPresented = false
            let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
            let window = UIWindow(windowScene: scene)
            let stage = UIViewController()
            window.frame = CGRect(x: 0, y: 0, width: 1500, height: 1500)
            window.rootViewController = stage
            let root = screen(app)
                .environment(app)
                .environment(app.store.purchases)
                .environment(app.store.quota)
                .environment(\._accessibilityReduceMotion, device.reduceMotion)
                .font(.fmBody())
                .tint(Palette.teal)
                .modelContainer(container)
            let host = UIHostingController(rootView: root)
            host.traitOverrides.horizontalSizeClass = device.regular ? .regular : .compact
            host.traitOverrides.verticalSizeClass = .regular
            host.traitOverrides.preferredContentSizeCategory = device.text
            host.additionalSafeAreaInsets = UIEdgeInsets(top: device.top, left: 0, bottom: device.bottom, right: 0)
            stage.addChild(host)
            host.view.frame = CGRect(origin: CGPoint(x: 20, y: 80), size: device.size)
            stage.view.addSubview(host.view)
            host.didMove(toParent: stage)
            window.isHidden = false
            window.layoutIfNeeded()
            self.app = app
            self.window = window
            self.host = host
        }

        func close() {
            app.toast = nil
            window.isHidden = true
            window.rootViewController = nil
            UserDefaults().removePersistentDomain(forName: suite)
        }

        static let picture: UIImage = {
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            return UIGraphicsImageRenderer(size: CGSize(width: 680, height: 960), format: format).image { c in
                UIColor.white.setFill()
                c.fill(CGRect(x: 0, y: 0, width: 680, height: 960))
                UIColor.systemRed.setFill()
                c.cgContext.fillEllipse(in: CGRect(x: 120, y: 240, width: 440, height: 440))
            }
        }()

        /// A finished drawing that waits to be kept.
        func capture() throws -> Artwork {
            let a = Artwork(kind: .flat, child: nil, capturedAt: Date(), originalImageData: Data([1]))
            let jpeg = Self.picture.jpegData(compressionQuality: 0.8)
            a.renderedImageData = jpeg
            a.thumbnailData = jpeg
            a.pixelWidth = 680
            a.pixelHeight = 960
            a.processingState = .done
            a.isKept = false
            a.originDeviceID = DeviceIdentity.storedID
            context.insert(a)
            try context.save()
            return a
        }

        /// 收進這次 for a new drawing: the banner, with the print that flies into Bibi.
        func keepOne() throws {
            let artwork = try capture()
            #expect(app.keep(artwork, context: context, preview: Self.picture))
        }

        func scroll(to y: CGFloat) {
            func page(in view: UIView) -> UIScrollView? {
                if let scroll = view as? UIScrollView, scroll.bounds.height > 300 { return scroll }
                for child in view.subviews {
                    if let found = page(in: child) { return found }
                }
                return nil
            }
            guard let scroll = page(in: host.view) else { return }
            scroll.setContentOffset(CGPoint(x: 0, y: y - scroll.adjustedContentInset.top), animated: true)
        }

        /// How busy the main thread is over `seconds` (1: it never stops).
        func load(for seconds: Double) async throws -> Double {
            let clock = ContinuousClock()
            let start = clock.now, before = clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID)
            try await Task.sleep(for: .seconds(seconds))
            let used = Double(clock_gettime_nsec_np(CLOCK_THREAD_CPUTIME_ID) - before) / 1e9
            return used / ((clock.now - start) / .seconds(1))
        }
    }

    /// The whole flow in the real app, on every layout.
    @Test(arguments: HomeBannerTests.devices)
    func theHomeComesToRestUnderTheBanner(device: Device) async throws {
        let stage = try Stage(device) { _ in RootView() }
        defer { stage.close() }
        try await Task.sleep(for: .milliseconds(700))

        // The first work on an empty fridge: the privacy line leaves, the door changes and the banner comes, all at once.
        try stage.keepOne()
        try await Task.sleep(for: .milliseconds(300))
        // The next one while that banner is still there.
        try stage.keepOne()
        try await Task.sleep(for: .milliseconds(300))
        // The page scrolls away under it, and back.
        stage.scroll(to: 40)
        try await Task.sleep(for: .milliseconds(500))
        stage.scroll(to: 0)
        try await Task.sleep(for: .milliseconds(500))
        // One more, with the sticky note (上一張還沒收進) on the door.
        _ = try stage.capture()
        try stage.keepOne()
        try await Task.sleep(for: .milliseconds(1600))   // the banner and Bibi have moved

        #expect(stage.app.toast?.isCelebration == true)
        #expect(try await stage.load(for: 0.8) < 0.5)    // still up, and nothing moves any more
        #expect(AppModel.museumCount(context: stage.context) == 3)
    }

    /// Where the home wants the banner, every time it says so.
    @MainActor
    private final class Log { var places: [CGFloat?] = [] }

    /// The home on its own, telling a log instead of RootView.
    private struct Home: View {
        let app: AppModel
        let log: Log
        @State private var place: CGFloat?

        var body: some View {
            NavigationStack {
                HomeView(open: { _ in }, showSettings: {},
                         bannerTop: Binding(get: { place }, set: { place = $0; log.places.append($0) }))
            }
            .animation(.spring(duration: 0.35, bounce: 0.3), value: app.toast)
        }
    }

    /// Where the phone's home wants the banner is added up, not measured, so it stays put while the page under it
    /// animates.
    @Test func theBannersPlaceHoldsStillWhileThePageAnimates() async throws {
        let log = Log()
        let stage = try Stage(Self.pro) { Home(app: $0, log: log) }
        defer { stage.close() }
        // (While the screen opens its navigation bar goes away under it, which counts as scrolling for a moment.)
        try await Task.sleep(for: .milliseconds(700))
        #expect(log.places.last == 60)                   // 4 + 44 + 12: the freezer's top
        let open = log.places.count
        try stage.keepOne()
        try await Task.sleep(for: .milliseconds(900))
        #expect(log.places.count == open, "\(log.places)")
        // Scrolled away the banner goes to the top of the screen; back at the top it is on the door again.
        stage.scroll(to: 40)
        try await Task.sleep(for: .milliseconds(700))
        #expect(log.places.last == .some(nil))
        stage.scroll(to: 0)
        try await Task.sleep(for: .milliseconds(700))
        #expect(log.places.last == 60 && log.places.count == open + 2, "\(log.places)")
    }

    /// On an iPad it is the top of the screen, whatever the first layouts looked like (one of them was a phone's, and its
    /// place stayed).
    @Test(arguments: HomeBannerTests.devices.filter(\.regular))
    func onAnIPadTheBannerIsAtTheTop(device: Device) async throws {
        let log = Log()
        let stage = try Stage(device) { Home(app: $0, log: log) }
        defer { stage.close() }
        try await Task.sleep(for: .milliseconds(700))
        #expect(log.places.last == .some(nil), "\(log.places)")
    }
}
