import SwiftUI

// The kitchen itself: the wall, the fridge doors (home, detail page) and the editor stage's door.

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

/// The editor stage's fridge door (moved out of EditView.stage, UI polish P0): a darker side panel offset behind,
/// the door face (the crop shade while 裁切 is open, so the paper's corners stand out) and a highlight strip.
/// Follows 冰箱顏色 like FridgeDoorShape.
struct StageDoor: View {
    var cropping = false
    @AppStorage(FridgeColor.storageKey) private var fridgeColor = FridgeColor.mint.rawValue

    var body: some View {
        let _ = fridgeColor  // read it, so the body depends on 冰箱顏色
        let shape = RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
        ZStack {
            shape.fill(Palette.doorLo).offset(x: 9, y: 5)
            shape.fill(cropping ? Palette.doorCrop : Palette.door)
            Capsule().fill(Palette.doorHi.opacity(0.7)).frame(width: 12, height: 110)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(.leading, 18).padding(.top, 60)
        }
    }
}
