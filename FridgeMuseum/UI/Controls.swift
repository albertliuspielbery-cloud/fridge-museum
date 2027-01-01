import SwiftUI

// MARK: Control materials (UI polish phase 2, V5)

/// Colours only the controls use (their shadows — lift, letterpress, groove — are `Elevation` levels in Theme.swift).
private extension Palette {
    /// Round knob face, top → bottom (by day white → `surface` → a warm cream; at night a lifted navy → `surface`).
    static let knobTop = Color(0xFFFFFF, 0x353B66)
    static let knobBottom = Color(0xF8EEDD, 0x272C4E)
    /// The 1 pt light along a face's upper edge, fading out by its middle. Night: much fainter (no plastic shine).
    static let glossCream = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.7, darkAlpha: 0.10)
    static let glossAccent = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.7, darkAlpha: 0.12)
    /// Round 3 (T3): .45 → .55 by day, so the main capsule's upper edge reads next to the cream second capsule.
    static let glossPrimary = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.55, darkAlpha: 0.15)
    /// Round 3 (T3): the soft band of light over the main capsule's top third (white .20 by day, .10 at night),
    /// fading out by 36 % of its height — above the text, whose top is at about 31 % (white text stays ≥ 4.5 : 1).
    static let sheenPrimary = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.20, darkAlpha: 0.10)
    static let glossPill = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.6, darkAlpha: 0.10)
    static let glossSwitch = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.9, darkAlpha: 0.14)
    /// The shade over the lower part of every base, and its rim: the control's thickness reads on the cream wall by
    /// day whatever `surfaceBase` is (a warm brown by day, black at night).
    static let baseShade = Color(0x7A4A20, 0x000000, alpha: 0.24, darkAlpha: 0.35)
    static let baseRim = Color(0x7A4A20, 0x000000, alpha: 0.16, darkAlpha: 0.45)
    /// The same on the cream `surfaceBase`, lighter by day: since the merge with phase 2's A the day base is itself
    /// darker (#E6CCA6), and the full shade on top made the cream knobs' and second capsule's base a heavier step
    /// (about 2.1 : 1 at its foot) than the main capsule's red one (1.7). Night is unchanged.
    static let creamBaseShade = Color(0x7A4A20, 0x000000, alpha: 0.10, darkAlpha: 0.35)
    static let creamBaseRim = Color(0x7A4A20, 0x000000, alpha: 0.12, darkAlpha: 0.45)
    /// The groove of the 畫作／勞作 switch and of value badges: shaded at the top edge, lit at the bottom edge.
    static let grooveTop = Color(0x000000, 0x000000, alpha: 0.10, darkAlpha: 0.35)
    static let grooveBottom = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.7, darkAlpha: 0.06)
    /// The 1 pt letterpress under the main capsule's text.
    static func emboss(deep: Color, dark: Bool) -> Color { dark ? Color.white.opacity(0.25) : deep.opacity(0.5) }
}

/// A 1 pt highlight along the top of a shape that fades out by its middle: the light catching the upper edge.
private struct TopGloss<S: InsettableShape>: View {
    var shape: S
    var color: Color
    /// Inset from the shape's edge (inside an outline).
    var inset: CGFloat = 0

    var body: some View {
        shape.inset(by: inset)
            .strokeBorder(LinearGradient(stops: [.init(color: color, location: 0), .init(color: color.opacity(0), location: 0.5)],
                                         startPoint: .top, endPoint: .bottom),
                          lineWidth: 1)
            .allowsHitTesting(false)
    }
}

/// The base under a raised face (its visible part is the strip below the face): the fill, shaded toward the bottom,
/// with a faint rim. `cream`: the `surfaceBase` under cream faces (a lighter shade by day).
private struct ControlBase<S: InsettableShape>: View {
    var shape: S
    var fill: Color
    var cream = false

    var body: some View {
        let shade = cream ? Palette.creamBaseShade : Palette.baseShade
        shape.fill(fill)
            .overlay(shape.fill(LinearGradient(stops: [.init(color: shade.opacity(0), location: 0.4),
                                                       .init(color: shade, location: 1)],
                                               startPoint: .top, endPoint: .bottom)))
            .overlay(shape.strokeBorder(cream ? Palette.creamBaseRim : Palette.baseRim, lineWidth: 0.75))
    }
}

/// The shadow under a raised control (base + face as one shape; the label casts none): `Elevation.control`.
private struct ControlLift: ViewModifier {
    func body(content: Content) -> some View {
        content
            .compositingGroup()
            .elevation(.control)
    }
}

// MARK: Controls

/// The main capsule (存到手機): a coloured face on a deeper base 3 pt below; the face sinks onto it when pressed.
/// UI polish phase 2 (V5): the face is a vertical gradient — by day it only gets darker toward the bottom (white text
/// stays ≥ 4.5 : 1: `primary` 4.9, its bottom about 5.1), at night it lifts at the top (dark text: 7.6 / 6.2) — with a
/// 1 pt light along the upper edge and the text pressed 1 pt into the face.
struct PrimaryCapsuleStyle: ButtonStyle {
    var tint: Color = Palette.primary
    var deep: Color = Palette.primaryDeep
    var ink: Color = Palette.primaryInk
    /// The teal version (開啟 iCloud 同步, 加入): `onAccent` text, ≥ 4.5 : 1 at night too.
    static var teal: PrimaryCapsuleStyle { PrimaryCapsuleStyle(tint: Palette.teal, deep: Palette.tealDeep, ink: Palette.onAccent) }
    /// false for buttons that already restyle their disabled state (keeps text contrast readable).
    var dimsWhenDisabled = true
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    /// Round 3 (T3): a fuller face — by day `tint` down to 45 %, then toward `deep` (32 % at the bottom; white text on
    /// `primary` 4.9 : 1, 5.6 at the bottom); at night lifted at the top and a little deeper at the bottom (dark text
    /// ≥ 6.2 : 1 throughout).
    private var face: LinearGradient {
        let stops: [Gradient.Stop] = scheme == .dark
            ? [.init(color: tint.mix(with: .white, by: 0.14), location: 0), .init(color: tint, location: 0.5),
               .init(color: tint.mix(with: deep, by: 0.18), location: 1)]
            : [.init(color: tint, location: 0), .init(color: tint, location: 0.45),
               .init(color: tint.mix(with: deep, by: 0.32), location: 1)]
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    /// The soft light over the face's top third (round 3).
    private var sheen: LinearGradient {
        LinearGradient(stops: [.init(color: Palette.sheenPrimary, location: 0),
                               .init(color: Palette.sheenPrimary.opacity(0), location: 0.36)],
                       startPoint: .top, endPoint: .bottom)
    }

    /// A crisp 1 pt outline (round 3): `deep` by day, black at night — the face no longer melts into the base or wall.
    private var edge: Color { scheme == .dark ? Color.black.opacity(0.25) : deep.opacity(0.35) }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .font(.fmBody(true))
            .foregroundStyle(ink)
            .elevation(.emboss(Palette.emboss(deep: deep, dark: scheme == .dark)))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 14)
            .background {
                // The whole button moves 2 pt when pressed; the base moves back 2 pt, so it stays put and the face
                // sinks onto it (1 pt of base still shows).
                ZStack {
                    ControlBase(shape: Capsule(), fill: deep).offset(y: pressed ? 1 : 3)
                    Capsule().fill(face)
                        .overlay(Capsule().fill(sheen))
                        .overlay(Capsule().strokeBorder(edge, lineWidth: Border.hairline))
                        .overlay(TopGloss(shape: Capsule(), color: Palette.glossPrimary, inset: Border.hairline))
                }
                .modifier(ControlLift())
            }
            .offset(y: pressed ? 2 : 0)
            .opacity(isEnabled || !dimsWhenDisabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// The second capsule (收進這次, 分享, 到美術館…): the same build as the main one — a cream face with a 1 pt edge on a
/// `surfaceBase` base 3 pt below — so the two sit side by side as one family (UI polish 12/31; it used to float on a
/// blurred shadow). Phase 2 (V5): the face is lighter at the top with a 1 pt light along its upper edge, and the base
/// is shaded toward the bottom with a rim and a contact shadow, so its thickness shows on the cream wall.
struct SecondaryCapsuleStyle: ButtonStyle {
    var ink: Color = Palette.tealInk
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let top = Palette.surface.mix(with: .white, by: scheme == .dark ? 0.06 : 0.6)
        return configuration.label
            .font(.fmBody(true))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 14)
            .background {
                ZStack {
                    ControlBase(shape: Capsule(), fill: Palette.surfaceBase, cream: true).offset(y: pressed ? 1 : 3)
                    Capsule().fill(LinearGradient(colors: [top, Palette.surface], startPoint: .top, endPoint: .bottom))
                        .overlay(Capsule().strokeBorder(Palette.controlEdge, lineWidth: Border.hairline))
                        .overlay(TopGloss(shape: Capsule(), color: Palette.glossCream, inset: Border.hairline))
                }
                .modifier(ControlLift())
            }
            .offset(y: pressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// Press feedback for raised knobs (round 3, P1-5): the editor's tool knobs, the crop panel's rotate knobs, the
/// detail page's 編輯 and 分享 knobs. Pressed, the knob sinks 1.5 pt, shrinks to 97 % and darkens 2 % (ease-out
/// 0.12 s); with Reduce Motion it only darkens (4 %), no movement. Nothing moves until a finger is down, so
/// screenshots (DemoMode) stay still.
struct KnobPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let moves = pressed && !reduceMotion
        return configuration.label
            .brightness(pressed ? (reduceMotion ? -0.04 : -0.02) : 0)
            .scaleEffect(moves ? 0.97 : 1)
            .offset(y: moves ? 1.5 : 0)
            .animation(.easeOut(duration: 0.12), value: pressed)
    }
}

/// An artwork on the fridge or the museum wall (round 4): a finger presses the paper. It shrinks to 97 % and springs
/// back when let go (`.plain` only dimmed it); with Reduce Motion it dims and nothing moves. The print, its tape and its
/// placard move as one. Nothing moves until a finger is down, so screenshots (DemoMode) stay still.
struct PaperPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .opacity(pressed && reduceMotion ? 0.7 : 1)
            .scaleEffect(pressed && !reduceMotion ? 0.97 : 1)
            .animation(pressed || reduceMotion ? .easeOut(duration: 0.12) : .spring(duration: 0.35, bounce: 0.35), value: pressed)
    }
}

/// Small pill on a cream surface (復原一筆 / 清除所有筆刷 / 重新自動找四角).
struct SoftPillStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.fmSubhead(true))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 44)
            .padding(.horizontal, 10)
            .background(Capsule().fill(Palette.surface2))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(isEnabled ? 1 : 0.45)
    }
}

/// The small pills on cards (看一下, 改成勞作, 保持畫作, 繼續, 全部存到照片, 之後再說…): 36 pt to the eye, 44 pt to the
/// finger (4 pt of tap area above and below, part of the button — `hintCardTapArea`). Filled: an accent with
/// `onAccent` text; outlined: a 1.5 pt edge in the text colour.
struct CardPillStyle: ButtonStyle {
    /// How far a 36 pt pill takes taps above and below its edges: 44 pt in all (`hintCardTapArea`, EditView's stage).
    static let tapSlop: CGFloat = 4

    enum Look {
        case filled(Color, ink: Color = Palette.onAccent)
        /// `fill` behind the outline (nil: clear, e.g. on the sticky note).
        case outlined(Color, fill: Color? = Palette.surface)
    }

    var look: Look
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let ink: Color
        let fill: Color?
        let edge: Color?
        switch look {
        case .filled(let tint, let i):
            ink = i; fill = tint; edge = nil
        case .outlined(let i, let f):
            ink = i; fill = f; edge = i
        }
        return configuration.label
            .font(.fmSubhead(true))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background { if let fill { Capsule().fill(fill) } }
            .overlay { if let edge { Capsule().strokeBorder(edge, lineWidth: Border.outline) } }
            .contentShape(Capsule())
            .hintCardTapArea()
            .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.5))
    }
}

/// Pills on the editor stage (範例, 不要這張, 對比, 點選要留的部分, 全部保留): 36 pt minimum, a 1.5 pt outline;
/// `on` = filled with the accent and `onAccent` text (對比 / 完成選取 while on).
/// Phase 2 (V5): a 1 pt light inside the upper edge; while on, the fill is a gradient like a selected knob (by day
/// darker toward the bottom, at night lifted at the top: `onAccent` only gains contrast); a `raised` contact shadow
/// on the door.
struct StagePill<Icon: View>: View {
    var title: Text
    var ink: Color = Palette.tealInk
    /// The outline (and the fill when on). nil: no outline (全部保留 gets a hairline).
    var accent: Color? = Palette.teal
    var on = false
    /// false: the icon alone (round 4: 對比 beside an upright drawing while a panel is open).
    var showsTitle = true
    @ViewBuilder var icon: Icon
    @Environment(\.colorScheme) private var scheme

    private var onFill: LinearGradient {
        let a = accent ?? Palette.teal
        let colors = scheme == .dark ? [a.mix(with: .white, by: 0.12), a] : [a, a.mix(with: .black, by: 0.12)]
        return LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        HStack(spacing: 6) {
            icon
            if showsTitle { title }
        }
        .font(.fmSubhead(true))
        .foregroundStyle(on ? Palette.onAccent : ink)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background {
            Group {
                if on {
                    Capsule().fill(onFill)
                } else {
                    Capsule().fill(Palette.surface)
                }
            }
            .elevation(.raised)
        }
        .overlay {
            if let accent {
                Capsule().strokeBorder(on ? accent : ink, lineWidth: Border.outline)
            } else {
                Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline)
            }
        }
        .overlay {
            TopGloss(shape: Capsule(), color: on ? Palette.glossAccent : Palette.glossPill,
                     inset: accent == nil ? Border.hairline : Border.outline)
        }
        .contentShape(Capsule())
    }
}

extension StagePill where Icon == EmptyView {
    init(title: Text, ink: Color = Palette.tealInk, accent: Color? = Palette.teal, on: Bool = false) {
        self.init(title: title, ink: ink, accent: accent, on: on) { EmptyView() }
    }
}

/// Round cream knob (tool buttons, rotate buttons): a face on a base below. The base is darker than the face in
/// both looks (`surfaceBase`; `tealDeep` under a selected knob).
/// Phase 2 (V5): the face is a vertical gradient (white → `surface` → warm cream; selected teal gets darker toward the
/// bottom by day — its `onAccent` icon would drop to 3.7 : 1 on a lifted top — and lifts at night) with a 1 pt light
/// along the upper edge; unselected faces get a 1 pt `line` edge. The base is 3 pt deep on the 54 pt knob (2.5 on
/// the 46 pt crop knobs), shaded toward the bottom with a rim, and the knob casts a contact + ambient shadow — the
/// depth reads by day on the cream wall, not only through the `surfaceBase` value.
struct RoundKnob: View {
    var systemImage: String
    var selected = false
    var size: CGFloat = 54
    @Environment(\.colorScheme) private var scheme

    private var face: LinearGradient {
        let stops: [Gradient.Stop]
        if selected {
            stops = scheme == .dark
                ? [.init(color: Palette.teal.mix(with: .white, by: 0.12), location: 0), .init(color: Palette.teal, location: 1)]
                : [.init(color: Palette.teal, location: 0), .init(color: Palette.teal.mix(with: Palette.tealDeep, by: 0.15), location: 1)]
        } else {
            stops = scheme == .dark
                ? [.init(color: Palette.knobTop, location: 0), .init(color: Palette.knobBottom, location: 1)]
                : [.init(color: Palette.knobTop, location: 0), .init(color: Palette.surface, location: 0.5),
                   .init(color: Palette.knobBottom, location: 1)]
        }
        return LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        let depth: CGFloat = size >= 50 ? 3 : 2.5
        Image(systemName: systemImage)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(selected ? Palette.onAccent : Palette.ink)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    ControlBase(shape: Circle(), fill: selected ? Palette.tealDeep : Palette.surfaceBase, cream: !selected)
                        .offset(y: depth)
                    Circle().fill(face)
                        .overlay {
                            if !selected { Circle().strokeBorder(Palette.controlEdge, lineWidth: Border.hairline) }
                        }
                        .overlay(TopGloss(shape: Circle(), color: selected ? Palette.glossAccent : Palette.glossCream,
                                          inset: selected ? 0 : Border.hairline))
                }
                .modifier(ControlLift())
            }
    }
}

/// 平面畫作 ● / 立體勞作 ● — the pill mode switch used on the counter and in the editor.
/// Phase 2 (V5): the track is a groove (an inner shadow and a 1 pt edge shaded at the top, lit at the bottom); the
/// selected pill is lighter at the top with a 1 pt light along its upper edge.
struct KindSwitch: View {
    @Binding var kind: ArtworkKind
    var long = true
    var compact = false
    /// On each side of a word (nil: 16, compact 12). The home's counter takes it in on a narrow phone.
    var sidePadding: CGFloat? = nil
    /// Round 3 (P1-5): the parent's own taps that changed the kind. The selection tick follows this count, not
    /// `kind`, so an automatic switch (1.5 自動判斷, DemoMode) never buzzes.
    @State private var taps = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ArtworkKind.allCases) { k in
                let selected = kind == k
                Button {
                    if kind != k { taps += 1 }
                    withAnimation(.spring(duration: 0.25)) { kind = k }
                } label: {
                    HStack(spacing: 7) {
                        Circle().fill(selected ? Palette.color(for: k) : Palette.faint.opacity(0.7))
                            .frame(width: 9, height: 9)
                        Text(verbatim: long ? k.longTitle : k.title)
                            .font(compact ? .fmSubhead(true) : .fmBody(true))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(selected ? Palette.ink : Palette.muted)
                    .padding(.horizontal, sidePadding ?? (compact ? 12 : 16))
                    .frame(minHeight: compact ? 38 : 44)
                    .background {
                        if selected {
                            Capsule()
                                .fill(LinearGradient(colors: [Palette.dockRaise, Palette.dockRaise.mix(with: Palette.counter2, by: 0.35)],
                                                     startPoint: .top, endPoint: .bottom))
                                .overlay(TopGloss(shape: Capsule(), color: Palette.glossSwitch))
                                .elevation(.raised)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityShowsLargeContentViewer { Text(verbatim: k.longTitle) }
            }
        }
        .padding(4)
        .background {
            Capsule().fill(Elevation.groove(Palette.counter2, radius: 2, y: 1.5))
                .overlay(Capsule().strokeBorder(LinearGradient(colors: [Palette.grooveTop, Palette.grooveBottom],
                                                               startPoint: .top, endPoint: .bottom),
                                                lineWidth: 1))
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("作品類型"))
        .sensoryFeedback(.selection, trigger: taps)
    }
}

/// Small rounded value badge next to slider titles (60 / 0°): a slight groove (phase 2, like the 畫作／勞作 track).
struct ValueBadge: View {
    var text: String

    var body: some View {
        Text(verbatim: text)
            .font(.fmSubhead(true))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .frame(minWidth: 44)
            .padding(.vertical, 4)
            .padding(.horizontal, 6)
            .background(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous)
                .fill(Elevation.groove(Palette.surface2, radius: 1.5, y: 1)))
    }
}
