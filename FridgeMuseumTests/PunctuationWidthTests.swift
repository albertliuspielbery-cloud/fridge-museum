import CoreText
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// UI round 4: Chinese punctuation is full width everywhere. ，。、；： used to be narrowed to 540 in the bundled fonts
/// (tools/subset_fonts.py), but a text with a Chinese language tag — SwiftUI's `Text("…")` — was laid out with them on a
/// full em all the same, and one without a tag — `Text(verbatim:)`, `Text(String)` — wasn't, so both widths showed on one
/// screen. Now the fonts themselves have a full em with the mark in the middle.
@MainActor
struct PunctuationWidthTests {
    nonisolated static let fonts = ["Huninn-Regular", "ChironGoRoundTC-Regular", "ChironGoRoundTC-Bold"]
    /// ， 。 、 ； ：
    private static let marks: [Character] = ["\u{FF0C}", "\u{3002}", "\u{3001}", "\u{FF1B}", "\u{FF1A}"]
    /// Only characters that are a full em wide: every mark between two characters, and marks next to quotes and brackets
    /// (nothing may be squeezed there either).
    private static let sentences = ["天，地。人、你；我：他們好", "按「收進這次」，作品就會掛在這裡。", "支援「家人共享」。", "（每天三張），「好」、「很好」。"]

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

    /// Core Text: the same width with and without a Chinese language tag.
    @Test(arguments: fonts)
    func aLanguageTagDoesNotChangeTheWidth(_ name: String) throws {
        let font = try #require(UIFont(name: name, size: 20))
        func width(_ sentence: String, _ language: String?) -> CGFloat {
            var attributes: [NSAttributedString.Key: Any] = [.font: font]
            if let language { attributes[NSAttributedString.Key(kCTLanguageAttributeName as String)] = language }
            let text = NSAttributedString(string: sentence, attributes: attributes)
            let line = CTLineCreateWithAttributedString(text as CFAttributedString)
            return CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        }
        for sentence in Self.sentences {
            for language in [nil, "zh-Hant", "zh-Hant-TW"] as [String?] {
                let w = width(sentence, language)
                #expect(abs(w - CGFloat(sentence.count) * 20) < 0.5, "\(name) \(language ?? "no language") \(sentence): \(w)")
            }
        }
    }

    /// SwiftUI: the same sentence from the catalog (`Text("…")`, tagged) and from a String (`Text(verbatim:)`) is as wide.
    @Test(arguments: fonts)
    func aKeyAndAStringAreAsWide(_ name: String) {
        func width(_ text: Text) -> CGFloat {
            let view = text.font(.custom(name, fixedSize: 20)).fixedSize()
                .environment(\.locale, Locale(identifier: "zh-Hant"))
            return UIHostingController(rootView: view).sizeThatFits(in: CGSize(width: 2000, height: 200)).width
        }
        let samples: [(key: Text, string: String)] = [
            (Text("照片只在這支手機上處理，不會上傳"), "照片只在這支手機上處理，不會上傳"),
            (Text("一次買斷，不是訂閱。支援「家人共享」。"), "一次買斷，不是訂閱。支援「家人共享」。"),
        ]
        for sample in samples {
            let key = width(sample.key)
            let string = width(Text(verbatim: sample.string))
            #expect(abs(string - CGFloat(sample.string.count) * 20) < 1, "\(name) String \(sample.string): \(string)")
            #expect(abs(key - string) < 1, "\(name) key: \(key), String: \(string) (\(sample.string))")
        }
    }
}
