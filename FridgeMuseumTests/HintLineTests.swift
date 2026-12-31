import Foundation
import Testing
@testable import FridgeMuseum

/// UI polish phase 2: the editor's hint line wraps between phrases, never inside a Chinese word
/// (「…已自動清／掉 3 個小黑點」). HintLine is in EditView.swift.
struct HintLineTests {
    private let joiner = "\u{2060}"
    private let nbsp = "\u{00A0}"

    /// The line with its joiners taken out.
    private func plain(_ s: String) -> String { s.replacingOccurrences(of: joiner, with: "") }

    @Test func chinesePhrasesStayTogetherAndBreakAfterClauseMarks() {
        let line = HintLine.compose("看起來可以了，就存到手機或收進這次。", extras: ["已自動清掉 3 個小黑點"], language: .chinese)
        // A joiner between 清 and 掉; none after ， or 。 (the line may break there).
        #expect(line.contains("清\(joiner)掉"))
        #expect(line.contains("，就"))
        #expect(line.contains("。已"))
        // Spaces next to the number stay spaces here; BibiHint binds them (CJKType.bindNumbers).
        #expect(line.contains("掉 3 個"))
        #expect(plain(line) == "看起來可以了，就存到手機或收進這次。已自動清掉 3 個小黑點")
    }

    @Test func theDotBeforeAnExtraStaysOnTheFirstLine() {
        let line = HintLine.compose("左右拖曳白線，比較前後", extras: ["已自動清掉 3 個小黑點"], language: .chinese)
        #expect(line.contains("後\(nbsp)· 已"))
        #expect(plain(line).replacingOccurrences(of: nbsp, with: " ") == "左右拖曳白線，比較前後 · 已自動清掉 3 個小黑點")
    }

    @Test func japaneseKeepsOnlyTheExtrasTogether() {
        let message = "よければ「写真に保存」か「飾る」をタップしてください。"
        let line = HintLine.compose(message, extras: ["小さな黒い点を3個、自動で消しました"], language: .japanese)
        #expect(line.hasPrefix(message))
        #expect(line.contains("点\(joiner)を\(joiner)3\(joiner)個\(joiner)、自"))
        #expect(plain(line) == message + "小さな黒い点を3個、自動で消しました")
    }

    @Test func englishIsUnchanged() {
        let line = HintLine.compose("Looks good? Save it to Photos or hang it up.", extras: ["Removed 3 specks automatically."],
                                    language: .other)
        #expect(line == "Looks good? Save it to Photos or hang it up. Removed 3 specks automatically.")
    }

    @Test func bindingNumbersAfterwardsKeepsTheWholeExtraTogether() {
        let line = CJKType.bindNumbers(HintLine.compose("看起來可以了。", extras: ["已自動清掉 12 個小黑點"], language: .chinese),
                                       cjk: true)
        let extra = String(line.split(separator: "。").last ?? "")
        // No plain space and no unjoined neighbours left inside the extra.
        #expect(!extra.contains(" "))
        #expect(extra.contains("掉\(nbsp)12\(nbsp)個"))
    }

    @Test func asciiRunsGetNoJoiners() {
        #expect(HintLine.keepPhrases("清掉12個") == "清\(joiner)掉\(joiner)12\(joiner)個")
        #expect(HintLine.keepPhrases("iCloud") == "iCloud")
    }

    @Test func keepPhrasesIsIdempotent() {
        let once = HintLine.keepPhrases("兩指可以放大、移動")
        #expect(once == "兩\(joiner)指\(joiner)可\(joiner)以\(joiner)放\(joiner)大\(joiner)、移\(joiner)動")
        #expect(HintLine.keepPhrases(once) == once)
    }
}
