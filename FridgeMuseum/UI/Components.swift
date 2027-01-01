import SwiftUI
import UIKit

/// The home title on iPad: Bibi waving next to the magnets. Shrinks to fit the row; VoiceOver reads it as one header.
/// (The phone's title row has the magnets alone: HomeTitleRow.)
struct MagnetWordmark: View {
    /// 1 = 40 pt magnets.
    var size: CGFloat = 1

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
        HStack(alignment: .center, spacing: 6 * scale) {
            Image("bibi-wave")  // the asset has its own dark appearance
                .resizable().scaledToFit()
                .frame(height: 64 * scale)
            MagnetLetters(scale: scale)
        }
        .padding(.vertical, 4)
        .fixedSize()
    }
}

/// 冰箱美術館 spelled in fridge magnets: one per character in Chinese and Japanese (the localized app name
/// 冷蔵庫美術館), one per word in English. One size; whoever shows it picks the one that fits.
struct MagnetLetters: View {
    /// 1 = 40 pt magnets.
    var scale: CGFloat = 1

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

    /// The pieces are written out: this is one of the title row's choices (HomeTitleRow), and those must do without ForEach.
    var body: some View {
        let pieces = self.pieces   // 5 in Chinese, 6 in Japanese, 3 in English
        HStack(spacing: (AppLanguage.isCJK ? 4 : 6) * scale) {
            magnet(pieces[0])
            magnet(pieces[1])
            magnet(pieces[2])
            if pieces.count > 4 {
                magnet(pieces[3])
                magnet(pieces[4])
            }
            if pieces.count > 5 { magnet(pieces[5]) }
        }
        .fixedSize()
        .dynamicTypeSize(.large)   // a sign: its magnets don't grow with the text, so neither do the letters on them
    }

    private func magnet(_ piece: Piece) -> some View {
        let zh = AppLanguage.isCJK
        let tile: CGFloat = 40 * scale
        return Text(verbatim: piece.text)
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

/// Speech bubble with a tail on the leading side, pointing at Bibi.
/// UI polish round 3 (T5): one outline (body ∪ tail), so there is no seam where they overlap (the two sub-paths ran in
/// opposite directions and the non-zero rule cut a 1 pt slit) and a stroke never crosses the tail's root; the tail is
/// soft — its upper edge curves in and its tip sits 3 pt below the middle, so it reads as speaking towards Bibi.
struct SpeechBubble: Shape {
    var tail: CGFloat = 12

    func path(in r: CGRect) -> Path {
        let bubble = Path(roundedRect: CGRect(x: r.minX + tail, y: r.minY, width: r.width - tail, height: r.height),
                          cornerRadius: 20, style: .continuous)
        let cy = r.midY, x0 = r.minX + tail + 2          // the root reaches 2 pt into the body
        var t = Path()
        t.move(to: CGPoint(x: x0, y: cy - 9))
        t.addQuadCurve(to: CGPoint(x: r.minX, y: cy + 3), control: CGPoint(x: r.minX + tail * 0.45, y: cy - 1))
        t.addQuadCurve(to: CGPoint(x: x0, y: cy + 8), control: CGPoint(x: r.minX + tail * 0.6, y: cy + 6))
        t.closeSubpath()
        return bubble.union(t)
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
    /// A taller area for the finger around the 36 pt chip (the museum's filter row: 44).
    var tapHeight: CGFloat? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ChipLabel(title: title, systemImage: systemImage, selected: selected, tint: tint, showsMenuIndicator: showsMenuIndicator)
                .chipTapArea(tapHeight)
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
    /// The text when off (nil: `ink`); the museum's sort menu is teal.
    var ink: Color? = nil

    var body: some View {
        HStack(spacing: 5) {
            if let systemImage { Image(systemName: systemImage).imageScale(.small).fontWeight(.bold) }
            Text(verbatim: title).lineLimit(1)
            if showsMenuIndicator { Image(systemName: "chevron.down").imageScale(.small).fontWeight(.bold) }
        }
        .font(.fmFootnote(true))
        .padding(.horizontal, 14)
        .frame(minHeight: 36)
        .foregroundStyle(selected ? Palette.onAccent : (suggested ? Palette.muted : ink ?? Palette.ink))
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

extension View {
    /// 44 pt for the finger around a 36 pt chip (nil: as it is).
    func chipTapArea(_ height: CGFloat? = 44) -> some View {
        frame(minHeight: height).contentShape(Rectangle())
    }
}

/// One small line under a panel's title: what to do with the tool (裁切, 筆刷).
struct PanelCaption: Equatable {
    /// As shown (with HintLine's invisible line-break marks) and as VoiceOver reads it.
    var text: String
    var spoken: String
    /// Every line it may turn into while the panel is open: the tallest one decides the height, so the artwork above
    /// doesn't jump when the line changes.
    var heights: [String]

    init(text: String, spoken: String, heights: [String]) {
        self.text = text
        self.spoken = spoken
        var seen = Set<String>()
        self.heights = heights.filter { seen.insert($0).inserted }
    }
}

/// Cream card panel with a tape glyph, title and 完成 (the web's bottom sheet, inline).
/// Round 4 (B4): a 44 pt title row (完成 and the accessory take taps over all of it), the caption under it and 20 pt less
/// padding in all, so the artwork above gets the room. VoiceOver: the title is a header; the two-finger scrub closes it.
struct PanelCard<Content: View>: View {
    var title: String
    var caption: PanelCaption? = nil
    var onDone: () -> Void
    /// Optional small action next to 完成 (e.g. 重新自動找四角 in the crop panel).
    var accessoryIcon: String? = nil
    var accessoryLabel: String = ""
    var onAccessory: (() -> Void)? = nil
    @ViewBuilder var content: Content
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                // Decoration: with accessibility text sizes its room goes to the title.
                if !dynamicTypeSize.isAccessibilitySize {
                    Image("tape-mint").resizable().frame(width: 42, height: 14).rotationEffect(.degrees(-8))
                        .accessibilityHidden(true)
                }
                Text(verbatim: title).font(.fmTitle3).foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                if let accessoryIcon, let onAccessory {
                    Button(action: onAccessory) {
                        Image(systemName: accessoryIcon)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(Palette.tealInk)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(Palette.tealSoft))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .hoverEffect(.lift)
                    .accessibilityLabel(Text(verbatim: accessoryLabel))
                }
                Button(action: onDone) {
                    Text("完成").font(.fmBody(true)).foregroundStyle(Palette.tealInk)
                        .lineLimit(1)
                        .fixedSize()
                        .frame(minWidth: 44, minHeight: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .hoverEffect(.highlight)
            }
            if let caption {
                PanelCaptionLine(caption: caption)
                    .padding(.top, -4)   // the title row's 44 pt leave some air under the title already
                    .padding(.bottom, 10)
            }
            content
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .padding(.bottom, 12)
        .surfaceCard(radius: Radius.l, elevation: .card)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, onDone)
    }
}

/// A `PanelCaption` as drawn: as tall as its tallest line.
struct PanelCaptionLine: View {
    var caption: PanelCaption

    var body: some View {
        ZStack(alignment: .topLeading) {
            ForEach(caption.heights, id: \.self) { line in
                text(line).hidden().accessibilityHidden(true)
            }
            text(caption.text)
                .accessibilityLabel(Text(verbatim: caption.spoken))
        }
    }

    private func text(_ line: String) -> some View {
        Text(verbatim: CJKType.bindNumbers(line))
            .font(.fmCaption())
            .foregroundStyle(Palette.muted)
            .lineSpacing(FMFont.relaxedLineSpacing)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A scroll view as tall as its content, up to `cap` — beyond it the content scrolls, and its last points fade out so a
/// cut row reads as "more below". (A Layout, so the height is right in the first pass: nothing is measured and set
/// again.)
struct FittedScroll<Content: View>: View {
    var cap: CGFloat
    @ViewBuilder var content: Content
    @State private var overflows = false

    private static var fade: CGFloat { 24 }

    var body: some View {
        CappedHeight(cap: cap) {
            ScrollView(.vertical) {
                content
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.bottom, overflows ? Self.fade : 0)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollClipDisabled(!overflows)   // the knobs' shadows reach past the content while nothing scrolls
            .onScrollGeometryChange(for: Bool.self) { geo in
                geo.contentSize.height > geo.containerSize.height + 1
            } action: { _, over in
                overflows = over
            }
            .mask {
                if overflows {
                    VStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                            .frame(height: Self.fade)
                    }
                } else {
                    Rectangle().padding(-40)
                }
            }
        }
    }

    private struct CappedHeight: Layout {
        var cap: CGFloat

        func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
            guard let scroll = subviews.first else { return .zero }
            let ideal = scroll.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
            return CGSize(width: proposal.width ?? ideal.width,
                          height: EditLayout.panelContentHeight(content: ideal.height, cap: cap))
        }

        func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
            subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
        }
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
