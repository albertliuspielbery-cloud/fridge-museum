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
            .overlay {
                // UI polish phase 2: a sheen across the tape (masked by the tape itself), like light on washi.
                LinearGradient(stops: [.init(color: PaperFinish.tapeGlossTop, location: 0),
                                       .init(color: PaperFinish.tapeGlossTop.opacity(0), location: 0.45),
                                       .init(color: PaperFinish.tapeGlossBottom, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .mask(Image(style.rawValue).resizable())
            }
            .rotationEffect(.degrees(angle))
            // Close and tight: tape lies flat on the paper.
            .shadow(color: PaperFinish.tapeShadow, radius: 0.8, y: 0.8)
            .accessibilityHidden(true)
    }
}

/// A white photo print hung on the fridge with washi tape (or a magnet), slightly crooked.
/// UI polish phase 2: paper that curves a little (a faint top-to-bottom gradient and a 0.5 pt edge by day), lifted at
/// its lower corners (PaperLift), tape with a sheen, a magnet that casts a shadow. The artwork itself is untouched.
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
            .background(LinearGradient(colors: [PaperFinish.top, PaperFinish.bottom], startPoint: .top, endPoint: .bottom))
            .overlay(Rectangle().strokeBorder(PaperFinish.edge, lineWidth: 0.5))
            .compositingGroup()
            .modifier(PaperLift())
            .overlay(alignment: .top) {
                if let magnet {
                    Image(magnet).resizable().scaledToFit().frame(width: 34)
                        .shadow(color: PaperFinish.magnetShadow, radius: 2.5, x: 1, y: 3)
                        .offset(y: -16).accessibilityHidden(true)
                } else {
                    Tape(style: tape ?? TapeStyle.pick(id), width: 80, angle: wobble(id, salt: 7) * 4).offset(y: -9)
                }
            }
            .rotationEffect(.degrees(wobble(id) * tilt))
    }
}

/// Paper whose lower corners lift off the door (replaces `.elevation(.print)` on HungPrint): a close contact shadow, a
/// soft ambient one, and two hidden blocks behind the lower corners whose shadows show only past the paper's bottom
/// corners — faint in the middle, deeper at the corners. Goes outside the print's `compositingGroup()`.
struct PaperLift: ViewModifier {
    func body(content: Content) -> some View {
        content
            .shadow(color: PaperFinish.contact, radius: 1, y: 0.5)
            .shadow(color: PaperFinish.ambient, radius: 12, y: 8)
            .background {
                // Each block takes half the paper: at most 72 pt wide, 6 pt in from the sides, 8 pt up from the bottom,
                // turned 4° (its outer end drops about 2.5 pt — still behind the paper).
                HStack(spacing: 0) {
                    corner(angle: -4, alignment: .bottomLeading)
                    corner(angle: 4, alignment: .bottomTrailing)
                }
                .accessibilityHidden(true)
            }
    }

    private func corner(angle: Double, alignment: Alignment) -> some View {
        Color.clear.overlay(alignment: alignment) {
            Rectangle().fill(PaperFinish.cornerFill)
                .frame(maxWidth: 72)
                .frame(height: 16)
                .padding(.horizontal, 6)
                .padding(.bottom, 8)
                .rotationEffect(.degrees(angle))
                .shadow(color: PaperFinish.cornerShadow, radius: 7, y: 7)
        }
    }
}

/// Section header in crayon: Huninn headline over a marker stroke, an optional subtitle and count.
/// UI polish phase 2 (an exhibition-wall title row): a hairline runs from the title's last line to the count, so the
/// count stays with its title instead of drifting to the far edge (on iPad the line stops at 440 pt and the rest of the
/// row stays empty). The subtitle is a small tracked label. From accessibility size 3 up the line is dropped.
struct CrayonHeader: View {
    var title: String
    var subtitle: String?
    var count: Int?
    var tape: TapeStyle = .mint
    /// nil: the fridge door ink (follows 冰箱顏色) — the header sits on the door.
    var ink: Color? = nil
    /// nil: `fmTitle` (22). The museum passes 24; the iPad home its bigger sizes (28 / 32).
    var size: CGFloat? = nil
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    private var onDoor: Bool { ink == nil }

    /// The hairline: the title colour, faint.
    private var rule: Color {
        if onDoor { return Palette.doorInk.opacity(colorScheme == .dark ? 0.25 : 0.22) }
        return Color(0x4A2F24, 0xF6EFE4, alpha: 0.15, darkAlpha: 0.18)
    }

    var body: some View {
        _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        let ink = self.ink ?? Palette.doorInk
        let marker: CGFloat = size.map { ($0 * 0.3).rounded() } ?? 7
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: 8) {
                Text(verbatim: title)
                    .font(size.map { Font.fmDisplay($0, relativeTo: .title2) } ?? .fmTitle)
                    .foregroundStyle(ink)
                    .background(alignment: .bottomLeading) {
                        Capsule().fill(Palette.highlighter).frame(height: marker)
                            .padding(.horizontal, 2)
                            .offset(y: 2)
                            .mask { Rectangle().fill(ImagePaint(image: Image("crayon-grain"), scale: 0.5)) }
                    }
                    .layoutPriority(2)
                if let count {
                    if dynamicTypeSize >= .accessibility3 {
                        Spacer(minLength: 8)
                    } else {
                        // Mid-height of the title's last line: the line's guide sits 6 pt below it.
                        Rectangle().fill(rule)
                            .frame(height: 1)
                            .frame(minWidth: 16, maxWidth: 440)
                            .alignmentGuide(.lastTextBaseline) { d in d[.bottom] + 6 }
                            .layoutPriority(1)
                            .accessibilityHidden(true)
                    }
                    CountBadge(count: count, onDoor: onDoor)
                        .fixedSize()
                }
                Spacer(minLength: 0)
            }
            if let subtitle {
                Text(verbatim: subtitle)
                    .font(.fmCaption(true))
                    .tracking(0.5)
                    .foregroundStyle(onDoor ? Palette.doorMuted : Palette.muted)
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
            .font(.fmCaption2(true))
            .foregroundStyle(onDoor ? Palette.cardMuted : Palette.muted)
            .padding(.horizontal, 9)
            .frame(minHeight: 22)
            .background(Capsule().fill(onDoor ? Palette.card : Palette.surface))
            .overlay(Capsule().strokeBorder(onDoor ? Palette.cardLine : Palette.line, lineWidth: Border.hairline))
    }
}
