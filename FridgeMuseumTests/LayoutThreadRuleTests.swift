import os
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// While something animates, SwiftUI may lay out on a background thread. A choice of `ViewThatFits` that is needed there
/// for the first time is built there too, and a `ForEach` in it then calls its closure there. That closure belongs to the
/// main actor: Swift 6 checks it and stops the app (1/1: 已掛上冰箱！ over the home, with a placard whose line had to
/// break). So nothing in a choice — written there, in a property or function it uses, or in one of our views it shows —
/// has a `ForEach` or another container that calls our closures later. Choices are written out (`Text.choices`).
/// Tried out on iOS 26.5: a view of our own around the ForEach doesn't help (its body runs on the main thread, the rows
/// don't), nor does a ScrollView, a lazy stack or a menu's label. Only a menu's content is never built by the layout, and
/// GeometryReader and Canvas wait for the main thread; they are on the list anyway, so there is one rule (DECISIONS).
struct LayoutThreadRuleTests {
    /// Call a closure of ours when they are laid out, not when the body is worked out.
    private static let late: Set<String> = ["ForEach", "GeometryReader", "LazyVStack", "LazyHStack", "LazyVGrid", "LazyHGrid",
                                            "List", "Canvas", "TimelineView"]

    @Test func viewThatFitsBuildsNothingLate() throws {
        let sources = try Sources(folder: "FridgeMuseum")
        #expect(sources.files.count > 50 && sources.choices > 10, "app sources not found")
        let found = sources.uses(of: Self.late)
        #expect(found.isEmpty, "built on the layout thread:\n\(found.joined(separator: "\n"))")
    }

    /// The scanner itself: through a property, a function, a view of another file, a modifier and a static function;
    /// comments, strings, labels and what stands next to the choices don't count.
    @Test func theScannerFollowsWhatAChoiceUses() {
        let sources = Sources(texts: [
            "A.swift": """
                struct A: View {
                    var body: some View { ViewThatFits(in: .horizontal) { rows; Text("ForEach { }") } }
                    private var rows: some View { HStack { self.more(2) } }
                    private func more(_ n: Int) -> some View { B(n: n) }   // ForEach
                }
                struct C: View {
                    var body: some View { ViewThatFits { Text(title: "a", rows: 1); C2() }.overlay { ForEach(0..<2) { _ in } } }
                }
                """,
            "B.swift": """
                struct B: View { let n: Int; var body: some View { VStack { ForEach(0..<n, id: \\.self) { Text("\\($0 > 1 ? "}" : "{")") } } } }
                struct C2: View { var body: some View { Text("x") }; func rows() { GeometryReader { _ in } } }
                """,
            "D.swift": """
                extension View { func framed(_ n: Int = { 1 }()) -> some View { background { Canvas { _, _ in } } } }
                extension Text { static func lines(_ s: [String]) -> some View { List(s) { _ in } } }
                struct D: View { var body: some View { ViewThatFits { Text("a").framed(); Text.lines([]); B.make(1) } } }
                """,
        ])
        #expect(sources.choices == 3)
        #expect(sources.uses(of: ["ForEach"]) == ["A.swift:2: ForEach in rows → more → B"])
        #expect(sources.uses(of: ["GeometryReader"]) == ["A.swift:7: GeometryReader in C2"])
        #expect(sources.uses(of: ["Canvas", "List"]) == ["D.swift:3: Canvas in framed", "D.swift:3: List in lines"])
    }

    /// The same with the real card, in a row whose width animates: every frame of that is laid out on the display link's
    /// own thread, and the card's line breaks for the first time there. (With round 3's ForEach this stopped the app.)
    @MainActor
    @Test func aPlacardMayGetNarrowerInAnAnimation() async throws {
        struct Screen: View {
            let passes: Passes
            @State private var narrow = false

            var body: some View {
                VStack {
                    ForEach(0..<8, id: \.self) { i in
                        Squeezed(width: (narrow ? 130 : 340) - CGFloat(i) * 6, passes: passes) {
                            Placard(title: "氣球派對", lines: ["小明 · 5歲\(i)個月 · 彩色筆、紙"], compact: true)
                        }
                    }
                }
                .task {
                    try? await Task.sleep(for: .milliseconds(200))
                    withAnimation(.linear(duration: 0.8)) { narrow = true }
                }
            }
        }
        let passes = Passes()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(rootView: Screen(passes: passes))
        window.isHidden = false
        try await Task.sleep(for: .milliseconds(1400))
        window.isHidden = true   // and the app is still here
        #expect(passes.elsewhere > 0, "every frame was laid out on the main thread: this tested nothing")
    }
}

/// How often a layout ran off the main thread.
private final class Passes: Sendable {
    private let count = OSAllocatedUnfairLock(initialState: 0)

    func note() {
        if pthread_main_np() == 0 { count.withLock { $0 += 1 } }
    }

    var elsewhere: Int { count.withLock { $0 } }
}

/// As wide as it says; the width animates.
private struct Squeezed: Layout {
    var width: CGFloat
    let passes: Passes

    var animatableData: CGFloat {
        get { width }
        set { width = newValue }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        passes.note()
        let height = subviews.first?.sizeThatFits(ProposedViewSize(width: width, height: nil)).height ?? 0
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: nil))
    }
}

/// The app's sources as words and marks: enough to follow what a block of view code uses.
private struct Sources {
    struct File { var name: String; var tokens: [Token] }
    struct Token { var text: String; var line: Int }
    /// The block of a declaration.
    struct Block { var file: Int; var range: Range<Int>; var isStruct = false }

    private(set) var files: [File] = []
    /// How many `ViewThatFits` there are.
    private(set) var choices = 0
    /// Functions, computed properties and structs by name; types and extensions by name.
    private var members: [String: [Block]] = [:]
    private var types: [String: [Block]] = [:]

    private static let typeWords: Set<String> = ["struct", "enum", "class", "actor", "extension"]
    private static let declaring = typeWords.union(["func", "var"])
    /// What comes after a declaration's name and type: its block, or no block.
    private static let ending: Set<String> = ["{", "}", "=", "func", "var", "let", "struct", "case"]

    init(folder: String) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(folder)
        let urls = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?.compactMap { $0 as? URL } ?? []
        var texts: [String: String] = [:]
        for url in urls where url.pathExtension == "swift" {
            texts[url.lastPathComponent] = try String(contentsOf: url, encoding: .utf8)
        }
        self.init(texts: texts)
    }

    init(texts: [String: String]) {
        files = texts.sorted { $0.key < $1.key }.map { File(name: $0.key, tokens: Self.tokens(Array($0.value.utf8))) }
        for (f, file) in files.enumerated() {
            let t = file.tokens
            choices += t.count(where: { $0.text == "ViewThatFits" })
            for i in t.indices.dropLast() where Self.declaring.contains(t[i].text) {
                let word = t[i].text, name = t[i + 1].text
                var j = i + 2
                if word == "func" {   // past the parameters and their default values
                    while j < t.count, t[j].text != "(" { j += 1 }
                    j = Self.end(t, j, "(", ")") + 1
                }
                while j < t.count, !Self.ending.contains(t[j].text) { j += 1 }
                guard j < t.count, t[j].text == "{" else { continue }
                let block = Block(file: f, range: j + 1..<Self.end(t, j, "{", "}"), isStruct: word == "struct")
                if Self.typeWords.contains(word) { types[name, default: []].append(block) }
                if ["func", "var", "struct"].contains(word) { members[name, default: []].append(block) }
            }
        }
    }

    /// `File.swift:line: ForEach in rows → more → B` for each `ViewThatFits` whose choices get to one of `names`.
    func uses(of names: Set<String>) -> [String] {
        var found: [String] = []
        for (f, file) in files.enumerated() {
            let t = file.tokens
            for i in t.indices where t[i].text == "ViewThatFits" {
                guard let open = t[i...].firstIndex(where: { $0.text == "{" }) else { continue }
                var seen: Set<[Int]> = []
                walk(Block(file: f, range: open + 1..<Self.end(t, open, "{", "}")), names, path: [], seen: &seen) { name, path in
                    found.append("\(file.name):\(t[i].line): \(name)" + (path.isEmpty ? "" : " in " + path.joined(separator: " → ")))
                }
            }
        }
        return found
    }

    private func walk(_ block: Block, _ names: Set<String>, path: [String], seen: inout Set<[Int]>, report: (String, [String]) -> Void) {
        let t = files[block.file].tokens
        for i in block.range {
            let word = t[i].text, before = t[i - 1].text   // (a block never starts a file)
            if names.contains(word) { report(word, path) }
            guard let all = members[word], !Self.declaring.contains(before) else { continue }
            let after = i + 1 < t.count ? t[i + 1].text : ""
            if before == "(" || before == ",", after == ":" { continue }   // a parameter's label
            let owner = before == "." ? t[max(i - 2, 0)].text : "self"
            let used: [Block]
            if owner == "self" || owner == "Self" {
                // Something of this file, or a view from anywhere (not `Placard.parts(of:)`: that only names it).
                let here = all.filter { $0.file == block.file }
                used = (here.isEmpty ? all.filter(\.isStruct) : here).filter { !($0.isStruct && after == ".") }
            } else {
                // `Text.choices(…)`, or a modifier of ours.
                let homes = types[owner.first?.isUppercase == true ? owner : "View"] ?? []
                used = all.filter { m in homes.contains { $0.file == m.file && $0.range.contains(m.range.lowerBound) } }
            }
            for next in used where seen.insert([next.file, next.range.lowerBound]).inserted {
                walk(next, names, path: path + [word], seen: &seen, report: report)
            }
        }
    }

    /// Where the mark at `open` is closed.
    private static func end(_ t: [Token], _ open: Int, _ opening: String, _ closing: String) -> Int {
        var depth = 0
        for i in open..<max(t.count, open) {
            if t[i].text == opening { depth += 1 }
            if t[i].text == closing {
                depth -= 1
                if depth == 0 { return i }
            }
        }
        return max(t.count, open + 1)
    }

    /// Words, and the marks that matter here. Comments and strings are left out.
    private static func tokens(_ s: [UInt8]) -> [Token] {
        func at(_ i: Int) -> UInt8 { i < s.count ? s[i] : 0 }
        func isWord(_ c: UInt8) -> Bool {
            switch c {
            case 48...57, 65...90, 95, 97...122, 128...255: true   // 0–9, A–Z, _, a–z, anything that isn't ASCII
            default: false
            }
        }
        /// Three quotes, from `i` on.
        func isTriple(_ i: Int) -> Bool { at(i) == 34 && at(i + 1) == 34 && at(i + 2) == 34 }
        let marks = Set("{}():.,=".utf8)
        var out: [Token] = []
        var i = 0, line = 1

        /// Past the string whose opening quote is at `i`, with everything in its interpolations.
        func skipString() {
            let quotes = isTriple(i) ? 3 : 1
            i += quotes
            while i < s.count {
                if s[i] == 92 {   // a backslash
                    i += 1
                    guard at(i) == 40 else { i += 1; continue }
                    var depth = 0
                    repeat {
                        if at(i) == 34 { skipString(); continue }
                        if at(i) == 40 { depth += 1 } else if at(i) == 41 { depth -= 1 } else if at(i) == 10 { line += 1 }
                        i += 1
                    } while depth > 0 && i < s.count
                } else if s[i] == 34, quotes == 1 || isTriple(i) {
                    i += quotes
                    return
                } else {
                    if s[i] == 10 { line += 1 }
                    i += 1
                }
            }
        }

        while i < s.count {
            let c = s[i]
            if c == 10 {
                line += 1
                i += 1
            } else if c == 47, at(i + 1) == 47 {        // //
                while i < s.count, s[i] != 10 { i += 1 }
            } else if c == 47, at(i + 1) == 42 {        // /* */
                i += 2
                while i < s.count, !(s[i] == 42 && at(i + 1) == 47) {
                    if s[i] == 10 { line += 1 }
                    i += 1
                }
                i += 2
            } else if c == 35, at(i + 1) == 34 {        // #"…"#
                i += 2
                while i < s.count, !(s[i] == 34 && at(i + 1) == 35) { i += 1 }
                i += 2
            } else if c == 34 {
                skipString()
            } else if isWord(c) {
                let start = i
                while i < s.count, isWord(s[i]) { i += 1 }
                out.append(Token(text: String(decoding: s[start..<i], as: UTF8.self), line: line))
            } else {
                if marks.contains(c) { out.append(Token(text: String(Character(UnicodeScalar(c))), line: line)) }
                i += 1
            }
        }
        return out
    }
}
