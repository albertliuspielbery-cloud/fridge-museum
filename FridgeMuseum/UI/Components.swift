import SwiftUI
import UIKit

// MARK: Kitchen wall

/// Warm wallpaper: a cream wall with a small diamond + dot motif (night kitchen: navy with faint stars).
/// UI polish 12/31: a wider grid, smaller marks and the motif at 60 %, so it stays behind small text and titles.
struct Wallpaper: View {
    var body: some View {
        Palette.wall
            .overlay {
                Canvas { ctx, size in
                    let t: CGFloat = 32
                    // Diamond 3.7 × 5.1 (0.85 of the old 4.4 × 6), dot 2.6.
                    let hw: CGFloat = 1.87, hh: CGFloat = 2.55, cx = t / 2, cy = t / 2 - 2
                    var diamonds = Path()
                    var dots = Path()
                    var y: CGFloat = 0
                    while y < size.height + t {
                        var x: CGFloat = 0
                        while x < size.width + t {
                            diamonds.move(to: CGPoint(x: x + cx, y: y + cy - hh))
                            diamonds.addLine(to: CGPoint(x: x + cx + hw, y: y + cy))
                            diamonds.addLine(to: CGPoint(x: x + cx, y: y + cy + hh))
                            diamonds.addLine(to: CGPoint(x: x + cx - hw, y: y + cy))
                            diamonds.closeSubpath()
                            dots.addEllipse(in: CGRect(x: x - 1.3, y: y - 1.3, width: 2.6, height: 2.6))
                            x += t
                        }
                        y += t
                    }
                    let motif = Palette.wallMotif.opacity(0.6)
                    ctx.fill(diamonds, with: .color(motif))
                    ctx.fill(dots, with: .color(motif))
                }
            }
            .ignoresSafeArea()
            .accessibilityHidden(true)
    }
}

// MARK: Fridge

/// One fridge door: mint enamel with a darker side panel (3D), a highlight strip and a handle.
struct FridgeDoorShape: View {
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue
    var top: CGFloat
    var bottom: CGFloat
    var handleHeight: CGFloat = 70

    var body: some View {
        let _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottom,
                                           bottomTrailingRadius: bottom, topTrailingRadius: top, style: .continuous)
        ZStack(alignment: .topLeading) {
            shape.fill(Palette.doorLo).offset(x: 10, y: 4)
            shape.fill(Palette.door)
            Capsule().fill(Palette.doorHi.opacity(0.85))
                .frame(width: 11, height: min(120, handleHeight * 1.4))
                .padding(.leading, 18).padding(.top, max(16, top * 0.6))
        }
        .overlay(alignment: .topTrailing) {
            Capsule().fill(Palette.doorLo)
                .frame(width: 9, height: handleHeight)
                .padding(.trailing, 18).padding(.top, max(18, top * 0.6))
        }
    }
}

/// The two-door fridge: freezer (Bibi's face lives here) on top, main door below.
struct Fridge<Freezer: View, Main: View>: View {
    @ViewBuilder var freezer: Freezer
    @ViewBuilder var main: Main

    var body: some View {
        VStack(spacing: 7) {
            freezer
                .frame(maxWidth: .infinity)
                .background(FridgeDoorShape(top: 40, bottom: 12, handleHeight: 64))
            main
                .frame(maxWidth: .infinity)
                .background(FridgeDoorShape(top: 12, bottom: 40, handleHeight: 120))
        }
        .padding(.trailing, 10)
        .overlay(alignment: .topLeading) {
            Image("fridge-bow").resizable().scaledToFit().frame(width: 44).offset(x: 10, y: -12)
                .accessibilityHidden(true)
        }
    }
}

/// The home title: Bibi waving next to 冰箱美術館 spelled in fridge magnets (one per character in Chinese and Japanese —
/// the localized app name 冷蔵庫美術館 — one per word in English). Shrinks to fit the row; VoiceOver reads it as one header.
struct MagnetWordmark: View {
    /// 1 on iPhone; bigger on the iPad home (1.4.0).
    var size: CGFloat = 1

    private struct Piece: Identifiable {
        let id: Int
        let text: String
        let color: Color
        /// White on most magnets; dark on the light yellow / orange ones so the letter stays readable.
        let ink: Color
        let angle: Double
    }

    private static let lightInk = Color(0xFFFFFF, 0x1E2340)
    private static let darkInk = Color(0x4A2F24, 0x1E2340)

    private var pieces: [Piece] {
        let angles: [Double] = [-6, 4, -3, 5, -4]
        if AppLanguage.isCJK {
            // zh 冰箱美術館 keeps its five colours; a sixth character (ja 冷蔵庫美術館) gets the orange magnet.
            let colors = [Palette.red, Palette.blue, Palette.yellow, Palette.green, Palette.purple, Palette.orange]
            let darkOn: Set<Int> = [2, 5]  // yellow, orange
            let name: String = AppLanguage.isChinese ? "冰箱美術館" : String(localized: "冰箱美術館")
            return name.enumerated().map {
                Piece(id: $0.offset, text: String($0.element), color: colors[$0.offset % colors.count],
                      ink: darkOn.contains($0.offset % colors.count) ? Self.darkInk : Self.lightInk,
                      angle: angles[$0.offset % 5])
            }
        }
        let colors = [Palette.orange, Palette.green, Palette.blue]
        return ["My", "Fridge", "Museum"].enumerated().map {
            Piece(id: $0.offset, text: $0.element, color: colors[$0.offset],
                  ink: $0.offset == 0 ? Self.darkInk : Self.lightInk, angle: angles[($0.offset + 1) % 5] * 0.8)
        }
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(scale: size)
            row(scale: size * 0.86)
            row(scale: size * 0.74)
            row(scale: size * 0.62)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("冰箱美術館"))
        .accessibilityAddTraits(.isHeader)
    }

    private func row(scale: CGFloat) -> some View {
        let zh = AppLanguage.isCJK
        let tile: CGFloat = 40 * scale
        return HStack(alignment: .center, spacing: 6 * scale) {
            Image("bibi-wave")  // the asset has its own dark appearance
                .resizable().scaledToFit()
                .frame(height: 64 * scale)
            HStack(spacing: (zh ? 4 : 6) * scale) {
                ForEach(pieces) { piece in
                    Text(verbatim: piece.text)
                        .font(.fmDisplay((zh ? 26 : 21) * scale, relativeTo: .largeTitle))
                        .foregroundStyle(piece.ink)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minWidth: zh ? tile : nil, minHeight: zh ? tile : 34 * scale)
                        .padding(.horizontal, zh ? 0 : 9 * scale)
                        .background {
                            RoundedRectangle(cornerRadius: 9 * scale, style: .continuous)
                                .fill(Color.black.opacity(0.14)).offset(y: 2.5 * scale)
                            RoundedRectangle(cornerRadius: 9 * scale, style: .continuous).fill(piece.color)
                        }
                        .rotationEffect(.degrees(piece.angle))
                }
            }
        }
        .padding(.vertical, 4)
        .fixedSize()
    }
}

/// Speech bubble with a tail on the leading side, pointing at Bibi.
struct SpeechBubble: Shape {
    var tail: CGFloat = 12

    func path(in r: CGRect) -> Path {
        var p = Path(roundedRect: CGRect(x: r.minX + tail, y: r.minY, width: r.width - tail, height: r.height),
                     cornerRadius: 20, style: .continuous)
        let cy = r.midY
        p.move(to: CGPoint(x: r.minX + tail + 1, y: cy - 9))
        p.addLine(to: CGPoint(x: r.minX, y: cy))
        p.addLine(to: CGPoint(x: r.minX + tail + 1, y: cy + 9))
        p.closeSubpath()
        return p
    }
}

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

// MARK: Crayon text

/// Multi-coloured crayon lettering (已掛上冰箱！): one crayon per character, grainy edges.
struct CrayonText: View {
    var text: String
    var size: CGFloat = 34
    /// Deeper crayons than the UI accents so every letter keeps ≥ 3:1 against the cream (light) / navy (dark) toast.
    static let crayons: [Color] = [
        Color(0xC63A22, 0xFF8A70), Color(0xB45A0C, 0xFFB45E), Color(0x23845A, 0x5EDCA6),
        Color(0x2F5CC4, 0x9DB6FF), Color(0x7646B5, 0xC6A8F7), Color(0xB83A70, 0xFFA6C8),
    ]

    var body: some View {
        let chars = Array(text)
        var t = Text(verbatim: "")
        var colorIndex = 0
        for ch in chars {
            let isSpace = ch == " "
            t = t + Text(verbatim: String(ch)).foregroundColor(isSpace ? .clear : Self.crayons[colorIndex % Self.crayons.count])
            if !isSpace { colorIndex += 1 }
        }
        let styled = t.font(.fmDisplay(size, relativeTo: .largeTitle)).tracking(1.5)
        // Solid letters at 85 % with the crayon grain on top: textured, but the flecks never drop the contrast.
        return ZStack {
            styled.opacity(0.85)
            styled.mask {
                Rectangle().fill(ImagePaint(image: Image("crayon-grain"), scale: 0.5))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: text))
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

/// A child's avatar: the photo avatar if there is one, else the colour circle with the initial.
/// Every place that shows a child uses this, so they all stay in step.
struct ChildAvatar: View {
    var child: Child
    var size: CGFloat = 26

    var body: some View {
        AvatarDot(hex: child.avatarColorHex, name: child.displayName, size: size,
                  image: AvatarImageCache.shared.image(for: child))
    }
}

/// Decorative (hidden from VoiceOver): the child's name is always shown next to it.
struct AvatarDot: View {
    var hex: String
    var name: String
    var size: CGFloat = 26
    var image: UIImage? = nil

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: size, height: size)
                    .clipShape(Circle())
            } else {
                Circle()
                    .fill(Color(hex: hex))
                    .frame(width: size, height: size)
                    .overlay(
                        Text(verbatim: Self.initial(of: name))
                            .font(.fm(size * 0.48, bold: true))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.4)
                            .padding(size * 0.08)
                    )
            }
        }
        .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: size > 30 ? 2.5 : 1.5))
        .accessibilityHidden(true)
    }

    /// Latin names → first letter; Chinese names → the last character (小明 → 明, the way kids are called).
    static func initial(of name: String) -> String {
        guard let first = name.first else { return "?" }
        let isCJK = first.unicodeScalars.first.map { (0x3400...0x9FFF).contains(Int($0.value)) } ?? false
        if isCJK, name.count >= 2, let last = name.last { return String(last) }
        return String(first).uppercased()
    }
}

/// Filter chip on the museum wall.
struct Chip: View {
    var title: String
    var systemImage: String?
    var selected: Bool
    /// The fill when selected: one of the `Palette.accent*` colours (onAccent text stays ≥ 4.5 : 1).
    var tint: Color = Palette.accentTeal
    var showsMenuIndicator = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ChipLabel(title: title, systemImage: systemImage, selected: selected, tint: tint, showsMenuIndicator: showsMenuIndicator)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// UI polish 12/31: at least 36 pt tall (grows with Dynamic Type instead of cutting the text), 1 pt edge when off,
/// an accent fill with `onAccent` text and the raised shadow when on. `suggested`: an automatic tag — no fill, a
/// dashed edge and muted text, so it reads as "the app's suggestion", not as disabled.
struct ChipLabel: View {
    var title: String
    var systemImage: String?
    var selected: Bool
    var tint: Color = Palette.accentTeal
    var showsMenuIndicator = false
    var suggested = false

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).imageScale(.small).fontWeight(.bold) }
            Text(verbatim: title).lineLimit(1)
            if showsMenuIndicator { Image(systemName: "chevron.down").imageScale(.small).fontWeight(.bold) }
        }
        .font(.fmFootnote(true))
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .foregroundStyle(selected ? Palette.onAccent : (suggested ? Palette.muted : Palette.ink))
        .background {
            if selected {
                Capsule().fill(tint).elevation(.raised)
            } else if !suggested {
                Capsule().fill(Palette.surface)
            }
        }
        .overlay {
            if !selected {
                Capsule().strokeBorder(Palette.line, style: StrokeStyle(lineWidth: Border.hairline, dash: suggested ? Border.dash : []))
            }
        }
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

/// Cream card panel with a tape glyph, title and 完成 (the web's bottom sheet, inline).
struct PanelCard<Content: View>: View {
    var title: String
    var onDone: () -> Void
    /// Optional small action next to 完成 (e.g. 重新自動找四角 in the crop panel).
    var accessoryIcon: String? = nil
    var accessoryLabel: String = ""
    var onAccessory: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image("tape-mint").resizable().frame(width: 42, height: 14).rotationEffect(.degrees(-8))
                    .accessibilityHidden(true)
                Text(verbatim: title).font(.fmTitle3).foregroundStyle(Palette.ink)
                Spacer()
                if let accessoryIcon, let onAccessory {
                    Button(action: onAccessory) {
                        Image(systemName: accessoryIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.tealInk)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Palette.tealSoft))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: accessoryLabel))
                    .padding(.trailing, 6)
                }
                Button(action: onDone) {
                    Text("完成").font(.fmBody(true)).foregroundStyle(Palette.tealInk)
                }
                .buttonStyle(.plain)
            }
            content
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .surfaceCard(radius: Radius.l, elevation: .card)
    }
}

/// Bibi as a tiny hint-giver next to a line of text. 1.6: Bibi bounces when the main message changes, hops when
/// `hop` goes up (the editor's capture is ready) and breathes a little now and then (BibiHintFigure; still with
/// Reduce Motion and in screenshot runs).
struct BibiHint: View {
    var text: String
    /// The main message without the line's extras (speck count, zoom tip): only this makes Bibi bounce. nil = `text`.
    var motionKey: String? = nil
    /// The line is 「冰冰正在整理這張作品…」 (no preview yet): Bibi stays still.
    var waiting = false
    /// Bumped by the editor when a fresh capture's first preview is ready (看起來可以了…).
    var hop = 0
    /// false while a tool, 比較 or part picking is open: no breathing.
    var breathes = true

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            BibiHintFigure(state: BibiMotion.HintState(text: text, motionKey: motionKey ?? text, waiting: waiting, hop: hop),
                           breathes: breathes)
                .frame(width: 30, height: 37)
                .accessibilityHidden(true)
            // UI polish 12/31: 「已自動清掉 3 個小黑點」 never breaks between the number and its words (CJKType).
            Text(verbatim: CJKType.bindNumbers(text))
                .font(.fmFootnote())
                .foregroundStyle(Palette.muted)
                .lineSpacing(FMFont.relaxedLineSpacing)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text(verbatim: text))
            Spacer(minLength: 0)
        }
    }
}

/// Invisible marker the screenshot UI tests wait for (content rendered, animations settled).
struct ReadyMarker: View {
    var body: some View {
        Rectangle().fill(Color.clear).frame(width: 1, height: 1)
            .accessibilityElement()
            .accessibilityIdentifier("fm.ready")
            .accessibilityLabel(Text(verbatim: "ready"))
    }
}

/// Thumbnail tile (session sheet, compact lists).
struct ArtworkThumb: View {
    let artwork: Artwork
    var processing: Bool = false

    var body: some View {
        let image = ThumbnailCache.shared.image(for: artwork)
        Rectangle()
            .fill(Palette.print)
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else if artwork.processingState == .failed {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(Palette.red)
                } else {
                    ProgressView()
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if artwork.isFavorite {
                    FavoriteBadge(size: 11).padding(4)
                }
            }
            .accessibilityLabel(Text(verbatim: "\(artwork.placardTitle), \(artwork.kind.title)"))
    }
}

/// ⭐ on a print: a yellow star on a small white disc with the raised shadow (was the system's black default shadow).
struct FavoriteBadge: View {
    /// Star size; the disc is 22 / 13 of it (13 → 22 on the standard museum tile).
    var size: CGFloat = 13

    var body: some View {
        Image(systemName: "star.fill")
            .font(.system(size: size, weight: .bold))
            .foregroundStyle(Palette.yellow)
            .frame(width: (size * 22 / 13).rounded(), height: (size * 22 / 13).rounded())
            .background(Circle().fill(.white))
            .elevation(.raised)
            .accessibilityHidden(true)
    }
}
