import SwiftData
import SwiftUI

/// 找重複作品 (1.4.0): look-alike museum artworks, one pair at a time. 留這張 keeps one (it takes over what only the
/// other had) and moves the other to 最近刪除; 不是重複 remembers the pair on this device. Nothing is deleted without
/// a choice.
struct DuplicatesView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Artwork> { $0.isKept && !$0.isSample && $0.deletedAt == nil }) private var museum: [Artwork]

    @State private var pairs: [DuplicateFinder.Pair] = []
    @State private var loaded = false
    @State private var handled = 0

    var body: some View {
        NavigationStack {
            Group {
                if !loaded {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let pair = current {
                    compare(pair)
                } else {
                    done
                }
            }
            .background(Palette.wall.ignoresSafeArea())
            .overlay(alignment: .topLeading) {
                if DemoMode.scene("duplicates"), loaded { ReadyMarker() }
            }
            .fmNavigationTitle(Text("找重複作品"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    SheetBarButton(title: Text("完成"), role: .confirm) { dismiss() }
                }
            }
        }
        .kitchenSheet()
        .task { await find() }
    }

    private func artwork(_ id: UUID) -> Artwork? { museum.first { $0.id == id && AppModel.isAlive($0) } }

    /// The first pair whose two artworks are both still in the museum.
    private var current: DuplicateFinder.Pair? {
        pairs.first { artwork($0.first) != nil && artwork($0.second) != nil }
    }

    private var remaining: Int {
        pairs.filter { artwork($0.first) != nil && artwork($0.second) != nil }.count
    }

    private func find() async {
        let entries = museum.compactMap { a -> DuplicateFinder.Entry? in
            guard AppModel.isAlive(a), let fp = ArtFingerprint(data: a.fingerprintData) else { return nil }
            return DuplicateFinder.Entry(id: a.id, kindRaw: a.kindRaw, fingerprint: fp)
        }
        let ignored = DuplicateIgnoreList.load()
        pairs = await Task.detached(priority: .userInitiated) {
            DuplicateFinder.pairs(among: entries, ignoring: ignored)
        }.value
        loaded = true
    }

    private func compare(_ pair: DuplicateFinder.Pair) -> some View {
        let a = artwork(pair.first)!, b = artwork(pair.second)!
        return ScrollView {
            // P1-10: 22 pt sides, 24 pt between blocks.
            VStack(spacing: 24) {
                // The question on its own line before the count when both don't fit (it broke as 「（還有」／「7 組）」).
                // VoiceOver gets the question as written (round 4: it used to get the no-break spaces around the number).
                let question = String(localized: "這兩件很像，要留哪一件？（還有 \(remaining) 組）")
                let bound = CJKType.bindNumbers(question)
                Self.lines(bound, breaking: CJKType.clauseBreaks(bound).first ?? CJKType.breakAfterFirstClause(bound),
                           spoken: question)
                    .font(.fmTitle3)
                    .foregroundStyle(Palette.title)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .top, spacing: 14) {
                    side(a, other: b)
                    side(b, other: a)
                }
                // One sentence a line when they fit (it broke inside 「標題」).
                let note = String(localized: "沒留的那件會移到「最近刪除」，30 天內可以復原；它的標題、備註、標籤和錄音會併到留下的那件。")
                Self.lines(note, breaking: Self.breakAfterFirstSentence(note), spoken: note)
                    .font(.fmCaption()).foregroundStyle(Palette.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    DuplicateIgnoreList.add(pair)
                    pairs.removeAll { $0 == pair }
                } label: {
                    Text("不是重複，兩件都留")
                }
                .buttonStyle(SecondaryCapsuleStyle())
                .frame(maxWidth: 420)
            }
            .padding(.horizontal, 22)
            .padding(.vertical, Metrics.gutter)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    /// The text on one line if it fits; else `broken` (the same text with a line break) if each of its lines fits; else
    /// the text wrapping as usual. VoiceOver reads `spoken`, the text as written.
    private static func lines(_ text: String, breaking broken: String, spoken: String) -> some View {
        ViewThatFits(in: .horizontal) {
            Text(verbatim: text)
            Text(verbatim: broken)
            Text(verbatim: text)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: spoken))
    }

    /// Chinese / Japanese: a line break after the first full-width ； or 。 that isn't the last character. Anything else
    /// comes back unchanged.
    private static func breakAfterFirstSentence(_ s: String) -> String {
        guard AppLanguage.isCJK, let i = s.firstIndex(where: { $0 == "\u{FF1B}" || $0 == "\u{3002}" }),
              s.index(after: i) < s.endIndex else { return s }
        var out = s
        out.insert("\n", at: out.index(after: i))
        return out
    }

    private func side(_ keep: Artwork, other: Artwork) -> some View {
        VStack(spacing: 10) {
            ArtworkImage(artwork: keep)
                .aspectRatio(keep.aspectRatio, contentMode: .fit)
                .frame(maxWidth: .infinity, maxHeight: 360)
                .padding(6)
                .background(Palette.print)
                .elevation(.print)
            Placard(artwork: keep, compact: true)
            Button {
                DuplicateMerge.fill(keep, from: other)
                app.moveToTrash(other, context: modelContext, save: false)
                try? modelContext.save()
                handled += 1
            } label: {
                Text("留這張")
            }
            .buttonStyle(PrimaryCapsuleStyle())
            .hoverEffect(.lift)
        }
        .frame(maxWidth: .infinity)
    }

    private var done: some View {
        VStack(spacing: 12) {
            Image(handled > 0 ? "bibi-proud" : "bibi-empty").resizable().scaledToFit().frame(height: 140)
                .accessibilityHidden(true)
            Text(handled > 0 ? "整理好了！" as LocalizedStringKey : "沒有找到重複的作品")
                .font(.fmTitle).foregroundStyle(Palette.title)
            if handled > 0 {
                ClauseText(key: "沒留的作品在「最近刪除」，30 天內可以復原。")
                    .font(.fmSubhead()).foregroundStyle(Palette.muted).multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
