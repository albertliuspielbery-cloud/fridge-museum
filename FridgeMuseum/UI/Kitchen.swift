import SwiftUI

// The kitchen itself: the wall, the fridge doors (home, detail page) and the editor stage's door.

// MARK: Kitchen wall

/// Warm wallpaper: a cream wall with a small diamond + dot motif (night kitchen: navy with faint stars).
/// UI polish 12/31: a wider grid, smaller marks and the motif at 60 %, so it stays behind small text and titles.
/// Phase 2: lit from above (WallLight) — brighter at the top with a window glow at the top left, a little warmer and
/// darker towards the counter, and the motif fading out behind the title and navigation bar. One Canvas, drawn again
/// only when the size or the look changes (it is a background; it doesn't scroll).
struct Wallpaper: View {
    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(rect), with: .color(Palette.wall))

            // Motif: diamond 3.7 × 5.1 (0.85 of the old 4.4 × 6), dot 2.6, every 32 pt; each row's opacity rises from
            // 35 % at the top to full at 35 % of the height (and the motif itself is drawn at 60 %).
            let t: CGFloat = 32
            let hw: CGFloat = 1.87, hh: CGFloat = 2.55, cx = t / 2, cy = t / 2 - 2
            let fullAt = max(1, size.height * WallLight.motifFullAt)
            var y: CGFloat = 0
            while y < size.height + t {
                var diamonds = Path()
                var dots = Path()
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
                let fade = Double(min(1, max(0, (y + cy) / fullAt)))
                let strength = WallLight.motifTopOpacity + (1 - WallLight.motifTopOpacity) * fade
                let motif = Palette.wallMotif.opacity(0.6 * strength)
                ctx.fill(diamonds, with: .color(motif))
                ctx.fill(dots, with: .color(motif))
                y += t
            }

            // Light from above: a wash at the top, clear in the middle, a warm tint by the counter.
            ctx.fill(Path(rect), with: .linearGradient(
                Gradient(stops: WallLight.verticalStops()),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // The window glow at the top left (where Bibi and the title are).
            ctx.fill(Path(rect), with: .radialGradient(
                Gradient(colors: [WallLight.window, WallLight.window.opacity(0)]),
                center: CGPoint(x: size.width * WallLight.windowCenter.x, y: size.height * WallLight.windowCenter.y),
                startRadius: 0, endRadius: max(size.width, size.height) * WallLight.windowRadius))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

extension WallLight {
    /// Where the wash from the top has faded out and the warm tint by the counter begins (fraction of the height).
    static let split: CGFloat = 0.45

    /// The light from above (a wash at the top, clear in the middle, a warm tint by the counter) over the stretch of the
    /// screen from `t0` to `t1` (fractions of its height), as stops from 0 to 1 across that stretch. Wallpaper draws the
    /// whole height; WallBand only the strip it covers, so the two always match.
    static func verticalStops(from t0: CGFloat = 0, to t1: CGFloat = 1) -> [Gradient.Stop] {
        let t0 = min(max(t0, 0), 1), t1 = min(max(t1, t0), 1)
        let span = max(t1 - t0, 0.0001)
        func wash(_ t: CGFloat) -> Color { topWash.opacity(Double(max(0, 1 - t / split))) }
        func tint(_ t: CGFloat) -> Color { bottomTint.opacity(Double(max(0, (t - split) / (1 - split)))) }
        if t1 <= split { return [.init(color: wash(t0), location: 0), .init(color: wash(t1), location: 1)] }
        if t0 >= split { return [.init(color: tint(t0), location: 0), .init(color: tint(t1), location: 1)] }
        let mid = (split - t0) / span
        return [.init(color: wash(t0), location: 0), .init(color: wash(split), location: mid),
                .init(color: tint(split), location: mid), .init(color: tint(t1), location: 1)]
    }
}

/// The lit wall without its motif, for a bar that hides content scrolling under it (作品頁的按鈕列): the wall colour
/// and WallLight's light at the height of the screen the bar covers, so the bar and its fade match the wall behind
/// them — a flat `wall` showed as a lighter band against the wall's warmer, darker bottom. The top `fade` points fade
/// in from clear. Meant for bars that reach the bottom of the screen (where Wallpaper ends); the window glow at the
/// top left never reaches down there.
struct WallBand: View {
    var opacity: Double = 1
    var fade: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            let frame = geo.frame(in: .global)
            let bottom = max(frame.maxY, 1)
            ZStack {
                Palette.wall
                LinearGradient(stops: WallLight.verticalStops(from: frame.minY / bottom, to: 1),
                               startPoint: .top, endPoint: .bottom)
            }
            .opacity(opacity)
            .mask {
                VStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(0), .black], startPoint: .top, endPoint: .bottom)
                        .frame(height: fade)
                    Rectangle()
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The lit wall itself across the top of the screen down to `height` (the navigation bar's bottom edge), fading out
/// over `fade` pt below it (round 3, merger's note): a screen whose content scrolls under its navigation bar (美術館)
/// shows the wall there, not a flat `wall`-coloured bar — the lit wall is brighter at the top and has the window glow
/// on the left, so a flat bar made a visible step once content scrolled under it. It is the same Wallpaper drawing
/// (same full-screen canvas, same light), masked to the band, so it lines up pixel for pixel with the wall behind it.
/// Put it over the scroll view with the system bar background hidden.
struct WallTopBand: View {
    var height: CGFloat
    var fade: CGFloat = 8

    var body: some View {
        Wallpaper()
            .mask(alignment: .top) {
                // `height` is a screen position: measured from wherever this frame starts (the screen top, as the
                // wallpaper ignores the safe area), so the band always ends at the bar's bottom edge.
                GeometryReader { geo in
                    let band = height - geo.frame(in: .global).minY
                    if band > 0 {
                        VStack(spacing: 0) {
                            Rectangle().frame(height: band)
                            LinearGradient(colors: [.black, .black.opacity(0)], startPoint: .top, endPoint: .bottom)
                                .frame(height: fade)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: Fridge

/// The enamel door drawn in code (UI polish phase 2): a shaded side panel, a face lit from above, a curved sheen, a top
/// highlight, an inner edge, the highlight strip and the handle. FridgeDoorShape and StageDoor both draw this.
/// Follows 冰箱顏色: the values are mixes of the door's own tones (DoorFinish).
struct DoorSurface: View {
    var top: CGFloat
    var bottom: CGFloat
    /// nil: no handle (the editor stage).
    var handleHeight: CGFloat? = 70
    /// The editor stage while 裁切 is open.
    var cropping = false
    /// The freezer: its face casts a small shadow on the seam below it.
    var castsGapShadow = false
    var sideOffset = CGSize(width: 10, height: 4)
    /// The highlight strip (nil: sized and placed from the handle, as on the fridge doors).
    var strip: CGRect? = nil
    /// Round 3 (P1-1): the lower corners on their own (nil: `bottom`) — the iPad French doors' inner lower corners are
    /// 12, so the seam between them is one clean channel down to the cabinet.
    var bottomLeading: CGFloat? = nil
    var bottomTrailing: CGFloat? = nil

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue

    var body: some View {
        let finish = DoorFinish((FridgeColor(rawValue: fridgeColor) ?? .mint).tones, dark: colorScheme == .dark,
                                cropping: cropping)
        let shape = UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: bottomLeading ?? bottom,
                                           bottomTrailingRadius: bottomTrailing ?? bottom, topTrailingRadius: top,
                                           style: .continuous)
        let stripRect = strip ?? CGRect(x: 18, y: max(16, top * 0.6), width: 11, height: min(120, (handleHeight ?? 70) * 1.4))
        ZStack(alignment: .topLeading) {
            // ① The side panel (the door's thickness), darker towards the bottom.
            shape.fill(LinearGradient(colors: [finish.sideTop, finish.sideBottom], startPoint: .top, endPoint: .bottom))
                .offset(sideOffset)
            // ② The face.
            if castsGapShadow {
                shape.fill(LinearGradient(stops: finish.face, startPoint: .top, endPoint: .bottom))
                    .elevation(.seam(finish.gapShadow))
            } else {
                shape.fill(LinearGradient(stops: finish.face, startPoint: .top, endPoint: .bottom))
            }
            // ③ The enamel's sheen across the curve.
            shape.fill(LinearGradient(stops: finish.sheen, startPoint: .leading, endPoint: .trailing))
            // ④ A highlight along the top edge only.
            shape.strokeBorder(finish.topHighlight, lineWidth: 1.5)
                .mask(alignment: .top) {
                    LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .top, endPoint: .bottom)
                        .frame(height: 28)
                }
            // ⑤ A crisp inner edge.
            shape.strokeBorder(finish.innerEdge, lineWidth: 1)
            // ⑥ The highlight strip, fading downwards.
            Capsule()
                .fill(LinearGradient(colors: [finish.strip, finish.strip.opacity(0)], startPoint: .top, endPoint: .bottom))
                .frame(width: stripRect.width, height: stripRect.height)
                .padding(.leading, stripRect.minX).padding(.top, stripRect.minY)
        }
        .overlay(alignment: .topTrailing) {
            // ⑦ The handle.
            if let handleHeight {
                FridgeHandle(finish: finish, height: handleHeight)
                    .padding(.trailing, 18).padding(.top, max(18, top * 0.6))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A fridge handle: a rounded bar lit from the left on two small mounts, casting a short shadow on the door.
struct FridgeHandle: View {
    let finish: DoorFinish
    var height: CGFloat

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                mount
                Spacer(minLength: 0)
                mount
            }
            Capsule()
                .fill(LinearGradient(stops: finish.handleBar, startPoint: .leading, endPoint: .trailing))
                .overlay(alignment: .leading) {
                    // A thin light along the left edge.
                    Capsule().strokeBorder(finish.handleEdge, lineWidth: 0.75)
                        .mask(alignment: .leading) { Rectangle().frame(width: 3) }
                }
                .elevation(.handle(finish.handleShadow))
                .frame(width: 10)
        }
        // Mounts are 16 wide; the bar (10) keeps the handle's place on the door.
        .frame(width: 10, height: height)
    }

    private var mount: some View {
        RoundedRectangle(cornerRadius: 3, style: .continuous).fill(finish.handleMount).frame(width: 16, height: 7)
    }
}

/// The fridge's body behind its doors (round 3, P1-1): one dark block in the seam colours, 1.5 pt inside the doors'
/// outline (so it never adds a dark fringe to their antialiased edges). The seams and the doors' inner rounded corners
/// show the cabinet instead of the wall, and the iPad French doors' vertical seam runs cleanly from top to bottom.
struct FridgeCabinet: View {
    var radius: CGFloat = 40
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue

    var body: some View {
        let finish = DoorFinish((FridgeColor(rawValue: fridgeColor) ?? .mint).tones, dark: colorScheme == .dark)
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(LinearGradient(colors: [finish.gapStart, finish.gapEnd], startPoint: .top, endPoint: .bottom))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// The seam between two doors (UI polish phase 2): a dark band instead of the wall showing through. Round 3: the
/// fridges draw a FridgeCabinet behind the doors instead; kept for other callers.
struct DoorGap: View {
    var axis: Axis = .horizontal
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue

    var body: some View {
        let finish = DoorFinish((FridgeColor(rawValue: fridgeColor) ?? .mint).tones, dark: colorScheme == .dark)
        Rectangle()
            .fill(LinearGradient(colors: [finish.gapStart, finish.gapEnd],
                                 startPoint: axis == .horizontal ? .top : .leading,
                                 endPoint: axis == .horizontal ? .bottom : .trailing))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// One fridge door (home, detail page, the 說明牌 sheet). The look is DoorSurface; the initializer stays as it was.
struct FridgeDoorShape: View {
    var top: CGFloat
    var bottom: CGFloat
    var handleHeight: CGFloat = 70

    var body: some View {
        DoorSurface(top: top, bottom: bottom, handleHeight: handleHeight)
    }
}

/// The two-door fridge: freezer (Bibi's face lives here) on top, main door below, the cabinet showing in the seam.
struct Fridge<Freezer: View, Main: View>: View {
    @ViewBuilder var freezer: Freezer
    @ViewBuilder var main: Main

    /// The space between the doors.
    static var seam: CGFloat { 7 }

    var body: some View {
        VStack(spacing: Self.seam) {
            freezer
                .frame(maxWidth: .infinity)
                .background(DoorSurface(top: 40, bottom: 12, handleHeight: 64, castsGapShadow: true))
            main
                .frame(maxWidth: .infinity)
                .background(DoorSurface(top: 12, bottom: 40, handleHeight: 120))
        }
        // Round 3: the cabinet behind both doors (the seam and the doors' 12 pt inner corners show it, not the wall).
        .background { FridgeCabinet().padding(1.5) }
        .padding(.trailing, 10)
        .overlay(alignment: .topLeading) {
            Image("fridge-bow").resizable().scaledToFit().frame(width: 44).offset(x: 10, y: -12)
                .accessibilityHidden(true)
        }
    }
}

/// The editor stage's fridge door (moved out of EditView.stage, UI polish P0): the same enamel as the fridge, without a
/// handle; the crop shade while 裁切 is open, so the paper's corners stand out. Follows 冰箱顏色 like FridgeDoorShape.
struct StageDoor: View {
    var cropping = false

    var body: some View {
        DoorSurface(top: Radius.xl, bottom: Radius.xl, handleHeight: nil, cropping: cropping,
                    sideOffset: CGSize(width: 9, height: 5), strip: CGRect(x: 18, y: 60, width: 12, height: 110))
    }
}
