import SwiftUI

// MARK: Placard

/// Museum label: title in red display type, artist · age, medium · date.
/// UI polish 12/31: a paper card (Radius.m, 1 pt cardLine, the card shadow outside the forced light look), type tokens.
/// Phase 2 (V7): it reads as a gallery label — a second fine frame 4 pt inside the card (compact: 3 pt, 0.5 pt), a
/// short red rule under the title, the first line (artist · age) in `cardInk` bold, and the full card's paper a little
/// warmer toward the bottom. The frame grows with the card (no fixed height).
struct Placard: View {
    var title: String
    var lines: [String]
    var action: String? = nil
    var compact = false

    /// The inner frame: between `cardLine` and `cardMuted`.
    private static let frameLine = Palette.cardLine.mix(with: Palette.cardMuted, by: 0.25)
    /// The bottom of the full card's paper.
    private static let paperBottom = Palette.card.mix(with: Color(0xF3E6CF, 0xF3E6CF), by: 0.5)

    var body: some View {
        let inset: CGFloat = compact ? 3 : 4
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(compact ? .fmCardTitle : .fmTitle3)
                .foregroundStyle(Palette.placardRed)
                .lineLimit(2)
            Capsule()
                .fill(Palette.placardRed.opacity(0.8))
                .frame(width: compact ? 16 : 24, height: compact ? 1.5 : 2)
                .padding(.top, compact ? 3 : 4)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: compact ? 1 : 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                    Text(verbatim: line)
                        .font(compact ? .fmCaption(index == 0) : .fmSubhead(index == 0))
                        .foregroundStyle(index == 0 ? Palette.cardInk : Palette.cardMuted)
                        .lineLimit(2)
                }
                if let action {
                    Text(verbatim: action)
                        .font(compact ? .fmCaption(true) : .fmSubhead(true))
                        .foregroundStyle(Palette.teal)
                }
            }
            .lineSpacing(FMFont.relaxedLineSpacing)
            .padding(.top, compact ? 3 : 6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? Space.cardCompact : Space.card)
        .background {
            if !compact {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(LinearGradient(colors: [Palette.card, Self.paperBottom], startPoint: .top, endPoint: .bottom))
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: Radius.m - inset, style: .continuous)
                .strokeBorder(Self.frameLine, lineWidth: compact ? 0.5 : 0.75)
                .padding(inset)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .paperCard()
    }
}

extension Placard {
    init(artwork a: Artwork, compact: Bool = false) {
        self.init(title: a.placardTitle, lines: [a.placardArtist, a.placardMedium], compact: compact)
    }
}
