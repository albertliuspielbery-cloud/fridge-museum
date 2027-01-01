import CoreText
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

/// TEMPORARY (removed before review): prints how wide iOS lays out the same text with and without a language.
@MainActor
struct DiagTypesettingTests {
    private func w(_ v: some View) -> Double {
        (Double(UIHostingController(rootView: v.fixedSize()).sizeThatFits(in: CGSize(width: 4000, height: 400)).width) * 10).rounded() / 10
    }

    private let zh = Locale(identifier: "zh-Hant")
    private let zhLang = Locale.Language(identifier: "zh-Hant")
    private func font(_ n: String = "ChironGoRoundTC-Regular") -> Font { .custom(n, fixedSize: 20) }

    @Test func oneComma() {
        let s = "照片只在這支手機上處理，不會上傳"
        let keyZh = w(Text("照片只在這支手機上處理，不會上傳").font(font()).environment(\.locale, zh))
        #expect(keyZh == -1)
        let keyPlain = w(Text("照片只在這支手機上處理，不會上傳").font(font()))
        #expect(keyPlain == -1)
        let string = w(Text(verbatim: s).font(font()))
        #expect(string == -1)
        let stringTyped = w(Text(verbatim: s).font(font()).typesettingLanguage(zhLang))
        #expect(stringTyped == -1)
        var tagged = AttributedString(s)
        tagged.languageIdentifier = "zh-Hant"
        let attributed = w(Text(tagged).font(font()))
        #expect(attributed == -1)
        let huninnTyped = w(Text(verbatim: s).font(font("Huninn-Regular")).typesettingLanguage(zhLang))
        #expect(huninnTyped == -1)
    }

    @Test func quotesAndMarks() {
        let s = "一次買斷，不是訂閱。支援「家人共享」。"   // 19 characters
        let plain19 = w(Text(verbatim: s).font(font()))
        #expect(plain19 == -1)
        let typed19 = w(Text(verbatim: s).font(font()).typesettingLanguage(zhLang))
        #expect(typed19 == -1)
        let pairPlain = w(Text(verbatim: "人」，我").font(font()))
        #expect(pairPlain == -1)
        let pairTyped = w(Text(verbatim: "人」，我").font(font()).typesettingLanguage(zhLang))
        #expect(pairTyped == -1)
        let latinPlain = w(Text(verbatim: "用App我").font(font()))
        #expect(latinPlain == -1)
        let latinTyped = w(Text(verbatim: "用App我").font(font()).typesettingLanguage(zhLang))
        #expect(latinTyped == -1)
    }

    /// The mechanism: a font whose ： is half width (its own `halt` feature), with and without the language.
    @Test func halfWidthColon() {
        let base = UIFont(name: "ChironGoRoundTC-Regular", size: 20)!
        let feature: [CFString: Any] = [kCTFontOpenTypeFeatureTag: "halt", kCTFontOpenTypeFeatureValue: 1]
        let half = UIFont(descriptor: base.fontDescriptor.addingAttributes([
            UIFontDescriptor.AttributeName(rawValue: kCTFontFeatureSettingsAttribute as String): [feature],
        ]), size: 20)
        let haltPlain = w(Text(verbatim: "我：我").font(Font(half as CTFont)))
        #expect(haltPlain == -1)
        let haltTyped = w(Text(verbatim: "我：我").font(Font(half as CTFont)).typesettingLanguage(zhLang))
        #expect(haltTyped == -1)
        func line(_ language: String?) -> Double {
            var a: [NSAttributedString.Key: Any] = [.font: half]
            if let language { a[NSAttributedString.Key(kCTLanguageAttributeName as String)] = language }
            let l = CTLineCreateWithAttributedString(NSAttributedString(string: "我：我", attributes: a) as CFAttributedString)
            return (CTLineGetTypographicBounds(l, nil, nil, nil) * 10).rounded() / 10
        }
        let ctPlain = line(nil)
        #expect(ctPlain == -1)
        let ctTagged = line("zh-Hant")
        #expect(ctTagged == -1)
    }
}
