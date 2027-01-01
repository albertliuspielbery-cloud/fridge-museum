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
    /// Narrower when what it is on has less room (a bookmark-thin print).
    var width: CGFloat = 86
    var angle: Double = -3

    /// The artwork's shape (tape-*.svg, 120 × 26).
    static let shape: CGFloat = 120 / 26

    var body: some View {
        Image(style.rawValue)
            .resizable()
            .aspectRatio(Self.shape, contentMode: .fit)
            .overlay {
                // UI polish phase 2: a sheen across the tape (masked by the tape itself), like light on washi.
                LinearGradient(stops: [.init(color: PaperFinish.tapeGlossTop, location: 0),
                                       .init(color: PaperFinish.tapeGlossTop.opacity(0), location: 0.45),
                                       .init(color: PaperFinish.tapeGlossBottom, location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .mask(Image(style.rawValue).resizable())
            }
            .frame(maxWidth: width)
            .rotationEffect(.degrees(angle))
            // Close and tight: tape lies flat on the paper.
            .elevation(.tape)
            .accessibilityHidden(true)
    }
}

/// A white photo print hung on the fridge with washi tape (or a magnet), slightly crooked.
/// UI polish phase 2: paper lifted at its lower corners (PaperLift), a 0.5 pt edge by day, tape with a sheen, a magnet
/// that casts a shadow. Round 3 (T1): pure white paper (the cream lower half read as a mat); the curl is a faint
/// neutral shade along the bottom edge, in the paper's margin behind the artwork. The artwork itself is untouched.
/// Round 4: the tape and the magnet can be smaller (the home fridge, where the artwork fills its paper); the tape
/// never gets wider than the paper.
struct HungPrint<Content: View>: View {
    var id: UUID
    var tilt: Double = 2.2
    var magnet: String? = nil
    var tape: TapeStyle? = nil
    var padding: CGFloat = HungPrintMetrics.homeMat
    var tapeWidth: CGFloat = 80
    var magnetWidth: CGFloat = 34
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(alignment: .bottom) {
                // Behind the content, so it only shows in the mat under the artwork.
                ZStack(alignment: .bottom) {
                    Rectangle().fill(PaperFinish.top)
                    LinearGradient(colors: [PaperFinish.curl.opacity(0), PaperFinish.curl], startPoint: .top, endPoint: .bottom)
                        .frame(height: min(5, padding))
                }
            }
            .overlay(Rectangle().strokeBorder(PaperFinish.edge, lineWidth: 0.5))
            .compositingGroup()
            .modifier(PaperLift())
            .overlay(alignment: .top) {
                if let magnet {
                    Image(magnet).resizable().scaledToFit().frame(width: magnetWidth)
                        .elevation(.magnet)
                        .offset(y: -magnetWidth * 0.47).accessibilityHidden(true)
                } else {
                    // Half on the paper, half on the door.
                    Tape(style: tape ?? TapeStyle.pick(id), width: tapeWidth, angle: wobble(id, salt: 7) * 4)
                        .padding(.horizontal, 6)
                        .offset(y: -tapeWidth / Tape.shape * 0.52)
                }
            }
            .rotationEffect(.degrees(wobble(id) * tilt))
    }
}

/// HungPrint's mats as callers use them (layout maths that must match the drawing).
enum HungPrintMetrics {
    /// FridgeWork on the home fridge (HungPrint's default `padding`).
    static let homeMat: CGFloat = 7
}

/// Paper whose lower corners lift off the door (replaces `.elevation(.print)` on HungPrint): a close contact shadow, a
/// soft ambient one, and two hidden blocks behind the lower corners whose shadows show only past the paper's bottom
/// corners — faint in the middle, deeper at the corners. Goes outside the print's `compositingGroup()`.
struct PaperLift: ViewModifier {
    func body(content: Content) -> some View {
        content
            .elevation(.paperLift)
            .background {
                // Each block takes half the paper: at most 60 pt wide, 4 pt in from the sides, 7 pt up from the bottom,
                // turned 5° (round 3; its outer end drops about 2.6 pt — its lowest point stays ~4.4 pt behind the
                // paper's bottom edge). The shadow (r 6, y 10) shows past the two corners, faint in the middle.
                HStack(spacing: 0) {
                    corner(angle: -5, alignment: .bottomLeading)
                    corner(angle: 5, alignment: .bottomTrailing)
                }
                .accessibilityHidden(true)
            }
    }

    private func corner(angle: Double, alignment: Alignment) -> some View {
        Color.clear.overlay(alignment: alignment) {
            Rectangle().fill(PaperFinish.cornerFill)
                .frame(maxWidth: 60)
                .frame(height: 18)
                .padding(.horizontal, 4)
                .padding(.bottom, 7)
                .rotationEffect(.degrees(angle))
                .elevation(.paperCorner)
        }
    }
}

/// Section header in crayon: Huninn headline over a marker stroke, an optional subtitle and count.
/// Round 3: the marker is one clean stroke (T4: no grain mask, which showed as specks on 3× screens) — on the door a pale
/// chalk (`DoorFinish.marker`), on the wall a lighter yellow; Chinese / Japanese titles get a little tracking.
/// Round 4 (B1, B2): no hairline. On the wall the subtitle sits on the title's line (「114學年 下學期  2 月 – 7 月」) when it
/// fits, else under it, and the count at the grid's right edge; on the fridge door the count follows the title, 8 pt on.
struct CrayonHeader: View {
    var title: String
    var subtitle: String?
    var count: Int?
    var tape: TapeStyle = .mint
    /// nil: the fridge door ink (follows 冰箱顏色) — the header sits on the door.
    var ink: Color? = nil
    /// nil: `fmTitle` (22). The museum passes 24; the iPad home its bigger sizes (28 / 32).
    var size: CGFloat? = nil
    /// The badge shows the bare number (VoiceOver still says 件).
    var shortCount = false
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    @Environment(\.colorScheme) private var colorScheme
    /// Scales the marker with Dynamic Type (× 100 for precision).
    @ScaledMetric(relativeTo: .title2) private var markerScale: CGFloat = 100

    private var onDoor: Bool { ink == nil }

    /// The marker: `DoorFinish.marker` on the door, `highlighter` on the wall.
    private var markerColor: Color {
        guard onDoor else { return Palette.highlighter }
        return DoorFinish((FridgeColor(rawValue: fridgeColor) ?? .mint).tones, dark: colorScheme == .dark).marker
    }

    /// Chinese 0.6, Japanese 0.3, English 0.
    private static var titleTracking: CGFloat { AppLanguage.isJapanese ? 0.3 : AppLanguage.isCJK ? 0.6 : 0 }

    var body: some View {
        _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        return Group {
            if onDoor {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 8) {
                        titleText.layoutPriority(1)
                        badge
                        Spacer(minLength: 0)
                    }
                    subtitleText
                }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .center, spacing: 12) {
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            titleText
                            subtitleText
                        }
                        .lineLimit(1)
                        .fixedSize()
                        Spacer(minLength: 0)
                        badge
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .center, spacing: 12) {
                            titleText.layoutPriority(1)
                            Spacer(minLength: 0)
                            badge
                        }
                        subtitleText
                    }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var titleText: some View {
        // 22 → 8, 24 → 8, 28 → 10, 32 → 11 (about a third of the type size), growing with Dynamic Type.
        let fontSize = size ?? 22
        let marker = max(8, (fontSize * 0.34 * markerScale / 100).rounded())
        let color = markerColor
        return Text(verbatim: title)
            .font(size.map { Font.fmDisplay($0, relativeTo: .title2) } ?? .fmTitle)
            .tracking(Self.titleTracking)
            .foregroundStyle(ink ?? Palette.doorInk)
            .background(alignment: .bottomLeading) {
                // One stroke of a marker, a little past the text on both sides, slightly tilted, lighter at the end of
                // the stroke.
                RoundedRectangle(cornerRadius: marker * 0.45, style: .continuous)
                    .fill(LinearGradient(colors: [color, color.opacity(0.85)], startPoint: .leading, endPoint: .trailing))
                    .frame(height: marker)
                    .padding(.horizontal, -3)
                    .offset(y: 1)
                    .rotationEffect(.degrees(-0.6))
                    .accessibilityHidden(true)
            }
    }

    @ViewBuilder private var subtitleText: some View {
        if let subtitle {
            Text(verbatim: subtitle)
                .font(.fmCaption(true))
                .tracking(0.5)
                .foregroundStyle(onDoor ? Palette.doorMuted : Palette.muted)
        }
    }

    @ViewBuilder private var badge: some View {
        if let count {
            CountBadge.label(count, onDoor: onDoor, numberOnly: shortCount)
                .fixedSize()
        }
    }
}

/// 「2 件」 next to a title: quiet, so it never outshines the title (no shadow).
struct CountBadge: View {
    var count: Int
    /// On the fridge door: the cream paper; on the wall: `surface`.
    var onDoor = false
    /// Only the number (the museum's title on a narrow phone, in English).
    var numberOnly = false

    var body: some View { Self.label(count, onDoor: onDoor, numberOnly: numberOnly) }

    /// The badge itself, for the candidates of a ViewThatFits: no view in them has a body to build while laying out (see
    /// RowOrStack).
    static func label(_ count: Int, onDoor: Bool = false, numberOnly: Bool = false) -> some View {
        (numberOnly ? Text(verbatim: "\(count)") : Text("\(count) 件"))
            .font(.fmCaption2(true))
            .foregroundStyle(onDoor ? Palette.cardMuted : Palette.muted)
            .lineLimit(1)
            .padding(.horizontal, 9)
            .frame(minHeight: 22)
            .background(Capsule().fill(onDoor ? Palette.card : Palette.surface))
            .overlay(Capsule().strokeBorder(onDoor ? Palette.cardLine : Palette.line, lineWidth: Border.hairline))
            .accessibilityLabel(Text("\(count) 件"))
    }
}
