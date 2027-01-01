import SwiftUI

// MARK: Placard

/// Museum label: title in red display type, artist · age, medium · date.
/// UI polish 12/31: a paper card (Radius.m, 1 pt cardLine, the card shadow outside the forced light look), type tokens.
/// Phase 2 (V7): it reads as a gallery label — a second fine frame 4 pt inside the card, a short red rule under the
/// title, the first line (artist · age) in `cardInk` bold, and the card's paper a little warmer toward the bottom. The
/// frame grows with the card (no fixed height).
/// Round 3 (T6): a line that doesn't fit breaks at its “ · ” instead of anywhere (`lineView`).
/// Round 4: the card on the fridge is plain — no inner frame, no rule, quiet text — so the print above it stands out;
/// on the home it says only the name and who made it at what age (`init(onFridge:)`), the rest is a tap away.
struct Placard: View {
    var title: String
    var lines: [String]
    var action: String? = nil
    /// The small card (the phone's fridge, 找重複作品, onboarding): smaller type, plain.
    var compact = false
    /// The plain look at the full size (the iPad's fridge).
    var plain = false

    /// The inner frame: between `cardLine` and `cardMuted`.
    private static let frameLine = Palette.cardLine.mix(with: Palette.cardMuted, by: 0.25)
    /// The bottom of the full card's paper.
    private static let paperBottom = Palette.card.mix(with: Color(0xF3E6CF, 0xF3E6CF), by: 0.5)

    private var framed: Bool { !compact && !plain }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(compact ? .fmCardTitle : .fmTitle3)
                .foregroundStyle(Palette.placardRed)
                .lineLimit(2)
            if framed {
                Capsule()
                    .fill(Palette.placardRed.opacity(0.8))
                    .frame(width: 24, height: 2)
                    .padding(.top, 4)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: lineGap) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    let first = framed && index == 0
                    lineView(line)
                        .font(compact ? .fmCaption() : .fmSubhead(first))
                        .foregroundStyle(first ? Palette.cardInk : Palette.cardMuted)
                }
                if let action {
                    Text(verbatim: action)
                        .font(compact ? .fmCaption(true) : .fmSubhead(true))
                        .foregroundStyle(Palette.teal)
                }
            }
            .lineSpacing(FMFont.relaxedLineSpacing)
            .padding(.top, framed ? 6 : 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? Self.compactPadding : Space.card)
        .background {
            if framed {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.card, Self.paperBottom], startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay {
            if framed {
                RoundedRectangle(cornerRadius: Radius.m - 4, style: .continuous)
                    .strokeBorder(Self.frameLine, lineWidth: 0.75)
                    .padding(4)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
        .paperCard(radius: compact ? Radius.s : Radius.m)
    }

    /// Two short lines: 8 above and below, 12 at the sides.
    private static let compactPadding = EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12)

    /// The gap between the label's lines (and between the parts of a line split at its dots).
    private var lineGap: CGFloat { compact ? 1 : 2 }

    /// Round 3 (T6): a line with “ · ” in it stays whole when it fits on one line; otherwise each part gets a line of
    /// its own, without the dot — no lone “·” at a line's end, no date dropping under half a medium (「蠟筆、紙 ·」
    /// ／「2026/02/20」 → 「蠟筆、紙」／「2026/02/20」). VoiceOver reads the whole line either way.
    /// Round 4: one Text with line breaks, not a ForEach of the parts. While something animates SwiftUI lays out on a
    /// background thread; when a print that changed its size made this line too long, it built the second choice there,
    /// and the ForEach's closure — main thread only — stopped the app (LayoutThreadRuleTests).
    @ViewBuilder private func lineView(_ line: String) -> some View {
        let parts = Self.parts(of: line)
        if parts.count > 1 {
            ViewThatFits(in: .horizontal) {
                Text(verbatim: line).lineLimit(1)
                // The small card: a point smaller rather than another line (「はると · 5歳10か月」 on an iPhone SE).
                if compact { Text(verbatim: line).font(.fmCaption2()).lineLimit(1) }
                Text(verbatim: parts.joined(separator: "\n"))
                    .lineSpacing(FMFont.relaxedLineSpacing + lineGap)
                    .lineLimit(parts.count * 2)
                    .accessibilityLabel(Text(verbatim: line))
            }
        } else if !CJKType.clauseBreaks(line, maxLines: 2).isEmpty {
            // Round 4: 大圖's 「孩子說：「…」」 breaks between its clauses instead of leaving 「球！」」 alone.
            ClauseText(line, maxLines: 2)
        } else {
            Text(verbatim: line).lineLimit(2)
        }
    }

    /// The parts of a placard line between its “ · ” separators (empty parts dropped).
    static func parts(of line: String) -> [String] {
        line.components(separatedBy: " · ").filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
    }
}

extension Placard {
    init(artwork a: Artwork, compact: Bool = false) {
        self.init(title: a.placardTitle, lines: [a.placardArtist, a.placardMedium], compact: compact)
    }

    /// The card under a print on the home fridge: the name, and who made it at what age. The material and the date are
    /// on the artwork's page.
    init(onFridge a: Artwork, compact: Bool = true) {
        self.init(title: a.placardTitle, lines: [a.placardArtist], compact: compact, plain: true)
    }
}
