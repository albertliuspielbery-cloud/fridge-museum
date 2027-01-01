import os
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// TEMPORARY experiment (never merged): on which thread the closures of a ViewThatFits choice run when the choice is
/// needed for the first time in the middle of an animation.
nonisolated final class ThreadLog: Sendable {
    private let counts = OSAllocatedUnfairLock(initialState: [String: [Bool: Int]]())

    func note(_ name: String) {
        let main = pthread_main_np() == 1
        counts.withLock { $0[name, default: [:]][main, default: 0] += 1 }
    }

    /// A row of a ForEach that belongs to no actor: it can be called anywhere, and says where it was.
    func row(_ name: String) -> (Int) -> Text {
        { i in
            self.note(name)
            return Text(verbatim: "\(name) \(i)")
        }
    }

    func drawing(_ name: String) -> (inout GraphicsContext, CGSize) -> Void {
        { context, size in
            self.note(name)
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red))
        }
    }

    func reader(_ name: String) -> (GeometryProxy) -> Color {
        { _ in
            self.note(name)
            return Color.red
        }
    }

    var lines: [String] {
        counts.withLock { all in
            all.sorted { $0.key < $1.key }.map { "\($0.key): main \($0.value[true] ?? 0), other \($0.value[false] ?? 0)" }
        }
    }
}

private struct ProbeLayout: Layout {
    let log: ThreadLog

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        log.note("(layout pass)")
        return subviews.first?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: proposal)
    }
}

/// Something that moves all the time. While it does, SwiftUI draws the frames on its display link's own thread, and a
/// change of state in the meantime is worked out there too (ViewGraph.updateOutputsAsync → GraphHost.runTransaction).
private struct Mover: View {
    @State private var moved = false

    var body: some View {
        Color.blue.frame(width: 12, height: 12).offset(x: moved ? 120 : -120)
            .task {
                try? await Task.sleep(for: .milliseconds(200))
                withAnimation(.linear(duration: 2.2)) { moved = true }
            }
    }
}

/// A layout whose width animates: every frame of it is laid out.
private struct Squeeze: Layout {
    var width: CGFloat
    let log: ThreadLog

    var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        log.note("(layout pass)")
        return CGSize(width: width, height: subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// Eight rows whose first choice stops fitting one after another, in the middle of an animation.
private struct Squeezing<Choice: View>: View {
    let log: ThreadLog
    let choice: () -> Choice
    @State private var squeezed = false

    var body: some View {
        VStack(spacing: 1) {
            ForEach(0..<8, id: \.self) { i in
                Squeeze(width: squeezed ? 60 : 340, log: log) {
                    ViewThatFits(in: .horizontal) {
                        Color.clear.frame(width: 300 - CGFloat(i) * 25, height: 8)
                        choice()
                    }
                }
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            withAnimation(.linear(duration: 1)) { squeezed = true }
        }
    }
}

/// The same in steps, while something else moves and the main thread has more to do after every step.
private struct Narrowing<Choice: View>: View {
    let log: ThreadLog
    let choice: () -> Choice
    @State private var width: CGFloat = 340

    var body: some View {
        VStack(spacing: 1) {
            Mover()
            ForEach(0..<8, id: \.self) { i in
                ProbeLayout(log: log) {
                    ViewThatFits(in: .horizontal) {
                        Color.clear.frame(width: 300 - CGFloat(i) * 25, height: 8)
                        choice()
                    }
                }
                .frame(width: width)
            }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            while width > 60 {
                width -= 14
                usleep(40_000)   // busy: the next frames come before the main thread gets to this change
                try? await Task.sleep(for: .milliseconds(15))
            }
        }
    }
}

private struct RowsInAView: View {
    let log: ThreadLog
    let name: String

    var body: some View {
        let _ = log.note("\(name), its body")
        VStack { ForEach(0..<2, id: \.self, content: log.row(name)) }
    }
}

/// A view in a view: the outer body is asked for first, the inner one later.
private struct RowsInAViewInAView: View {
    let log: ThreadLog
    let name: String
    var body: some View { RowsInAView(log: log, name: name).padding(1) }
}

private struct StateRows: View {
    let log: ThreadLog
    let name: String
    @State private var count = 2
    var body: some View {
        let _ = log.note("\(name), its body")
        VStack { ForEach(0..<count, id: \.self, content: log.row(name)) }
    }
}

private struct ProbeStyle: ButtonStyle {
    let log: ThreadLog
    func makeBody(configuration: Configuration) -> some View {
        let _ = log.note("ButtonStyle.makeBody")
        configuration.label
    }
}

private struct ProbeModifier: ViewModifier {
    let log: ThreadLog
    func body(content: Content) -> some View {
        let _ = log.note("ViewModifier.body")
        content
    }
}

/// Lazy containers outside ViewThatFits that need more rows while they grow.
private struct Growing: View {
    let log: ThreadLog
    let grid: Bool
    @State private var height: CGFloat = 60

    var body: some View {
        VStack {
            Mover()
            content
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            while height < 700 {
                height += 32
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }

    private var content: some View {
        ProbeLayout(log: log) {
            ScrollView {
                if grid {
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())]) {
                        ForEach(0..<160, id: \.self, content: log.row("LazyVGrid, no ViewThatFits"))
                    }
                } else {
                    LazyVStack { ForEach(0..<160, id: \.self, content: log.row("LazyVStack, no ViewThatFits")) }
                }
            }
        }
        .frame(width: 300, height: height)
    }
}

/// Something that is there all the time and gets wider and narrower in an animation.
private struct Resizing<Content: View>: View {
    let log: ThreadLog
    let content: () -> Content
    @State private var width: CGFloat = 340

    var body: some View {
        VStack {
            Mover()
            ProbeLayout(log: log) { content() }
                .frame(width: width, height: 60)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            while width > 60 {
                width -= 14
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }
}

@MainActor
private func show(_ screen: some View, for seconds: Double = 2.4) async throws {
    let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    let window = UIWindow(windowScene: scene)
    window.rootViewController = UIHostingController(rootView: screen)
    window.isHidden = false
    try await Task.sleep(for: .seconds(seconds))
    window.isHidden = true
    window.rootViewController = nil
}

/// Counts, without stopping the app.
@MainActor
@Suite(.serialized)
struct LayoutThreadProbeTests {
    private func probe(_ name: String, _ choice: @escaping (ThreadLog) -> some View) async throws {
        let squeezing = ThreadLog(), narrowing = ThreadLog()
        try await show(Squeezing(log: squeezing) { choice(squeezing) }, for: 1.6)
        try await show(Narrowing(log: narrowing) { choice(narrowing) }, for: 2.2)
        for (how, log) in [("animated", squeezing), ("busy", narrowing)] {
            for line in log.lines { print("PROBE iOS \(UIDevice.current.systemVersion) [\(name), \(how)] \(line)") }
        }
    }

    @Test func choices() async throws {
        try await probe("1 direct") { log in VStack { ForEach(0..<2, id: \.self, content: log.row("rows")) } }
        try await probe("2 the choices themselves") { log in ForEach(0..<2, id: \.self, content: log.row("rows")) }
        try await probe("3 in a View") { log in RowsInAView(log: log, name: "rows") }
        try await probe("4 in a View in a View") { log in RowsInAViewInAView(log: log, name: "rows") }
        try await probe("5 in a View with State") { log in StateRows(log: log, name: "rows") }
        try await probe("6 a Menu's content") { log in
            Menu { ForEach(0..<3, id: \.self, content: log.row("menu rows")) } label: { Text(verbatim: "menu") }
        }
        try await probe("7 a Menu's label") { log in
            Menu { Text(verbatim: "a") } label: { HStack { ForEach(0..<2, id: \.self, content: log.row("label rows")) } }
        }
        try await probe("8 GeometryReader") { log in GeometryReader(content: log.reader("reader")).frame(width: 40, height: 20) }
        try await probe("9 ScrollView") { log in
            ScrollView(.horizontal) { HStack { ForEach(0..<9, id: \.self, content: log.row("rows")) } }.frame(height: 20)
        }
        try await probe("10 LazyHStack") { log in
            ScrollView(.horizontal) { LazyHStack { ForEach(0..<9, id: \.self, content: log.row("rows")) } }.frame(height: 20)
        }
        try await probe("11 ButtonStyle") { log in Button {} label: { Text(verbatim: "x") }.buttonStyle(ProbeStyle(log: log)) }
        try await probe("12 ViewModifier") { log in Text(verbatim: "x").modifier(ProbeModifier(log: log)) }
        try await probe("13 Canvas") { log in Canvas(renderer: log.drawing("drawing")).frame(width: 40, height: 20) }
    }
}

/// The same with closures as the app writes them: they belong to the main actor, and Swift 6 stops the app when they are
/// called anywhere else. Each one runs in a process of its own (ios.yml).
@MainActor
struct LayoutThreadCrashTests {
    private struct InAView: View {
        var body: some View { VStack { ForEach(0..<2, id: \.self) { Text(verbatim: "row \($0)") } } }
    }

    private func survive(_ screen: some View) async throws {
        try await show(screen)
        #expect(Bool(true))
    }

    @Test func direct() async throws {
        try await survive(Squeezing(log: ThreadLog()) { VStack { ForEach(0..<2, id: \.self) { Text(verbatim: "row \($0)") } } })
    }

    @Test func inAView() async throws {
        try await survive(Squeezing(log: ThreadLog()) { InAView() })
    }

    @Test func menu() async throws {
        try await survive(Squeezing(log: ThreadLog()) {
            Menu { ForEach(0..<2, id: \.self) { Text(verbatim: "row \($0)") } } label: { Text(verbatim: "menu") }
        })
    }

    @Test func reader() async throws {
        try await survive(Squeezing(log: ThreadLog()) {
            GeometryReader { g in Color.red.frame(width: g.size.width / 2) }.frame(width: 40, height: 20)
        })
    }

    /// Not in a choice: does a drawing closure survive an animated size (the wall's Canvas when an iPad turns)?
    @Test func canvas() async throws {
        try await survive(Resizing(log: ThreadLog()) {
            Canvas { context, size in context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.red)) }
        })
    }

    @Test func guide() async throws {
        try await survive(Squeezing(log: ThreadLog()) {
            HStack(alignment: .lastTextBaseline) { Text(verbatim: "a"); Color.red.frame(width: 9, height: 9).alignmentGuide(.lastTextBaseline) { d in d[.bottom] + 6 } }
        })
    }

    @Test func scroll() async throws {
        try await survive(Squeezing(log: ThreadLog()) {
            ScrollView(.horizontal) { HStack { ForEach(0..<9, id: \.self) { Text(verbatim: "row \($0)") } } }.frame(height: 20)
        })
    }

    /// The card as it was in round 3 (main, 1.6.0): its second line, whose pieces came from a ForEach.
    @Test func oldPlacard() async throws {
        struct Line: View {
            let line: String
            let parts: [String]
            var body: some View {
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: line).lineLimit(1)
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(parts, id: \.self) { Text(verbatim: $0).lineLimit(1) }
                    }
                }
            }
        }
        struct Screen: View {
            @State private var width: CGFloat = 340
            var body: some View {
                VStack {
                    Mover()
                    ForEach(0..<8, id: \.self) { i in
                        Squeeze(width: width - CGFloat(i) * 6, log: ThreadLog()) {
                            Line(line: "小明 · 5歲\(i)個月 · 彩色筆、紙", parts: ["小明 · 5歲\(i)個月", "彩色筆、紙"])
                        }
                    }
                }
                .task {
                    try? await Task.sleep(for: .milliseconds(300))
                    withAnimation(.linear(duration: 1)) { width = 120 }
                }
            }
        }
        try await survive(Screen())
    }
}
