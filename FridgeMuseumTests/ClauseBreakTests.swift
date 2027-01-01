import Foundation
import Testing
@testable import FridgeMuseum

/// UI round 4: with full-width punctuation some Chinese lines got too long for a phone; they break between their clauses,
/// and no line is left with one or two characters (CJKType in Theme.swift, used by ClauseText and Bibi's bubble).
struct ClauseBreakTests {
    private let joiner = "\u{2060}"
    private let nbsp = "\u{00A0}"

    /// What is drawn: without the joiners, no-break spaces as spaces.
    private func plain(_ s: String) -> String {
        s.replacingOccurrences(of: joiner, with: "").replacingOccurrences(of: nbsp, with: " ")
    }

    private func breaks(_ s: String, maxLines: Int = 4) -> [String] { CJKType.clauseBreaks(s, maxLines: maxLines, chinese: true) }

    // MARK: clauseBreaks

    @Test func twoClausesBreakOnce() {
        #expect(breaks("這張照片打不開，請換一張再試一次。") == ["這張照片打不開，\n請換一張再試一次。"])
        // 、 only separates items: no break there.
        #expect(breaks("找出紙張四角，拉正、修平光線") == ["找出紙張四角，\n拉正、修平光線"])
        #expect(breaks("蠟筆、水彩、鉛筆").isEmpty)
    }

    @Test func fewestLinesThenMostEvenThenSentenceEndsFirst() {
        // The empty fridge's how-to: 9 + 11 + 9. Either cut leaves a line of 20; the one that ends a sentence comes first.
        let ways = breaks("按下方快門拍一張。整理好按「收進這次」，作品就會掛在這裡。")
        #expect(ways == [
            "按下方快門拍一張。\n整理好按「收進這次」，作品就會掛在這裡。",
            "按下方快門拍一張。整理好按「收進這次」，\n作品就會掛在這裡。",
            "按下方快門拍一張。\n整理好按「收進這次」，\n作品就會掛在這裡。",
        ])
        // 13 + 9 before 4 + 18.
        #expect(breaks("孩子說：「這是我生日那天，大家一起玩氣球！」").first == "孩子說：「這是我生日那天，\n大家一起玩氣球！」")
        #expect(breaks("這兩件很像，要留哪一件？（還有 7 組）").first == "這兩件很像，要留哪一件？\n（還有 7 組）")
    }

    @Test func closingQuotesStayWithTheMarkBeforeThem() {
        #expect(breaks("他說「好啊！」我們走") == ["他說「好啊！」\n我們走"])
        // A mark (and its quote) at the very end is no place to break.
        #expect(breaks("「大家一起玩氣球！」").isEmpty)
        #expect(breaks("沒有標點").isEmpty)
        #expect(breaks("").isEmpty)
    }

    @Test func aVeryShortLineAboveALongOneIsNoWayToBreak() {
        // 4 + 19 + 13: 「加入後，」 alone looks like a slip; the text wraps instead.
        let ways = breaks("加入後，你和家人都可以新增、編輯作品和小朋友，大家看到的是同一個美術館。")
        #expect(ways == ["加入後，你和家人都可以新增、編輯作品和小朋友，\n大家看到的是同一個美術館。"])
        // A short last line is fine.
        #expect(breaks("所有處理都在這支手機上完成，不會上傳。") == ["所有處理都在這支手機上完成，\n不會上傳。"])
    }

    @Test func aLineLimitAndParagraphs() {
        let text = "一二三，四五六，七八九，十"
        #expect(breaks(text).count == 7)
        #expect(breaks(text, maxLines: 2).count == 3)
        #expect(breaks(text, maxLines: 2).allSatisfy { $0.filter { $0 == "\n" }.count == 1 })
        // More than three pauses inside: a paragraph, it wraps.
        #expect(breaks("一，二，三，四，五").isEmpty)
    }

    @Test func breakingNeverChangesTheText() {
        for s in ["按下方快門拍一張。整理好按「收進這次」，作品就會掛在這裡。", "iCloud 同步：換手機、用 iPad 都看得到",
                  "家庭美術館：邀請家人一起收藏，加入的家人也是完整版"] {
            for way in breaks(s) { #expect(way.replacingOccurrences(of: "\n", with: "") == s) }
        }
    }

    // MARK: wrapping / keepTail

    @Test func theLastLineNeverHoldsOneOrTwoCharacters() {
        let j = joiner
        // Four characters stay together…
        #expect(CJKType.keepTail("這個連結不是冰箱美術館的家庭美術館邀請。", chinese: true)
                == "這個連結不是冰箱美術館的家庭美術\(j)館\(j)邀\(j)請。")
        // …and a short last clause stays whole.
        #expect(CJKType.keepTail("暫時連不上，請稍後再試。", chinese: true) == "暫時連不上，請\(j)稍\(j)後\(j)再\(j)試。")
        #expect(CJKType.keepTail("存到手機，才不會不見", chinese: true) == "存到手機，才\(j)不\(j)會\(j)不\(j)見")
        // Nothing to hold together: one character, Latin, an empty text.
        #expect(CJKType.keepTail("好，走。", chinese: true) == "好，走。")
        #expect(CJKType.keepTail("換手機、用 iPad", chinese: true) == "換手機、用 iPad")
        #expect(CJKType.keepTail("", chinese: true) == "")
        #expect(CJKType.keepTail("。", chinese: true) == "。")
    }

    @Test func wrappingNeverSplitsTheAppsWords() {
        let j = joiner
        // 美術館 stays whole although the last four characters start inside it.
        #expect(CJKType.wrapping("這個連結不是冰箱美術館的家庭美術館邀請。", chinese: true)
                == "這個連結不是冰\(j)箱美\(j)術\(j)館的家\(j)庭美\(j)術\(j)館\(j)邀\(j)請。")
        #expect(CJKType.wrapping("照片只在手機上處理", chinese: true) == "照\(j)片只在手\(j)機\(j)上\(j)處\(j)理")
    }

    @Test func wrappingKeepsNumbersAndNamesTogether() {
        let out = CJKType.wrapping("已把 3 張存到「照片」，無法連線到 App Store 請稍後再試一次", chinese: true)
        #expect(out.contains("把\(nbsp)3\(nbsp)張"))
        #expect(out.contains("「\(joiner)照\(joiner)片\(joiner)」"))
        #expect(out.contains("App\(nbsp)Store 請"))
        #expect(out.hasSuffix("再\(joiner)試\(joiner)一\(joiner)次"))
        #expect(plain(out) == "已把 3 張存到「照片」，無法連線到 App Store 請稍後再試一次")
        #expect(CJKType.wrapping(out, chinese: true) == out)
    }

    // MARK: Bibi's bubble

    private func bubble(_ s: String) -> String { StoreBridge.bubbleLine(s, cjk: true) }

    @Test func bubbleLinesBreakBetweenPhrases() {
        let full = bubble("完整版：想收幾張都可以喔！")
        #expect(full.contains("：想\(joiner)收\(joiner)幾\(joiner)張都\(joiner)可\(joiner)以\(joiner)喔！"))
        let out = bubble("今天的免費畫作收滿了，明天再來")
        // May break after 畫作 and after ，; not inside 收滿了 or 明天再來.
        #expect(out.contains("畫\(joiner)作收\(joiner)滿\(joiner)了，明\(joiner)天\(joiner)再\(joiner)來"))
        #expect(bubble("勞作免費試用剩 2 次") == "勞作免費試用剩\(nbsp)2\(nbsp)次")
        // As in round 3: the number keeps the words after it, not the one before.
        #expect(bubble("今天還能再收 1 張畫作喔！")
                == "今天還能再收 1\(nbsp)張\(joiner)畫\(joiner)作\(joiner)喔！")
        for s in ["完整版：想收幾張都可以喔！", "按下快門，把作品掛上冰箱吧！", "今天的免費畫作收滿了，明天再來", "勞作免費試用已用完",
                  "勞作免費試用剩 2 次", "今天還能再收 1 張畫作喔！"] {
            #expect(plain(bubble(s)) == s)
        }
    }

    // MARK: Other languages

    @Test func japaneseAndEnglishAreUnchanged() {
        let ja = "この写真を開けませんでした。別の写真でお試しください。"
        let en = "Couldn’t open this photo. Try another one."
        for s in [ja, en] {
            #expect(CJKType.clauseBreaks(s, chinese: false).isEmpty)
            #expect(CJKType.wrapping(s, chinese: false) == s)
            #expect(CJKType.keepTail(s, chinese: false) == s)
        }
        for s in ["フル版なので、何枚でも飾れます！", "今日の無料分の絵はおしまいです。また明日どうぞ"] {
            #expect(CJKType.bindPhrases(s, ["想收幾張", "畫作", "剩 "]) == s)
        }
    }
}
