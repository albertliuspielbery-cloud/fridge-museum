import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// While something animates, SwiftUI may lay out on a background thread. A choice of `ViewThatFits` that is needed there
/// for the first time is built there too, and a `ForEach` inside it then calls its closure there. That closure belongs to
/// the main actor: Swift 6 checks it and stops the app (1/1: 已掛上冰箱！ over the home, with a placard whose line had to
/// break). So the choices of `ViewThatFits` are written out, or are one Text with line breaks.
struct LayoutThreadRuleTests {
    /// 付費頁's headline: nothing animates its width.
    private static let exceptions: Set<String> = ["PaywallView.swift"]

    @Test func viewThatFitsBuildsNothingWithForEach() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FridgeMuseum")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "swift" }
        try #require(files.count > 50, "app sources not found at \(root.path)")
        var found: [String] = []
        var uses = 0
        for url in files where !Self.exceptions.contains(url.lastPathComponent) {
            var depth = 0   // braces open since the one of ViewThatFits; 0: outside of it
            for (i, line) in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                let code = line.components(separatedBy: "//").first ?? ""
                var inside = Substring(code)
                if depth == 0 {
                    guard let name = code.range(of: "ViewThatFits"),
                          let brace = code[name.upperBound...].firstIndex(of: "{") else { continue }
                    inside = code[brace...]
                    uses += 1
                }
                if inside.contains("ForEach") { found.append("\(url.lastPathComponent):\(i + 1)") }
                depth += inside.filter { $0 == "{" }.count - inside.filter { $0 == "}" }.count
            }
        }
        #expect(uses > 5)
        #expect(found.isEmpty, "ForEach inside ViewThatFits: \(found.joined(separator: ", "))")
    }

    /// The same with the real card: its lines break for the first time in the middle of an animation.
    @MainActor
    @Test func aPlacardMayGetNarrowerWhileItAnimates() async throws {
        struct Screen: View {
            @State private var width: CGFloat = 340

            var body: some View {
                VStack {
                    ForEach(0..<8, id: \.self) { i in
                        Placard(title: "氣球派對", lines: ["小明 · 5歲\(i)個月 · 彩色筆、紙"], compact: true)
                            .frame(width: width - CGFloat(i) * 6)
                    }
                }
                .onAppear { withAnimation(.linear(duration: 0.5)) { width = 130 } }
            }
        }
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Screen())
        window.isHidden = false
        try await Task.sleep(for: .milliseconds(900))
        #expect(!window.isHidden)   // and the app is still here
        window.isHidden = true
    }
}
