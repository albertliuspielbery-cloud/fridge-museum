import CoreText
import SwiftUI
import Testing
import UIKit
@testable import FridgeMuseum

struct Measured: Error, CustomStringConvertible { let description: String }

/// TEMPORARY (only on a tmp/ branch): how wide iOS lays out the same text with and without a language.
@MainActor
struct DiagTypesettingTests {
    private func w(_ v: some View) -> Double {
        (Double(UIHostingController(rootView: v.fixedSize()).sizeThatFits(in: CGSize(width: 4000, height: 400)).width) * 100).rounded() / 100
    }

    private let zh = Locale(identifier: "zh-Hant")
    private let zhLang = Locale.Language(identifier: "zh-Hant")
    private let enLang = Locale.Language(identifier: "en")
    private func font(_ n: String = "ChironGoRoundTC-Regular") -> Font { .custom(n, fixedSize: 20) }

    @Test func oneComma() throws {
        let s = "照片只在這支手機上處理，不會上傳"   // 16: 320
        let res = LocalizedStringResource("照片只在這支手機上處理，不會上傳", locale: zh)
        var tagged = AttributedString(s)
        tagged.languageIdentifier = "zh-Hant"
        var out: [String] = []
        out.append("string \(w(Text(verbatim: s).font(font())))")
        out.append("keyZh \(w(Text("照片只在這支手機上處理，不會上傳").font(font()).environment(\.locale, zh)))")
        out.append("keyZhEn \(w(Text("照片只在這支手機上處理，不會上傳").font(font()).typesettingLanguage(enLang).environment(\.locale, zh)))")
        out.append("keyZhEnvEn \(w(VStack { Text("照片只在這支手機上處理，不會上傳").font(font()) }.typesettingLanguage(enLang).environment(\.locale, zh)))")
        out.append("keyPlain \(w(Text("照片只在這支手機上處理，不會上傳").font(font())))")
        out.append("english \(w(Text(verbatim: String(localized: "照片只在這支手機上處理，不會上傳")).font(font())))")
        out.append("res \(w(Text(res).font(font())))")
        out.append("resText \(String(String(localized: res).prefix(4)))")
        out.append("resEnvEn \(w(VStack { Text(res).font(font()) }.typesettingLanguage(enLang)))")
        out.append("stringTyped \(w(Text(verbatim: s).font(font()).typesettingLanguage(zhLang)))")
        out.append("attributed \(w(Text(tagged).font(font())))")
        out.append("attributedEnvEn \(w(VStack { Text(tagged).font(font()) }.typesettingLanguage(enLang)))")
        out.append("huninnTyped \(w(Text(verbatim: s).font(font("Huninn-Regular")).typesettingLanguage(zhLang)))")
        out.append("huninnPlain \(w(Text(verbatim: s).font(font("Huninn-Regular"))))")
        throw Measured(description: out.joined(separator: " | "))
    }

    @Test func quotesAndMarks() throws {
        let s = "一次買斷，不是訂閱。支援「家人共享」。"   // 19: 380
        var out: [String] = []
        func both(_ name: String, _ t: String) {
            out.append("\(name) \(w(Text(verbatim: t).font(font()))) typed \(w(Text(verbatim: t).font(font()).typesettingLanguage(zhLang)))")
        }
        both("19", s)
        both("pair", "人」，我")
        both("latin", "用App我")
        both("semi", "我；我")
        both("colon", "我：我")
        both("bang", "我！我")
        both("paren", "我（我）我")
        both("quote", "我「我」我")
        both("digit", "5歲10個月")
        both("spaced", "收 3 張")
        throw Measured(description: out.joined(separator: " | "))
    }

    /// Core Text with the language attribute, and UIKit labels.
    @Test func coreTextAndUIKit() throws {
        let s = "照片只在這支手機上處理，不會上傳"
        let f = UIFont(name: "ChironGoRoundTC-Regular", size: 20)!
        func line(_ key: String?, _ language: String) -> Double {
            var a: [NSAttributedString.Key: Any] = [.font: f]
            if let key { a[NSAttributedString.Key(key)] = language }
            let l = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: a) as CFAttributedString)
            return (CTLineGetTypographicBounds(l, nil, nil, nil) * 100).rounded() / 100
        }
        var out: [String] = []
        out.append("ct \(line(nil, "")) ctLanguage \(line(kCTLanguageAttributeName as String, "zh-Hant")) nsLanguage \(line("NSLanguage", "zh-Hant"))")
        func label(_ language: String?) -> Double {
            let l = UILabel()
            var a: [NSAttributedString.Key: Any] = [.font: f]
            if let language { a[.languageIdentifier] = language }
            l.attributedText = NSAttributedString(string: s, attributes: a)
            return (Double(l.intrinsicContentSize.width) * 100).rounded() / 100
        }
        out.append("label \(label(nil)) labelZh \(label("zh-Hant"))")
        throw Measured(description: out.joined(separator: " | "))
    }
}
