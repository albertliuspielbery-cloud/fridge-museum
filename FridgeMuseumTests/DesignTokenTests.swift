import Foundation
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// UI polish (12/31): numbers never break off their words in Chinese / Japanese (CJKType.bindNumbers, Theme.swift).
struct CJKTypeTests {
    private let nbsp = "\u{00A0}"
    private let joiner = "\u{2060}"

    @Test func chineseSpacesAroundANumberBecomeNoBreakSpaces() {
        // Bibi's bubble: 「今天還能再收 1／張畫作喔！」 must not split 1 from 張.
        #expect(CJKType.bindNumbers("今天還能再收 1 張畫作喔！", cjk: true) == "今天還能再收\(nbsp)1\(nbsp)張畫作喔！")
        // The hint line's extra.
        #expect(CJKType.bindNumbers("已自動清掉 3 個小黑點", cjk: true) == "已自動清掉\(nbsp)3\(nbsp)個小黑點")
        #expect(CJKType.bindNumbers("12 張", cjk: true) == "12\(nbsp)張")
    }

    @Test func japaneseNumbersTouchingLettersGetWordJoiners() {
        #expect(CJKType.bindNumbers("今日はあと3枚、絵を飾れますよ！", cjk: true) == "今日はあと\(joiner)3\(joiner)枚、絵を飾れますよ！")
        #expect(CJKType.bindNumbers("小さな黒い点を12個、自動で消しました", cjk: true)
                == "小さな黒い点を\(joiner)12\(joiner)個、自動で消しました")
    }

    @Test func mixedSidesAndDates() {
        // A space on one side, a letter on the other.
        #expect(CJKType.bindNumbers("收 1張", cjk: true) == "收\(nbsp)1\(joiner)張")
        // Dates stay in one piece.
        #expect(CJKType.bindNumbers("2026/03/14", cjk: true) == "2026\(joiner)/\(joiner)03\(joiner)/\(joiner)14")
    }

    @Test func textWithoutNumbersAndEnglishAreUnchanged() {
        #expect(CJKType.bindNumbers("冰箱還空空的", cjk: true) == "冰箱還空空的")
        let english = "You can keep 1 more drawing today!"
        #expect(CJKType.bindNumbers(english, cjk: false) == english)
        #expect(CJKType.bindNumbers("", cjk: true) == "")
    }

    @Test func bindingTwiceChangesNothing() {
        for s in ["今天還能再收 1 張畫作喔！", "今日はあと3枚、絵を飾れますよ！", "收 1張"] {
            let once = CJKType.bindNumbers(s, cjk: true)
            #expect(CJKType.bindNumbers(once, cjk: true) == once)
        }
    }

    @Test func twoClauseLinesBreakAfterTheFirstClause() {
        #expect(CJKType.breakAfterFirstClause("冰箱還空空的，拍第一張作品掛上來吧", cjk: true) == "冰箱還空空的，\n拍第一張作品掛上來吧")
        #expect(CJKType.breakAfterFirstClause("冷蔵庫はまだ空っぽです。最初の作品を撮って飾りましょう", cjk: true)
                == "冷蔵庫はまだ空っぽです。\n最初の作品を撮って飾りましょう")
        // A mark only at the very end, no mark, or English: unchanged.
        #expect(CJKType.breakAfterFirstClause("沒有數字。", cjk: true) == "沒有數字。")
        #expect(CJKType.breakAfterFirstClause("美術館", cjk: true) == "美術館")
        let english = "The fridge is empty. Snap your first artwork and hang it up!"
        #expect(CJKType.breakAfterFirstClause(english, cjk: false) == english)
    }

    @Test func onlyTheSpacesNextToANumberChange() {
        let out = CJKType.bindNumbers("這次 收了 2 張 作品", cjk: true)
        #expect(out == "這次 收了\(nbsp)2\(nbsp)張 作品")
    }

    // MARK: Round 3 (T6)

    @Test func quotedButtonNamesStayOnOneLine() {
        let j = joiner
        #expect(CJKType.bindQuoted("整理好按「收進這次」", cjk: true) == "整理好按「\(j)收\(j)進\(j)這\(j)次\(j)」")
        #expect(CJKType.bindQuoted("「写真に保存」か「飾る」", cjk: true)
                == "「\(j)写\(j)真\(j)に\(j)保\(j)存\(j)」か「\(j)飾\(j)る\(j)」")
        #expect(CJKType.bindQuoted("在『最近刪除』裡", cjk: true) == "在『\(j)最\(j)近\(j)刪\(j)除\(j)』裡")
        // Up to 8 inside; 9 is left alone (it may wrap).
        #expect(CJKType.bindQuoted("「一二三四五六七八」", cjk: true).contains(j))
        #expect(CJKType.bindQuoted("「一二三四五六七八九」", cjk: true) == "「一二三四五六七八九」")
        // An unclosed quote, an empty one, no quotes, English: unchanged.
        #expect(CJKType.bindQuoted("按「收進這次", cjk: true) == "按「收進這次")
        #expect(CJKType.bindQuoted("「」", cjk: true) == "「」")
        #expect(CJKType.bindQuoted("冰箱還空空的", cjk: true) == "冰箱還空空的")
        let english = "Tap “Keep” to hang it here."
        #expect(CJKType.bindQuoted(english, cjk: false) == english)
        #expect(CJKType.bindQuoted("整理好按「收進這次」", cjk: false) == "整理好按「收進這次」")
    }

    @Test func bindingQuotesTwiceChangesNothing() {
        for s in ["按下方快門拍一張。整理好按「收進這次」，作品就會掛在這裡。", "「写真に保存」か「飾る」", "「一二三四五六七八九」"] {
            let once = CJKType.bindQuoted(s, cjk: true)
            #expect(CJKType.bindQuoted(once, cjk: true) == once)
            // Only joiners were added.
            #expect(once.filter { String($0) != joiner } == s)
        }
    }

    @Test func numbersCanLetGoOfTheWordBefore() {
        // leading: false — the number keeps only what follows it.
        #expect(CJKType.bindNumbers("收 1 張", leading: false, cjk: true) == "收 1\(nbsp)張")
        // Bibi's bubble: 「今天還能再收／1 張畫作喔！」 — the number, its measure word and the word after it stay together.
        let j = joiner
        #expect(CJKType.bindNumbers("今天還能再收 1 張畫作喔！", leading: false, cjk: true)
                == "今天還能再收 1\(nbsp)張\(j)畫\(j)作\(j)喔！")
        #expect(CJKType.bindNumbers("今日はあと3枚、絵を飾れますよ！", leading: false, cjk: true) == "今日はあと3\(j)枚、絵を飾れますよ！")
        // A long run after the number is not glued together (only the measure word is).
        #expect(CJKType.bindNumbers("收 1 張很長很長的一段話", leading: false, cjk: true) == "收 1\(nbsp)張很長很長的一段話")
        // The default is unchanged.
        #expect(CJKType.bindNumbers("今天還能再收 1 張畫作喔！", cjk: true) == "今天還能再收\(nbsp)1\(nbsp)張畫作喔！")
        let english = "You can keep 1 more drawing today!"
        #expect(CJKType.bindNumbers(english, leading: false, cjk: false) == english)
        for s in ["今天還能再收 1 張畫作喔！", "今日はあと3枚、絵を飾れますよ！", "勞作免費試用剩 2 次"] {
            let once = CJKType.bindNumbers(s, leading: false, cjk: true)
            #expect(CJKType.bindNumbers(once, leading: false, cjk: true) == once)
        }
    }
}

/// The token scales stay on the 4 / 8 grid and in order (Theme.swift).
struct DesignTokenTests {
    @Test func radiiAndSpacingAreOnTheGrid() {
        let radii = [Radius.xs, Radius.s, Radius.m, Radius.l, Radius.xl]
        #expect(radii == [8, 12, 16, 24, 32])
        let spaces = [Space.xxs, Space.xs, Space.s, Space.m, Space.l, Space.xl, Space.xxl, Space.xxxl, Space.huge]
        #expect(spaces.allSatisfy { $0.truncatingRemainder(dividingBy: 4) == 0 })
        #expect(spaces == spaces.sorted())
    }

    @Test func bordersGrowFromHairlineToSelection() {
        #expect(Border.hairline < Border.outline)
        #expect(Border.outline < Border.selection)
    }

    /// WCAG relative luminance of a palette colour in one look.
    private func luminance(_ color: Color, _ style: UIUserInterfaceStyle) -> Double {
        let c = UIColor(color).resolvedColor(with: UITraitCollection(userInterfaceStyle: style))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        func lin(_ v: CGFloat) -> Double {
            let v = Double(v)
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b)
    }

    @Test func surfaceBaseIsAVisibleStepUnderTheFace() {
        // UI polish phase 2: the day base under cream knobs / keys / secondary capsules reads as a base (about the
        // primary button's face / base step), and stays darker than the face at night.
        let face = luminance(Palette.surface, .light), base = luminance(Palette.surfaceBase, .light)
        let ratio = (face + 0.05) / (base + 0.05)
        #expect(ratio >= 1.4 && ratio <= 1.7)
        #expect(luminance(Palette.surfaceBase, .dark) < luminance(Palette.surface, .dark))
        #expect(luminance(Palette.surfaceBase, .light) < luminance(Palette.wall, .light))
    }

    @Test func wallBandsUseTheWallpapersLight() {
        // The whole screen: wash → clear at 45 % → tint (four stops, as Wallpaper always drew).
        #expect(WallLight.verticalStops().map(\.location) == [0, WallLight.split, WallLight.split, 1])
        // A bottom bar (90–100 %): only the tint, the same stretch of it.
        #expect(WallLight.verticalStops(from: 0.9, to: 1).map(\.location) == [0, 1])
        // A strip across the split keeps the split at the same screen height.
        let stops = WallLight.verticalStops(from: 0.25, to: 0.65)
        #expect(stops.count == 4)
        #expect(abs(stops[1].location - 0.5) < 0.0001 && stops[1].location == stops[2].location)
    }

    @Test func wallLightFadesTheMotifOnlyAtTheTop() {
        #expect(WallLight.motifTopOpacity > 0 && WallLight.motifTopOpacity < 1)
        #expect(WallLight.motifFullAt > 0 && WallLight.motifFullAt < 1)
        #expect(WallLight.windowRadius > 0)
    }
}

/// UI polish (12/31): every shadow goes through `Elevation` (Theme.swift), so depth is tuned in one place. Phase 2's
/// materials (button lift and letterpress, paper lift, tape, magnet, fridge handle, door seam, grooves) are levels there
/// too. Reads the app's sources next to this file (`#filePath`; the simulator reads the Mac's files).
struct ShadowRuleTests {
    @Test func shadowsAreOnlyDrawnInTheElevationSection() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("FridgeMuseum")
        let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? []).filter { $0.pathExtension == "swift" }
        try #require(files.count > 50, "app sources not found at \(root.path)")
        var outside: [String] = []
        var sawElevation = false
        for url in files {
            let name = url.lastPathComponent
            // The share card is an output image with its own drawing (not changed by the polish).
            if name.hasPrefix("ShareCard") { continue }
            var inElevation = false
            for (i, line) in try String(contentsOf: url, encoding: .utf8).components(separatedBy: "\n").enumerated() {
                if name == "Theme.swift" {
                    if line.hasPrefix("enum Elevation") { inElevation = true; sawElevation = true }
                    if line.contains("func elevation(") { inElevation = false }
                }
                let code = line.components(separatedBy: "//").first ?? ""
                if code.contains(".shadow(") && !inElevation { outside.append("\(name):\(i + 1)") }
            }
        }
        #expect(sawElevation)
        #expect(outside.isEmpty, "shadows outside Elevation: \(outside.joined(separator: ", "))")
    }
}
