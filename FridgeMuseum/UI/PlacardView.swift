import SwiftUI

// MARK: Placard

/// Museum label: title in red display type, artist · age, medium · date.
/// UI polish 12/31: a paper card (Radius.m, 1 pt cardLine, the card shadow outside the forced light look), type tokens.
struct Placard: View {
    var title: String
    var lines: [String]
    var action: String? = nil
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : 4) {
            Text(verbatim: title)
                .font(compact ? .fmCardTitle : .fmTitle3)
                .foregroundStyle(Palette.placardRed)
                .lineLimit(2)
            VStack(alignment: .leading, spacing: compact ? 1 : 2) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    Text(verbatim: line)
                        .font(compact ? .fmCaption() : .fmSubhead())
                        .foregroundStyle(Palette.cardMuted)
                        .lineLimit(2)
                }
                if let action {
                    Text(verbatim: action)
                        .font(compact ? .fmCaption(true) : .fmSubhead(true))
                        .foregroundStyle(Palette.teal)
                }
            }
            .lineSpacing(FMFont.relaxedLineSpacing)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(compact ? Space.cardCompact : Space.card)
        .paperCard()
    }
}

extension Placard {
    init(artwork a: Artwork, compact: Bool = false) {
        self.init(title: a.placardTitle, lines: [a.placardArtist, a.placardMedium], compact: compact)
    }
}
