import CoreText
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// UI round 4: Chinese punctuation is a full em everywhere, the mark in the middle (tools/subset_fonts.py).
/// SwiftUI's `Text("…")` carries its language and `Text(String)` doesn't. For a text with a Chinese language iOS takes the
/// font's half-width form (`hwid`) of a mark and adds a quarter of an em on each side; without such a form the two
/// quarters came on top of the mark's own width, so one screen showed two widths. The bundled fonts have the forms now.
@MainActor
struct PunctuationWidthTests {
    nonisolated static let fonts = ["Huninn-Regular", "ChironGoRoundTC-Regular", "ChironGoRoundTC-Bold"]
    /// ， 。 、 ； ：
    private static let marks: [Character] = ["\u{FF0C}", "\u{3002}", "\u{3001}", "\u{FF1B}", "\u{FF1A}"]
    private static let chinese = Locale.Language(identifier: "zh-Hant")

    private func width(_ text: Text, _ font: String) -> CGFloat {
        let view = text.font(.custom(font, fixedSize: 20)).fixedSize()
        return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 2000, height: 200)).width
    }

    @Test(arguments: fonts)
    func marksAreAFullEmWithTheMarkInTheMiddle(_ name: String) throws {
        let size: CGFloat = 1000
        let font = try #require(UIFont(name: name, size: size)) as CTFont
        for mark in Self.marks {
            let units = Array(String(mark).utf16)
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            #expect(CTFontGetGlyphsForCharacters(font, units, &glyphs, units.count), "\(name) has no \(mark)")
            var advance = CGSize.zero
            CTFontGetAdvancesForGlyphs(font, .horizontal, glyphs, &advance, 1)
            var box = CGRect.zero
            CTFontGetBoundingRectsForGlyphs(font, .horizontal, glyphs, &box, 1)
            #expect(abs(advance.width - size) < 1, "\(name) \(mark) is \(advance.width) wide")
            #expect(abs(box.midX - size / 2) < 2, "\(name) \(mark) sits at \(box.midX)")
        }
    }

    /// The same width with a language (as `Text("…")` has) and without one (as a String).
    @Test(arguments: fonts)
    func aTextWithALanguageIsAsWideAsOneWithout(_ name: String) {
        // ！ and ？ too: their full-width glyphs were never touched, their half-width forms are ours.
        for mark in Self.marks + ["\u{FF01}", "\u{FF1F}"] {
            let text = Text(verbatim: "我\(mark)我")
            let plain = width(text, name)
            let tagged = width(text.typesettingLanguage(Self.chinese), name)
            #expect(abs(plain - 60) < 0.5, "\(name) \(mark) in a String: \(plain)")
            #expect(abs(tagged - 60) < 0.5, "\(name) \(mark) with a language: \(tagged)")
        }
        let sentence = Text(verbatim: "照片只在這支手機上處理，不會上傳")
        #expect(abs(width(sentence, name) - 320) < 0.5)
        #expect(abs(width(sentence.typesettingLanguage(Self.chinese), name) - 320) < 0.5)
    }

    /// The test above only means something while the language does something: iOS sets brackets tighter for Chinese.
    @Test func theLanguageIsInEffect() {
        let text = Text(verbatim: "同步（完整版）")
        let name = "ChironGoRoundTC-Regular"
        #expect(width(text.typesettingLanguage(Self.chinese), name) < width(text, name) - 1)
    }
}
