import SwiftUI

// MARK: Controls

/// The main capsule (存到手機): a coloured face on a deeper base 3 pt below; the face sinks onto it when pressed.
struct PrimaryCapsuleStyle: ButtonStyle {
    var tint: Color = Palette.primary
    var deep: Color = Palette.primaryDeep
    var ink: Color = Palette.primaryInk
    /// The teal version (開啟 iCloud 同步, 加入): `onAccent` text, ≥ 4.5 : 1 at night too.
    static var teal: PrimaryCapsuleStyle { PrimaryCapsuleStyle(tint: Palette.teal, deep: Palette.tealDeep, ink: Palette.onAccent) }
    /// false for buttons that already restyle their disabled state (keeps text contrast readable).
    var dimsWhenDisabled = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.fmBody(true))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 14)
            .background {
                ZStack {
                    Capsule().fill(deep).offset(y: configuration.isPressed ? 1 : 3)
                    Capsule().fill(tint).offset(y: configuration.isPressed ? 2 : 0)
                }
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled || !dimsWhenDisabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// The second capsule (收進這次, 分享, 到美術館…): the same build as the main one — a cream face with a 1 pt edge on a
/// `surfaceBase` base 3 pt below — so the two sit side by side as one family (UI polish 12/31; it used to float on a
/// blurred shadow).
struct SecondaryCapsuleStyle: ButtonStyle {
    var ink: Color = Palette.tealInk
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.fmBody(true))
            .foregroundStyle(ink)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(maxWidth: .infinity, minHeight: 54)
            .padding(.horizontal, 14)
            .background {
                ZStack {
                    Capsule().fill(Palette.surfaceBase).offset(y: configuration.isPressed ? 1 : 3)
                    Capsule().fill(Palette.surface)
                        .overlay(Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline))
                        .offset(y: configuration.isPressed ? 2 : 0)
                }
            }
            .offset(y: configuration.isPressed ? 2 : 0)
            .opacity(isEnabled ? 1 : 0.5)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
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
struct StagePill<Icon: View>: View {
    var title: Text
    var ink: Color = Palette.tealInk
    /// The outline (and the fill when on). nil: no outline (全部保留 gets a hairline).
    var accent: Color? = Palette.teal
    var on = false
    @ViewBuilder var icon: Icon

    var body: some View {
        HStack(spacing: 6) {
            icon
            title
        }
        .font(.fmSubhead(true))
        .foregroundStyle(on ? Palette.onAccent : ink)
        .lineLimit(1)
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .background(Capsule().fill(on ? (accent ?? Palette.teal) : Palette.surface))
        .overlay {
            if let accent {
                Capsule().strokeBorder(on ? accent : ink, lineWidth: Border.outline)
            } else {
                Capsule().strokeBorder(Palette.line, lineWidth: Border.hairline)
            }
        }
        .contentShape(Capsule())
    }
}

extension StagePill where Icon == EmptyView {
    init(title: Text, ink: Color = Palette.tealInk, accent: Color? = Palette.teal, on: Bool = false) {
        self.init(title: title, ink: ink, accent: accent, on: on) { EmptyView() }
    }
}

/// Round cream knob (tool buttons, rotate buttons): a face on a base 2.5 pt below. The base is darker than the face in
/// both looks (`surfaceBase`; `tealDeep` under a selected knob).
struct RoundKnob: View {
    var systemImage: String
    var selected = false
    var size: CGFloat = 54

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.38, weight: .semibold))
            .foregroundStyle(selected ? Palette.onAccent : Palette.ink)
            .frame(width: size, height: size)
            .background {
                ZStack {
                    Circle().fill(selected ? Palette.tealDeep : Palette.surfaceBase).offset(y: 2.5)
                    Circle().fill(selected ? Palette.teal : Palette.surface)
                }
            }
            .elevation(.raised)
    }
}

/// 平面畫作 ● / 立體勞作 ● — the pill mode switch used on the counter and in the editor.
struct KindSwitch: View {
    @Binding var kind: ArtworkKind
    var long = true
    var compact = false

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ArtworkKind.allCases) { k in
                let selected = kind == k
                Button {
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
                    .padding(.horizontal, compact ? 12 : 16)
                    .frame(minHeight: compact ? 38 : 44)
                    .background {
                        if selected {
                            Capsule().fill(Palette.dockRaise).elevation(.raised)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Capsule().fill(Palette.counter2))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("作品類型"))
    }
}

/// Small rounded value badge next to slider titles (60 / 0°).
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
            .background(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).fill(Palette.surface2))
    }
}
