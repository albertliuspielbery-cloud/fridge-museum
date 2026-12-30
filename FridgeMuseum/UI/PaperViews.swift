import SwiftUI

// Paper on the fridge: washi tape, hung prints, section headers and their count badges.

// MARK: Prints, tape, magnets, placards

enum TapeStyle: String, CaseIterable {
    case stripe = "tape-stripe", dots = "tape-dots", check = "tape-check", mint = "tape-mint"

    static func pick(_ id: UUID) -> TapeStyle {
        allCases[Int((wobble(id, salt: 3) + 1) * 1.999)]
    }
}

struct Tape: View {
    var style: TapeStyle = .stripe
    var width: CGFloat = 86
    var angle: Double = -3

    var body: some View {
        Image(style.rawValue)
            .resizable()
            .frame(width: width, height: width * 26 / 120)
            .rotationEffect(.degrees(angle))
            .elevation(.raised)
            .accessibilityHidden(true)
    }
}

/// A white photo print hung on the fridge with washi tape (or a magnet), slightly crooked.
struct HungPrint<Content: View>: View {
    var id: UUID
    var tilt: Double = 2.2
    var magnet: String? = nil
    var tape: TapeStyle? = nil
    var padding: CGFloat = 7
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(Palette.print)
            .compositingGroup()
            .elevation(.print)
            .overlay(alignment: .top) {
                if let magnet {
                    Image(magnet).resizable().scaledToFit().frame(width: 34).offset(y: -16).accessibilityHidden(true)
                } else {
                    Tape(style: tape ?? TapeStyle.pick(id), width: 80, angle: wobble(id, salt: 7) * 4).offset(y: -9)
                }
            }
            .rotationEffect(.degrees(wobble(id) * tilt))
    }
}

/// Section header in crayon: Huninn headline over a marker stroke, an optional subtitle and count.
struct CrayonHeader: View {
    var title: String
    var subtitle: String?
    var count: Int?
    var tape: TapeStyle = .mint
    /// nil: the fridge door ink (follows 冰箱顏色) — the header sits on the door.
    var ink: Color? = nil
    /// nil: `fmTitle` (22). The iPad home passes its bigger sizes (28 / 32).
    var size: CGFloat? = nil
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue

    private var onDoor: Bool { ink == nil }

    var body: some View {
        _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        let ink = self.ink ?? Palette.doorInk
        let marker: CGFloat = size.map { ($0 * 0.3).rounded() } ?? 7
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(size.map { Font.fmDisplay($0, relativeTo: .title2) } ?? .fmTitle)
                    .foregroundStyle(ink)
                    .background(alignment: .bottomLeading) {
                        Capsule().fill(Palette.highlighter).frame(height: marker)
                            .padding(.horizontal, 2)
                            .offset(y: 2)
                            .mask { Rectangle().fill(ImagePaint(image: Image("crayon-grain"), scale: 0.5)) }
                    }
                if let subtitle {
                    Text(verbatim: subtitle)
                        .font(.fmFootnote())
                        .foregroundStyle(onDoor ? Palette.doorMuted : Palette.muted)
                }
            }
            Spacer(minLength: 8)
            if let count {
                CountBadge(count: count, onDoor: onDoor)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// 「2 張」 next to a section title: quiet, so it never outshines the title (no shadow).
struct CountBadge: View {
    var count: Int
    /// On the fridge door: the cream paper; on the wall: `surface`.
    var onDoor = false

    var body: some View {
        Text("\(count) 張")
            .font(.fmCaption(true))
            .foregroundStyle(onDoor ? Palette.cardMuted : Palette.muted)
            .padding(.horizontal, 10)
            .frame(minHeight: 26)
            .background(Capsule().fill(onDoor ? Palette.card : Palette.surface))
            .overlay(Capsule().strokeBorder(onDoor ? Palette.cardLine : Palette.line, lineWidth: Border.hairline))
    }
}
