import SwiftUI
import UIKit

// 暖暖廚房 × 冰冰 — the kitchen palette from the web prototype v0.9.0 (CSS custom properties),
// light = warm kitchen, dark = night kitchen. Every token resolves per trait collection.

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255,
                  blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }

    static func dynamic(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) -> UIColor {
        let la = alpha, da = darkAlpha ?? alpha
        return UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark, alpha: da) : UIColor(rgb: light, alpha: la)
        }
    }
}

extension Color {
    init(_ light: UInt32, _ dark: UInt32, alpha: CGFloat = 1, darkAlpha: CGFloat? = nil) {
        self.init(uiColor: .dynamic(light, dark, alpha: alpha, darkAlpha: darkAlpha))
    }

    init(_ c: RGBColor) {
        self.init(red: c.r, green: c.g, blue: c.b)
    }

    init(hex: String) {
        self.init(RGBColor(hex: hex) ?? RGBColor(r: 0.5, g: 0.5, b: 0.5))
    }
}

/// 冰箱顏色 (Settings, free). Only the fridge doors change; Bibi, the widget, share cards and the rest of the kitchen
/// stay as they are. Mint is the original look.
enum FridgeColor: String, CaseIterable, Identifiable {
    case mint, butter, peach, sky, lavender

    static let storageKey = "fridgeColor"

    static var current: FridgeColor {
        FridgeColor(rawValue: UserDefaults.standard.string(forKey: storageKey) ?? "") ?? .mint
    }

    var id: String { rawValue }

    var name: String {
        switch self {
        case .mint: String(localized: "薄荷綠")
        case .butter: String(localized: "奶油黃")
        case .peach: String(localized: "蜜桃粉")
        case .sky: String(localized: "天空藍")
        case .lavender: String(localized: "薰衣草紫")
        }
    }

    struct Tones {
        let door, hi, lo, seam, ink, muted, crop: Color
    }

    var tones: Tones { Self.table[self]! }

    private static let table: [FridgeColor: Tones] = [
        .mint: Tones(door: Color(0x8ED3C0, 0x33766F), hi: Color(0xB9E7DA, 0x4F9890), lo: Color(0x5DB4A0, 0x24585A),
                     seam: Color(0x6CC0AC, 0x2A625D), ink: Color(0x173A31, 0xFFFFFF), muted: Color(0x22564A, 0xE2F6F1),
                     crop: Color(0x4F8270, 0x22534D)),
        .butter: Tones(door: Color(0xF6DC8C, 0x8A7330), hi: Color(0xFBEBB8, 0xA8904A), lo: Color(0xE3BE5C, 0x6A5622),
                       seam: Color(0xECCB6E, 0x775F27), ink: Color(0x4A3410, 0xFFFFFF), muted: Color(0x5A4518, 0xFBF1D6),
                       crop: Color(0xB8963C, 0x5A4A1E)),
        .peach: Tones(door: Color(0xF7B9A8, 0x8E5546), hi: Color(0xFBD5CB, 0xAC7062), lo: Color(0xE8907C, 0x6C3E33),
                      seam: Color(0xEFA391, 0x7A473B), ink: Color(0x4A2018, 0xFFFFFF), muted: Color(0x5E2E22, 0xFBE5DE),
                      crop: Color(0xC06F5C, 0x5A3329)),
        .sky: Tones(door: Color(0xA9CDEB, 0x3B6690), hi: Color(0xCFE3F5, 0x5683AD), lo: Color(0x7AAEDB, 0x2B4D6E),
                    seam: Color(0x8FBCE2, 0x325879), ink: Color(0x15324D, 0xFFFFFF), muted: Color(0x1F4566, 0xDCEAF7),
                    crop: Color(0x5C8DBB, 0x24405C)),
        .lavender: Tones(door: Color(0xC7B8E8, 0x5E5090), hi: Color(0xDDD3F2, 0x7A6CAD), lo: Color(0xA592D6, 0x45396E),
                         seam: Color(0xB4A3DE, 0x4F437C), ink: Color(0x2E2350, 0xFFFFFF), muted: Color(0x3E3266, 0xECE6F9),
                         crop: Color(0x8775BE, 0x3A3060)),
    ]
}

enum Palette {
    // Kitchen wall + fridge
    static let wall = Color(0xFCEBD2, 0x1E2340)
    static let wallMotif = Color(0xF3D6AB, 0x283058)
    static let title = Color(0x4A2F24, 0xF6EFE4)
    // The fridge doors follow 冰箱顏色 in Settings (FridgeColor). A view that paints them must observe the choice
    // (`@AppStorage(FridgeColor.storageKey)`) so it redraws when it changes.
    static var door: Color { FridgeColor.current.tones.door }
    static var doorHi: Color { FridgeColor.current.tones.hi }
    static var doorLo: Color { FridgeColor.current.tones.lo }
    static var doorSeam: Color { FridgeColor.current.tones.seam }
    static var doorInk: Color { FridgeColor.current.tones.ink }
    static var doorMuted: Color { FridgeColor.current.tones.muted }
    /// The door while 裁切 is open (a darker shade, so the paper corners stand out).
    static var doorCrop: Color { FridgeColor.current.tones.crop }

    // Surfaces + text
    static let surface = Color(0xFFFBF4, 0x272C4E)
    static let surface2 = Color(0xF6E8D3, 0x323862)
    static let ink = Color(0x4A2F24, 0xF4EEE4)
    static let muted = Color(0x7A5A48, 0xC9C1D9)
    static let faint = Color(0xA08470, 0x9C95B5)
    static let line = Color(0xEBD7BB, 0x3B426E)

    // Placards / notes / bubbles stay creamy at night
    static let card = Color(0xFFF8EA, 0xEFE4CF)
    static let cardInk = Color(0x3B2A20, 0x2E2118)
    static let cardMuted = Color(0x7A5A48, 0x6B5444)
    static let cardLine = Color(0xEFDDBF, 0xD8C9AE)
    static let note = Color(0xFFE8A3, 0xE6D17E)
    static let noteInk = Color(0x4A3A10, 0x2C2711)
    static let bubble = Color(0xFFFDF8, 0xF6EFE4)
    static let bubbleInk = Color(0x4A2F24, 0x2E2118)

    // Crayons
    static let red = Color(0xE5543C, 0xFF7A62)
    static let orange = Color(0xF08A3C, 0xFF9C4A)
    static let yellow = Color(0xF8C14A, 0xFFD45A)
    static let blue = Color(0x3F6FD6, 0x8AA8FF)
    static let green = Color(0x2E9C6A, 0x4FD39A)
    static let pink = Color(0xEC7FA2, 0xFF9CC0)
    static let purple = Color(0x8E5CC7, 0xB99AF2)
    static let placardRed = Color(0xC9432D, 0xB8361F)

    // Controls
    static let primary = Color(0xC9432D, 0xF07A62)
    static let primaryInk = Color(0xFFFFFF, 0x2A0F08)
    static let primaryDeep = Color(0xA8341F, 0xC4563F)
    static let track = Color(0x2E9C86, 0x4FC3A8)
    static let teal = Color(0x227F6E, 0x4FC3A8)
    static let tealInk = Color(0x1F6E60, 0x8FE3CF)
    static let tealSoft = Color(0xD5EFE7, 0x234A48)
    /// Text and icons on every filled accent (selected chips, the selected tool knob, 對比 / 完成選取 when on, teal
    /// pills): white by day; the night-kitchen navy at night, where white on the brighter night accents would be
    /// about 2.2 : 1 (navy ≥ 7 : 1) — the same idea as `primaryInk` and the magnet letters.
    static let onAccent = Color(0xFFFFFF, 0x1E2340)
    /// Older name of `onAccent`.
    static let onTeal = onAccent
    /// Selected-state fills (UI polish 12/31): deeper / lighter versions of the crayon box (`CrayonText.crayons`), so
    /// `onAccent` on them is ≥ 4.5 : 1 in both looks (light white: teal 4.9, blue 6.1, red 5.2, gold 4.7, pink 5.4,
    /// green 4.7; dark navy: 7.1, 7.7, 6.7, 8.1, 8.4, 9.0). `color(for:)` keeps the brighter crayons for the dots.
    static let accentTeal = teal
    static let accentBlue = Color(0x2F5CC4, 0x9DB6FF)
    static let accentRed = Color(0xC63A22, 0xFF8A70)
    static let accentGold = Color(0x9A6A00, 0xE6B54A)
    static let accentPink = Color(0xB83A70, 0xFFA6C8)
    static let accentGreen = Color(0x23845A, 0x5EDCA6)
    static func accent(for kind: ArtworkKind) -> Color { kind == .flat ? accentBlue : accentRed }
    /// The "base" under raised cream controls (round knobs, secondary capsules, the counter's square keys): darker than
    /// the wall by day, and darker than the knob face at night too (it used to be `surface2`, lighter than the face — a
    /// bright rim). UI polish phase 2: the day base went from #F1E0C6 (1.26 : 1 against the face, hardly a step on the
    /// cream wall) to #E6CCA6 (1.50 : 1, about the primary button's face / base step of 1.36).
    static let surfaceBase = Color(0xE6CCA6, 0x191D36)
    /// The base under a selected (teal) knob.
    static let tealDeep = Color(0x1B6D5F, 0x2F8F7D)
    /// The marker stroke under section titles on the wall (was yellow at 55 %, olive on the night door). Round 3: a
    /// little less yellow powder (.45 → .42, night .28 → .22). On the fridge door the marker is `DoorFinish.marker`.
    static let highlighter = Color(0xF8C14A, 0xFFD45A, alpha: 0.42, darkAlpha: 0.22)
    /// The 1 pt edge of a raised cream control's face (round 3, P1-4): `line` by day; at night darker than the face
    /// (#14182E, an outline) instead of `line`'s #3B426E, which was brighter than the face's bottom and read as a
    /// pale purple rim. Used by the counter's square keys (SideButton), unselected round knobs and the second capsule
    /// (Controls.swift).
    static let controlEdge = Color(0xEBD7BB, 0x14182E)
    /// The dark 繼續 pill on the sticky note.
    static let noteAction = Color(0x2B2E4A, 0x1E2340)
    static let switchOff = Color(0xE6D6BF, 0x444A7A)
    static let warn = Color(0xB8361F, 0xFFAB8A)

    // Counter dock
    static let counter = Color(0xFFF4E4, 0x262B4E)
    static let counter2 = Color(0xF3E1C8, 0x1D2240)
    static let wood = Color(0xEDB985, 0x6E4C36)
    static let woodDeep = Color(0xC98A52, 0x4E3424)
    static let dockRaise = Color(0xFFFFFF, 0x363C6A)

    // Misc
    static let chip = Color(0x3A241A, 0x0E1022, alpha: 0.78)
    static let print = Color.white
    static let shadow = Color(0x5A3214, 0x000000, alpha: 0.16, darkAlpha: 0.4)
    static let printShadow = Color(0x3C2814, 0x000000, alpha: 0.32, darkAlpha: 0.6)
    static let mark = Color(red: 1, green: 0xD6 / 255, blue: 0x0A / 255)
    static let markEdge = Color(0x141630, 0x00000A, alpha: 0.6, darkAlpha: 0.7)

    static func color(for kind: ArtworkKind) -> Color { kind == .flat ? blue : red }

    /// Child profile colours (crayon box).
    static let avatarHexes = ["#3F6FD6", "#E5543C", "#F8C14A", "#2E9C6A", "#EC7FA2", "#8E5CC7", "#00A7C4", "#F08A3C"]

    // Back-compat names used by older views.
    static let paper = wall
    static let coral = red
}

// MARK: Finishes (UI polish phase 2, 12/31) — light and material drawn in code: gradients, hairlines, shadows.
// No images. Night values only darken or stay quieter (white text on the night doors, white text on primary).

/// Enamel fridge doors (DoorSurface in Kitchen.swift): every colour is a mix of the door's own tones (`FridgeColor.Tones`),
/// so all five fridge colours get the same light. `a⊕b t` in the comments = `a.mix(with: b, by: t)`.
struct DoorFinish {
    let sideTop, sideBottom: Color
    /// The face, top to bottom.
    let face: [Gradient.Stop]
    /// The curved-enamel sheen, left to right.
    let sheen: [Gradient.Stop]
    /// 1.5 pt along the top edge (faded out over 28 pt).
    let topHighlight: Color
    /// 1 pt inside the outline.
    let innerEdge: Color
    /// The highlight strip on the left (top colour; it fades to clear).
    let strip: Color
    let handleMount: Color
    let handleBar: [Gradient.Stop]
    let handleEdge: Color
    let handleShadow: Color
    /// The seam between two doors (top / leading → bottom / trailing) and the freezer's shadow on it.
    let gapStart, gapEnd: Color
    let gapShadow: Color
    /// The marker stroke under a title on this door (round 3, T4): a pale chalk by day (`hi⊕white .5` at 80 %, so mint
    /// no longer turns the wall's yellow olive), and only a darkening at night (black 18 %; white titles gain contrast).
    let marker: Color

    /// - Parameter cropping: the editor stage while 裁切 is open (`crop` face). It never lifts towards `hi` and gets no
    ///   white sheen, so the yellow crop corners keep their contrast (lifting the top would take them from 3.1 to about
    ///   2 : 1).
    init(_ t: FridgeColor.Tones, dark: Bool, cropping: Bool = false) {
        let face = cropping ? t.crop : t.door
        sideTop = t.lo
        sideBottom = t.lo.mix(with: .black, by: dark ? 0.25 : 0.18)
        if dark || cropping {
            // Night: white text sits on the door, so it only darkens towards the bottom; no white sheen.
            self.face = [.init(color: face, location: 0), .init(color: face, location: 0.55),
                         .init(color: face.mix(with: t.lo, by: dark ? 0.20 : 0.15), location: 1)]
            sheen = [.init(color: .clear, location: 0), .init(color: .clear, location: 0.5),
                     .init(color: .black.opacity(dark ? 0.10 : 0.04), location: 1)]
        } else {
            // Day: dark text, so the top may lift (doorInk / doorMuted only gain contrast there); the bottom darkens 15 %.
            self.face = [.init(color: face.mix(with: t.hi, by: 0.35), location: 0),
                         .init(color: face.mix(with: t.hi, by: 0.12), location: 0.18),
                         .init(color: face, location: 0.55),
                         .init(color: face.mix(with: t.lo, by: 0.15), location: 1)]
            // The right edge darkens by 2 % (the spec's 4 % took mint's doorMuted to 4.38 : 1 where text can sit; 2 %:
            // 4.52 : 1).
            sheen = [.init(color: .white.opacity(0.16), location: 0), .init(color: .white.opacity(0.05), location: 0.22),
                     .init(color: .clear, location: 0.5), .init(color: .black.opacity(0.02), location: 1)]
        }
        topHighlight = .white.opacity(dark ? 0.22 : 0.55)
        innerEdge = dark ? .black.opacity(0.25) : t.lo.opacity(0.45)
        strip = .white.opacity(dark ? 0.18 : 0.55)
        handleMount = t.lo.mix(with: .black, by: 0.10)
        handleBar = [.init(color: t.hi.mix(with: .white, by: 0.2), location: 0),
                     .init(color: t.door.mix(with: t.lo, by: 0.3), location: 0.45),
                     .init(color: t.lo.mix(with: .black, by: 0.25), location: 1)]
        handleEdge = .white.opacity(dark ? 0.15 : 0.45)
        handleShadow = dark ? .black.opacity(0.5) : t.lo.mix(with: .black, by: 0.4).opacity(0.45)
        gapStart = t.lo.mix(with: .black, by: dark ? 0.45 : 0.35)
        gapEnd = t.lo.mix(with: .black, by: dark ? 0.30 : 0.15)
        gapShadow = .black.opacity(dark ? 0.35 : 0.18)
        marker = dark ? .black.opacity(0.18) : t.hi.mix(with: .white, by: 0.5).opacity(0.80)
    }
}

/// Prints on the fridge (HungPrint, PaperLift, Tape): paper that curls a little and tape with a sheen. The paper stays
/// white at night (white paper on the navy wall is the point); its edge line is only drawn by day.
/// Round 3 (T1): the paper is pure white (the cream lower half read as a mat around the white drawing); the curl is a
/// faint neutral shade along the bottom edge only (`curl`, in the paper's margin — never over the artwork), and the
/// corner shadows sit lower and a little darker so the lifted corners read on the mint door.
enum PaperFinish {
    static let top = Color.white
    static let bottom = Color.white
    /// The curl along the bottom edge: clear → this, over the last min(5, mat) pt of the paper (behind the artwork).
    static let curl = Color.black.opacity(0.045)
    static let edge = Color(0x000000, 0x000000, alpha: 0.10, darkAlpha: 0)
    static let contact = Color(0x3C2814, 0x000000, alpha: 0.20, darkAlpha: 0.45)
    static let ambient = Color(0x3C2814, 0x000000, alpha: 0.12, darkAlpha: 0.35)
    /// The two hidden blocks behind the paper's lower corners (opaque; only their shadows show).
    static let cornerFill = Color(0x3C2814, 0x000000)
    static let cornerShadow = Color(0x3C2814, 0x000000, alpha: 0.38, darkAlpha: 0.55)
    /// The sticky note (PendingCard, round 3 P2-5): a little lighter at the top by day (`note⊕white .2`); flat at night.
    static let noteTop = Color(0xFFEDB5, 0xE6D17E)
    static let tapeGlossTop = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.45, darkAlpha: 0.25)
    static let tapeGlossBottom = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.18, darkAlpha: 0.08)
    static let tapeShadow = Color(0x3C2814, 0x000000, alpha: 0.18, darkAlpha: 0.35)
    static let magnetShadow = Color(0x000000, 0x000000, alpha: 0.22, darkAlpha: 0.45)
}

/// The counter dock (HomeView): a wooden edge, the worktop, the shutter and the two square keys.
enum CounterFinish {
    static let woodTop = Color(0xF6CFA0, 0x86603F)
    static let woodMid = Palette.wood
    static let woodBottom = Palette.woodDeep
    static let woodHighlight = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.55, darkAlpha: 0.15)
    static let woodGrain = Color(0xC98A52, 0x000000, alpha: 0.18)
    /// Under the wooden edge, over the worktop: the edge's lip.
    static let lipShadow = Color(0x000000, 0x000000, alpha: 0.10, darkAlpha: 0.25)
    static let topTop = Color(0xFFF6EA, 0x2A2F55)
    static let topBottom = Color(0xF8E9D3, 0x21264A)
    static let shutterRimTop = Color(0xFFFFFF, 0x3E4576)
    /// The shutter's rim keeps the old cream base colour (#F1E0C6), not the darker `surfaceBase`.
    static let shutterRimBottom = Color(0xF1E0C6, 0x252A4D)
    static let shutterRimEdge = Color(0xE6D3B6, 0x000000, alpha: 1, darkAlpha: 0.3)
    static let shutterGroove = Color(0xEBDCC5, 0x1A1E38)
    static let shutterEmboss = Color(0xA8341F, 0xFFFFFF, alpha: 0.6, darkAlpha: 0.25)
    /// The soft specular highlight on the red button's upper half (round 3, T2: an elliptical gradient with no edge,
    /// was a hard-edged ellipse; night .22, under half like every highlight at night).
    static let shutterSpecular = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.55, darkAlpha: 0.22)
    /// Light bouncing back along the red button's lower rim (`primary⊕white .4`): a glazed-porcelain edge.
    static let shutterBounce = Color(0xDF8E81, 0xF6AFA1, alpha: 0.55, darkAlpha: 0.25)
    /// A 1 pt light along the inside of the rim's upper half.
    static let shutterRimLight = Color(0xFFFFFF, 0xFFFFFF, alpha: 0.9, darkAlpha: 0.12)
    /// The counter's front edge casting onto the fridge just above it (round 3, P1-9): clear → this over 10 pt.
    static let castShadow = Color(0x000000, 0x000000, alpha: 0.08, darkAlpha: 0.22)
    static let keyTop = Color(0xFFFFFF, 0x3E4576)
    static let keyBottom = Color(0xFBF3E7, 0x323866)
    /// Where the cat and the crayon cup touch the worktop.
    static let contact = Color(0x000000, 0x000000, alpha: 0.12, darkAlpha: 0.30)
}

/// Light on the wall (Wallpaper): brighter at the top, a window glow at the top left (Bibi and the title), slightly
/// warmer and darker towards the counter, and the motif fading out behind the title and navigation bar.
enum WallLight {
    static let topWash = Color(0xFFFFFF, 0x2A3160, alpha: 0.35, darkAlpha: 0.6)
    static let bottomTint = Color(0xE9CFA6, 0x000000, alpha: 0.18, darkAlpha: 0.15)
    static let window = Color(0xFFFFFF, 0x3A4380, alpha: 0.45, darkAlpha: 0.35)
    /// Window centre (unit point) and radius (× the long edge).
    static let windowCenter = UnitPoint(x: 0.15, y: 0)
    static let windowRadius: CGFloat = 0.55
    /// The motif is drawn at this opacity at the very top and reaches full strength at `motifFullAt` of the height.
    static let motifTopOpacity: Double = 0.35
    static let motifFullAt: CGFloat = 0.35
}

// MARK: Fonts — Huninn (display) + Chiron GoRound TC (body), both bundled under the OFL.

enum FMFont {
    /// Japanese (1.5): the bundled fonts are Traditional Chinese subsets with no kana and Taiwan-style centred
    /// punctuation, so a Japanese line would mix two families and show Chinese glyph forms. Japanese uses the system's
    /// rounded Hiragino Maru Gothic (one weight, W4) and Hiragino Sans W6 for bold. A name the system doesn't have
    /// falls back to the system font (SwiftUI `.custom`, and the `UIFont(name:) ?? …` call sites).
    static var display: String { AppLanguage.isJapanese ? "HiraMaruProN-W4" : "Huninn-Regular" }
    static var regular: String { AppLanguage.isJapanese ? "HiraMaruProN-W4" : "ChironGoRoundTC-Regular" }
    static var bold: String { AppLanguage.isJapanese ? "HiraginoSans-W6" : "ChironGoRoundTC-Bold" }

    /// Extra space between wrapped lines, set once at the root (environment `lineSpacing`; a view's own wins).
    /// Hiragino's line height on iOS is only its em box (its glyphs even reach past it), about 15 % tighter than the
    /// bundled fonts' 1.12–1.18 em, so wrapped Japanese lines would nearly touch. Single lines are unaffected, so
    /// fixed-height pills and the magnet letters keep their size. Chinese and English: 0, exactly as before.
    static var wrappedLineSpacing: CGFloat { AppLanguage.isJapanese ? 4 : 0 }
}

extension Font {
    /// Huninn — headlines, placard titles, crayon headers.
    static func fmDisplay(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> Font {
        .custom(FMFont.display, size: size, relativeTo: style)
    }

    /// Chiron GoRound TC — everything else.
    static func fm(_ size: CGFloat, bold: Bool = false, relativeTo style: Font.TextStyle = .body) -> Font {
        .custom(bold ? FMFont.bold : FMFont.regular, size: size, relativeTo: style)
    }

    // MARK: Type scale (UI polish 12/31) — screens use these, not sizes. Each scales with its own Dynamic Type style.
    // Exceptions that keep their own sizes: the magnet letters (MagnetWordmark, the iPad name magnets), CrayonText,
    // the share card, and the iPad home's bigger headers / bubble.

    // Huninn (one weight)
    /// The crayon lettering in the celebration banner.
    static var fmLargeTitle: Font { .fmDisplay(30, relativeTo: .largeTitle) }
    /// Big sheet headers (付費頁, iCloud 同步, 家庭美術館, Settings › 關於, the onboarding bubble).
    static var fmHero: Font { .fmDisplay(26, relativeTo: .title) }
    /// Section titles (CrayonHeader), empty-state titles.
    static var fmTitle: Font { .fmDisplay(22, relativeTo: .title2) }
    /// Panel titles, the full placard title.
    static var fmTitle3: Font { .fmDisplay(20, relativeTo: .title3) }
    /// Small-tile section titles, sample tiles, the empty-fridge headline.
    static var fmHeadlineD: Font { .fmDisplay(18, relativeTo: .headline) }
    /// Artwork tile titles, the compact placard title.
    static var fmCardTitle: Font { .fmDisplay(16, relativeTo: .headline) }
    /// The child's words on 作品頁's card.
    static var fmQuote: Font { .fmDisplay(15, relativeTo: .subheadline) }

    // Chiron GoRound (regular / bold)
    /// The onboarding pages' message.
    static var fmLead: Font { .fm(19, relativeTo: .body) }
    /// Main buttons, 完成, navigation titles.
    static func fmBody(_ bold: Bool = false) -> Font { .fm(17, bold: bold, relativeTo: .body) }
    /// Card titles, Bibi's bubble, list rows.
    static func fmCallout(_ bold: Bool = false) -> Font { .fm(16, bold: bold, relativeTo: .callout) }
    /// Small pills, stage chips, the full placard's lines, segmented controls.
    static func fmSubhead(_ bold: Bool = false) -> Font { .fm(15, bold: bold, relativeTo: .subheadline) }
    /// The hint line, card secondary text, filter chips.
    static func fmFootnote(_ bold: Bool = false) -> Font { .fm(14, bold: bold, relativeTo: .footnote) }
    /// Tile secondary text, tool names, the compact placard's lines.
    static func fmCaption(_ bold: Bool = false) -> Font { .fm(13, bold: bold, relativeTo: .caption) }
    /// Counts, number badges.
    static func fmCaption2(_ bold: Bool = false) -> Font { .fm(12, bold: bold, relativeTo: .caption2) }
    /// The price on the paywall.
    static var fmFigure: Font { .fm(26, bold: true, relativeTo: .title) }
}

extension FMFont {
    /// Wrapped two-line text (the hint line, card secondary text): 2 pt between lines; Japanese keeps its 4
    /// (`wrappedLineSpacing`), never both.
    static var relaxedLineSpacing: CGFloat { AppLanguage.isJapanese ? wrappedLineSpacing : 2 }
}

// MARK: Corner radii, borders, spacing, elevation (UI polish 12/31)

/// Corner radii. Buttons, chips and pills are `Capsule()`; the fridge doors (40 / 12) and the magnet letters (9) keep
/// their own shapes. Always `style: .continuous`.
enum Radius {
    /// Value badges, small thumbnail frames.
    static let xs: CGFloat = 8
    /// Thumbnails, text fields, the small placards on the fridge.
    static let s: CGFloat = 12
    /// Every card; the Photos / museum square buttons.
    static let m: CGFloat = 16
    /// Floating panels: the editor's PanelCard, the toast banner.
    static let l: CGFloat = 24
    /// The editor stage, the detail page's door, sheets.
    static let xl: CGFloat = 32
}

/// Stroke widths.
enum Border {
    /// Every card (paper: `cardLine`, otherwise `line`), unselected chips, the settings button.
    static let hairline: CGFloat = 1
    /// Outlined buttons (保持畫作, 不要這張, 之後再說, 對比 when off), in the button's text colour.
    static let outline: CGFloat = 1.5
    /// The ring around a selected avatar / background swatch (`teal`).
    static let selection: CGFloat = 2.5
    /// Suggested (automatic) tags: 1 pt, dashed.
    static let dash: [CGFloat] = [4, 3]
}

/// Spacing: multiples of 4 only.
enum Space {
    static let xxs: CGFloat = 4
    static let xs: CGFloat = 8
    static let s: CGFloat = 12
    static let m: CGFloat = 16
    static let l: CGFloat = 20
    static let xl: CGFloat = 24
    static let xxl: CGFloat = 32
    static let xxxl: CGFloat = 40
    static let huge: CGFloat = 48
    /// Card padding (16 × 14) and the compact version (12 × 10).
    static let card = EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16)
    static let cardCompact = EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12)
}

/// Shadows: a close, faint contact shadow (holds the edge) + a soft ambient one. Every `.shadow(…)` in the UI goes
/// through `.elevation(_:)` — this section is the only place that draws one (exceptions: the share card's own drawing;
/// `ShadowRuleTests` checks it). At night shadows hardly show, so the layers are told apart by their 1 pt borders.
enum Elevation {
    /// Selected chips, number / star / count badges.
    case raised
    /// Cards, Bibi's bubble, the Photos / museum buttons, the editor panel.
    case card
    /// The toast banner, the crop loupe.
    case floating
    /// Prints: on the editor stage (PrintShadow), the sticky note, 找重複作品, onboarding (the fridge's hung prints
    /// use `paperLift`).
    case print
    /// Small thumbnails (小圖, the sticky note's photo): one layer, since a page can hold hundreds.
    case printSmall
    /// Controls drawn over the artwork itself (the compare line and knob, crop corners): a dark edge in both looks,
    /// so they read on white paper and on dark photos alike.
    case overImage

    // Phase 2 (12/31): the depth of a material drawn in code. Colours come from the finish tokens (PaperFinish,
    // DoorFinish, CounterFinish) or the caller.
    /// Raised buttons (main / second capsules, round knobs): a contact shadow under the base + a soft ambient one.
    /// Base and face go in one `compositingGroup()` first, so the label casts none.
    case control
    /// Paper hung on the fridge (HungPrint → PaperLift): close contact + soft ambient. The corners use `paperCorner`.
    case paperLift
    /// The hidden blocks behind a hung print's lower corners: only their shadows show, past the paper's corners.
    case paperCorner
    /// Washi tape lying flat on the paper: close and tight.
    case tape
    /// A magnet standing off the paper.
    case magnet
    /// A fridge handle's short shadow on its door (`DoorFinish.handleShadow`, follows 冰箱顏色).
    case handle(Color)
    /// The freezer door's edge over the seam below it (`DoorFinish.gapShadow`).
    case seam(Color)
    /// A 1 pt letterpress under a glyph (the main capsule's text, the shutter's camera), in the caller's colour.
    case emboss(Color)
}

struct ElevationModifier: ViewModifier {
    let level: Elevation

    private static let warm = (light: UInt32(0x5A3214), dark: UInt32(0x000000))
    private static let paper = (light: UInt32(0x3C2814), dark: UInt32(0x000000))

    private static func tone(_ c: (light: UInt32, dark: UInt32), _ alpha: CGFloat, _ darkAlpha: CGFloat) -> Color {
        Color(c.light, c.dark, alpha: alpha, darkAlpha: darkAlpha)
    }

    @ViewBuilder
    func body(content: Content) -> some View {
        switch level {
        case .raised:
            content.shadow(color: Self.tone(Self.warm, 0.10, 0.30), radius: 2, y: 1)
        case .card:
            content
                .shadow(color: Self.tone(Self.warm, 0.08, 0.25), radius: 1, y: 1)
                .shadow(color: Self.tone(Self.warm, 0.10, 0.35), radius: 8, y: 4)
        case .floating:
            content
                .shadow(color: Self.tone(Self.warm, 0.06, 0), radius: 1, y: 1)
                .shadow(color: Self.tone(Self.warm, 0.14, 0.50), radius: 20, y: 10)
        case .print:
            content
                .shadow(color: Self.tone(Self.paper, 0.22, 0.45), radius: 1.5, y: 1)
                .shadow(color: Self.tone(Self.paper, 0.18, 0.35), radius: 10, y: 6)
        case .printSmall:
            content.shadow(color: Self.tone(Self.paper, 0.18, 0.40), radius: 1.5, y: 1)
        case .overImage:
            content.shadow(color: Color.black.opacity(0.32), radius: 3, y: 1)
        case .control:
            content
                .shadow(color: Self.tone(Self.warm, 0.20, 0.45), radius: 1, y: 1.5)
                .shadow(color: Self.tone(Self.warm, 0.10, 0.30), radius: 6, y: 4)
        case .paperLift:
            content
                .shadow(color: PaperFinish.contact, radius: 1, y: 0.5)
                .shadow(color: PaperFinish.ambient, radius: 12, y: 9)
        case .paperCorner:
            // Round 3: centred about 3 pt below the paper's bottom edge (was 1 pt above it), so about twice as much
            // shows past the corners.
            content.shadow(color: PaperFinish.cornerShadow, radius: 6, y: 10)
        case .tape:
            content.shadow(color: PaperFinish.tapeShadow, radius: 0.8, y: 0.8)
        case .magnet:
            content.shadow(color: PaperFinish.magnetShadow, radius: 2.5, x: 1, y: 3)
        case .handle(let color):
            content.shadow(color: color, radius: 2, x: 2, y: 2)
        case .seam(let color):
            content.shadow(color: color, radius: 1.5, y: 1.5)
        case .emboss(let color):
            content.shadow(color: color, radius: 0, y: 1)
        }
    }
}

extension Elevation {
    /// The inner shadow of a groove (the 畫作／勞作 track, value badges), under its top edge.
    private static let grooveShadow = Color(0x5A3214, 0x000000, alpha: 0.12, darkAlpha: 0.40)

    /// A groove's fill: `fill` with a soft inner shadow under its top edge (phase 2, V5).
    static func groove(_ fill: Color, radius: CGFloat, y: CGFloat) -> some ShapeStyle {
        fill.shadow(.inner(color: grooveShadow, radius: radius, y: y))
    }
}

/// What casts a card's shadow: its shape alone, behind the card (UI round 4). With the shadow on the whole card, every
/// word and box on it cast one too — a faint smudge under each line of text.
private struct CardShadow: View {
    var shape: RoundedRectangle
    var fill: Color
    /// Paper stays in the light look at night; its shadow follows the real one.
    var paper: Bool
    var level: Elevation
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        shape.fill(fill)
            .environment(\.colorScheme, paper ? .light : scheme)
            .elevation(level)
    }
}

extension View {
    /// The shadow for this layer (see `Elevation`). Put it outside any `.environment(\.colorScheme, .light)`, so a cream
    /// card still casts a night shadow at night.
    func elevation(_ level: Elevation) -> some View {
        modifier(ElevationModifier(level: level))
    }

    /// A cream paper card (說明牌, 拍照小技巧, 備份提醒, 看範例, notices): `card` fill, 1 pt `cardLine`, the `card`
    /// shadow. The paper and its text stay in the light look at night; the shadow follows the real look.
    /// Tape or magnets go on after this, so the card's shadow doesn't fall from them.
    func paperCard(radius: CGFloat = Radius.m, elevation level: Elevation = .card) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(shape.fill(Palette.card))
            .overlay(shape.strokeBorder(Palette.cardLine, lineWidth: Border.hairline))
            .environment(\.colorScheme, .light)
            .background { CardShadow(shape: shape, fill: Palette.card, paper: true, level: level) }
    }

    /// A card on the wall or under the editor stage (自動判斷, 這張好像收過了, 孩子說, 在最近刪除裡): `surface` fill,
    /// 1 pt `line`, the `raised` shadow.
    func surfaceCard(radius: CGFloat = Radius.m, elevation level: Elevation = .raised) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return self
            .background(shape.fill(Palette.surface))
            .overlay(shape.strokeBorder(Palette.line, lineWidth: Border.hairline))
            .background { CardShadow(shape: shape, fill: Palette.surface, paper: false, level: level) }
    }

    /// A navigation title in the kitchen font. iOS 26+'s glass bar ignores `UINavigationBarAppearance`'s title font
    /// (iOS 18 honours it), so the title is also drawn as the principal item; `navigationTitle` stays for the back
    /// button, VoiceOver and the app switcher. Not for screens whose principal slot holds something else (the editor).
    func fmNavigationTitle(_ title: Text) -> some View {
        self
            .navigationTitle(title)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    NavigationTitleText(title: title)
                }
            }
    }
}

extension View {
    /// The back chevron in `Palette.ink`. iOS 26+'s glass navigation bar ignores the bar's (and SwiftUI's) tint for the
    /// back chevron and draws it black / white; only a bar button item's own tint is honoured. So a screen that pushes
    /// another sets a tinted `backBarButtonItem` — the item the next screen shows as its back button (RootView puts this
    /// on the home and on every destination). iOS 18 keeps the bar tint (already `ink`) and is left alone.
    /// Round 4: the screen's title goes with it, so the long-press menu on the back button lists the pages by name (it was
    /// blank) and VoiceOver says where it goes; `backButtonDisplayMode = .minimal` keeps the title off the bar.
    func inkBackButton() -> some View {
        background(BackButtonTint().frame(width: 0, height: 0).accessibilityHidden(true))
    }
}

/// Sets how the next screen shows the way back to this one: a chevron in `ink`, and this screen's title for the
/// long-press menu and VoiceOver.
struct BackButtonTint: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context: Context) { controller.apply() }

    final class Controller: UIViewController {
        private static let tag = 0x1_4C4B   // marks our item, so it is made once
        private static let ink = UIColor.dynamic(0x4A2F24, 0xF4EEE4)

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            apply()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            apply()
        }

        /// The next page is about to cover this one: by now the title is there, and it may have changed since (a renamed
        /// artwork).
        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            apply()
        }

        func apply() {
            guard #available(iOS 26, *) else { return }
            // The screen = the ancestor the navigation controller holds.
            var screen = parent
            while let s = screen, !(s.parent is UINavigationController) { screen = s.parent }
            guard let screen else { return }
            let item = screen.navigationItem
            let back: UIBarButtonItem
            if let ours = item.backBarButtonItem, ours.tag == Self.tag {
                back = ours
            } else {
                // The item itself has no title: `.minimal` hides the page's title but not an item's own (iPad drew
                // 「冰箱美術館」 beside the chevron).
                back = UIBarButtonItem()
                back.tintColor = Self.ink
                back.tag = Self.tag
                item.backBarButtonItem = back
            }
            let title = Self.title(item.title ?? screen.title)
            if item.backButtonTitle != title { item.backButtonTitle = title }
            if back.accessibilityLabel != title { back.accessibilityLabel = title }
            if item.backButtonDisplayMode != .minimal { item.backButtonDisplayMode = .minimal }
        }

        /// The page's name in the back menu: its title, or the app's name for the home (it has no title of its own).
        static func title(_ own: String?) -> String {
            let own = own?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return own.isEmpty ? String(localized: "冰箱美術館") : own
        }
    }
}

/// The principal-slot title (`fmNavigationTitle`).
struct NavigationTitleText: View {
    let title: Text

    var body: some View {
        title
            .font(.fmBody(true))
            .foregroundStyle(Palette.title)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: Numbers that must not break off their words (UI polish 12/31)

enum CJKType {
    private static let nbsp: Character = "\u{00A0}"
    private static let wordJoiner: Character = "\u{2060}"

    /// 「收 1 張」「清掉 3 個」「あと3枚」: the number never ends up on another line than the words around it. The spaces
    /// next to a number become no-break spaces (U+00A0); a number touching a letter gets a word joiner (U+2060, no
    /// width) on that side. Chinese and Japanese only — English and everything else comes back unchanged.
    /// The bundled fonts have neither character; iOS falls back to the system font for them (same width as a space /
    /// none), and VoiceOver reads the text the same.
    ///
    /// - Parameter leading: false (round 3, Bibi's bubble): the number is not tied to the word before it, so a line
    ///   may break there; instead it keeps its measure word and the short word after that (up to the next punctuation
    ///   or space, at most `trailingRun` letters) — 「今天還能再收／1 張畫作喔！」 rather than 「…收 1 張／畫作喔！」.
    static func bindNumbers(_ s: String, leading: Bool = true, cjk: Bool = AppLanguage.isCJK) -> String {
        guard cjk, s.contains(where: Self.isDigit) else { return s }
        let chars = Array(s)
        var out: [Character] = []
        out.reserveCapacity(chars.count + 8)
        var i = 0
        while i < chars.count {
            guard Self.isDigit(chars[i]) else {
                out.append(chars[i])
                i += 1
                continue
            }
            var j = i
            while j < chars.count, Self.isDigit(chars[j]) { j += 1 }
            // Left side: the character before the number is already in `out`.
            if leading, let left = out.last {
                if left == " " {
                    out[out.count - 1] = nbsp
                } else if !Self.isBreakNeutral(left) {
                    out.append(wordJoiner)
                }
            }
            out.append(contentsOf: chars[i..<j])
            // Right side.
            if j < chars.count {
                let right = chars[j]
                if right == " " {
                    out.append(nbsp)
                    j += 1
                } else if !Self.isBreakNeutral(right) {
                    out.append(wordJoiner)
                }
            }
            if !leading { j = Self.joinTrailingRun(chars, from: j, into: &out) }
            i = j
        }
        return String(out)
    }

    /// `bindNumbers(leading: false)`: the letters right after the number's binder (measure word + the rest of the word,
    /// up to punctuation or a space) joined with word joiners when there are 2…`trailingRun` of them. Returns the
    /// index after what it wrote (unchanged when it wrote nothing).
    private static func joinTrailingRun(_ chars: [Character], from start: Int, into out: inout [Character]) -> Int {
        var k = start
        // The binder bindNumbers left in place (a no-break space / joiner already there on a second pass).
        if k < chars.count, chars[k] == nbsp || chars[k] == wordJoiner {
            out.append(chars[k])
            k += 1
        }
        var run: [Character] = []
        var e = k
        while e < chars.count, run.count <= trailingRun {
            let c = chars[e]
            if c == wordJoiner { e += 1; continue }
            guard c.isLetter else { break }
            run.append(c)
            e += 1
        }
        guard run.count >= 2, run.count <= trailingRun else { return k }
        for (n, c) in run.enumerated() {
            if n > 0 { out.append(wordJoiner) }
            out.append(c)
        }
        return e
    }

    /// The longest word `bindNumbers(leading: false)` keeps with a number (「張畫作喔」 is 4).
    static let trailingRun = 6

    /// A short name in 「」 / 『』 (a button: 「收進這次」「恢復購買」) never breaks across two lines: word joiners go
    /// between the quote marks and each character inside when there are at most `quotedLimit` of them (longer quotes
    /// may wrap as usual). Chinese and Japanese only; idempotent; VoiceOver reads it the same (joiners have no width
    /// or sound; the bundled fonts fall back to the system font for them).
    static func bindQuoted(_ s: String, cjk: Bool = AppLanguage.isCJK) -> String {
        guard cjk, s.contains(where: { quotePairs[$0] != nil }) else { return s }
        let chars = Array(s)
        var out: [Character] = []
        out.reserveCapacity(chars.count + 16)
        var i = 0
        while i < chars.count {
            let c = chars[i]
            guard let close = quotePairs[c],
                  let end = chars[(i + 1)...].firstIndex(where: { $0 == close || quotePairs[$0] != nil }),
                  chars[end] == close else {
                out.append(c)
                i += 1
                continue
            }
            let inner = chars[(i + 1)..<end].filter { $0 != wordJoiner }
            guard !inner.isEmpty, inner.count <= quotedLimit else {
                out.append(c)
                i += 1
                continue
            }
            out.append(c)
            for ch in inner {
                out.append(wordJoiner)
                out.append(ch)
            }
            out.append(wordJoiner)
            out.append(close)
            i = end + 1
        }
        return String(out)
    }

    /// The longest quoted name `bindQuoted` keeps on one line.
    static let quotedLimit = 8

    /// 「 → 」, 『 → 』 (escaped, so the string scanner doesn't take them for UI text).
    private static let quotePairs: [Character: Character] = ["\u{300C}": "\u{300D}", "\u{300E}": "\u{300F}"]

    /// A two-clause Chinese / Japanese line that doesn't fit on one line breaks after its first clause (「冰箱還空空的，」
    /// / 「拍第一張作品掛上來吧」) instead of leaving one character alone on the second line. Use as the fallback of a
    /// `ViewThatFits` whose first choice is the one-line text. English and text without a clause mark: unchanged.
    static func breakAfterFirstClause(_ s: String, cjk: Bool = AppLanguage.isCJK) -> String {
        guard cjk, let i = s.firstIndex(where: { clauseMarks.contains($0) }), s.index(after: i) < s.endIndex else { return s }
        var out = s
        out.insert("\n", at: out.index(after: i))
        return out
    }

    /// Full-width ， 。 、 ； ： (escaped, so the string scanner doesn't take them for UI text).
    private static let clauseMarks: Set<Character> = ["\u{FF0C}", "\u{3002}", "\u{3001}", "\u{FF1B}", "\u{FF1A}"]

    // MARK: Round 4: Chinese lines end where a reader pauses
    // Chinese only (Japanese and English come back unchanged): with the punctuation on its full em again
    // (tools/subset_fonts.py), a few lines got a little too long and left one character alone on the last line.

    /// ， 。 ； ： ！ ？: a Chinese line may end here. Not 、 (it only separates the items of a list).
    private static let pauses: Set<Character> = ["\u{FF0C}", "\u{3002}", "\u{FF1B}", "\u{FF1A}", "\u{FF01}", "\u{FF1F}"]
    /// 。 ； ！ ？: the pauses that end a sentence.
    private static let sentenceEnds: Set<Character> = ["\u{3002}", "\u{FF1B}", "\u{FF01}", "\u{FF1F}"]
    /// 」 』 ）: they stay with the pause before them.
    private static let closers: Set<Character> = ["\u{300D}", "\u{300F}", "\u{FF09}"]

    /// The ways to break a Chinese text between its clauses, as texts with line breaks in them, best first: the fewest
    /// lines, then the most even ones (the shortest longest line), then breaks that end a sentence. Use them in a
    /// `ViewThatFits` after the one-line text, so the first one whose lines all fit is drawn (ClauseText).
    /// A way that leaves a very short line above a long one (「加入後，」 on its own) is left out: wrapping reads better.
    /// Empty when there is no pause inside the text, and for a paragraph (more than three: it wraps as usual).
    /// - Parameter maxLines: only ways with at most this many lines.
    static func clauseBreaks(_ s: String, maxLines: Int = 4, chinese: Bool = AppLanguage.isChinese) -> [String] {
        guard chinese else { return [] }
        let chars = Array(s)
        // The index of the last character of every line that could end inside the text.
        var cuts: [Int] = []
        var i = 0
        while i < chars.count {
            if pauses.contains(chars[i]) {
                while i + 1 < chars.count, pauses.contains(chars[i + 1]) || closers.contains(chars[i + 1]) { i += 1 }
                if i + 1 < chars.count { cuts.append(i) }
            }
            i += 1
        }
        guard !cuts.isEmpty, cuts.count <= 3 else { return [] }

        var ways: [(lines: Int, longest: Double, sentences: Int, order: Int, text: String)] = []
        for mask in 1..<(1 << cuts.count) {
            let used = cuts.indices.filter { mask & (1 << $0) != 0 }.map { cuts[$0] }
            guard used.count < maxLines else { continue }
            var lines: [String] = []
            var start = 0
            for cut in used {
                lines.append(String(chars[start...cut]))
                start = cut + 1
            }
            lines.append(String(chars[start...]))
            let sentences = used.filter { cut in
                let mark = chars[...cut].last { !closers.contains($0) }
                return mark.map { sentenceEnds.contains($0) } ?? false
            }.count
            let widths = lines.map { ems($0) }
            let longest = widths.max() ?? 0
            guard widths.dropLast().allSatisfy({ $0 >= longest / 4 }) else { continue }
            ways.append((lines.count, longest, sentences, mask, lines.joined(separator: "\n")))
        }
        return ways.sorted { a, b in
            (a.lines, a.longest, -a.sentences, a.order) < (b.lines, b.longest, -b.sentences, b.order)
        }.map(\.text)
    }

    /// About how wide a line is, in ems: enough to compare the lines of one text in any of the bundled fonts.
    private static func ems(_ line: String) -> Double {
        line.reduce(0) { sum, c in
            if c == wordJoiner { return sum }
            if c == " " || c == nbsp { return sum + 0.27 }
            return sum + (c.isASCII ? 0.56 : 1)
        }
    }

    /// A Chinese text that wraps anywhere in its clauses (none of `clauseBreaks` fits): numbers stay with their words,
    /// short quoted names, Latin names (「App Store」) and `words` stay whole, and the last line never holds one or two
    /// characters (`keepTail`). VoiceOver should get the text as written.
    static func wrapping(_ s: String, chinese: Bool = AppLanguage.isChinese) -> String {
        guard chinese else { return s }
        return keepTail(bindPhrases(bindLatin(bindQuoted(bindNumbers(s, cjk: true), cjk: true)), words), chinese: true)
    }

    /// The words our longer texts are made of: a wrapped line never ends inside one (Chinese has no spaces, so iOS
    /// breaks between any two characters: 「家庭美／術館」). Not a dictionary — add a word when a screen shows it split.
    private static let words = [
        "美術館", "冰箱", "作品", "照片", "手機", "相簿", "勞作", "畫作", "孩子", "小朋友", "家人", "家庭", "完整版",  // nl10n
        "帳號", "網路", "同步", "裝置", "空間", "設定", "背景", "桌面", "紙張", "開發者", "資料", "學期", "年齡", "標籤",  // nl10n
        "日期", "打開", "重新", "連上", "繼續", "復原", "刪除", "刪掉", "複製", "邀請", "登入", "聯絡", "處理", "上傳",  // nl10n
        "去背", "#紅色", "乾淨",  // nl10n
        "看到", "自動", "已經", "可以", "不同", "原本", "為了", "購買", "保留", "分享", "生效", "帳戶", "語言", "任何",  // nl10n
    ]

    /// The last `tail` characters (and the punctuation after them) stay on one line — the whole last clause when it is
    /// at most `tailClause` long — so 「…就會掛在這／裡。」 can't happen; it breaks as 「…就會／掛在這裡。」.
    static func keepTail(_ s: String, chinese: Bool = AppLanguage.isChinese) -> String {
        guard chinese else { return s }
        let chars = Array(s)
        guard let last = chars.lastIndex(where: { !isMark($0) && $0 != wordJoiner }) else { return s }
        // The letters of the last clause, from its end (joiners already there don't count).
        var letters: [Int] = []
        var i = last
        while i >= 0, letters.count <= tailClause {
            if isHan(chars[i]) { letters.append(i) } else if chars[i] != wordJoiner { break }
            i -= 1
        }
        let kept = letters.count <= tailClause ? letters.count : tail
        guard kept > 1 else { return s }
        let first = letters[kept - 1]
        var out = String(chars[..<first])
        for k in first...last {
            if k > first, chars[k] != wordJoiner, chars[k - 1] != wordJoiner { out.append(wordJoiner) }
            out.append(chars[k])
        }
        return out + String(chars[(last + 1)...])
    }

    static let tail = 4
    static let tailClause = 6

    /// A Latin name of several words (「App Store」) stays on one line: the spaces inside it become no-break spaces.
    private static func bindLatin(_ s: String) -> String {
        var chars = Array(s)
        for i in chars.indices.dropFirst().dropLast() where chars[i] == " " {
            if chars[i - 1].isASCII, chars[i - 1].isLetter, chars[i + 1].isASCII, chars[i + 1].isLetter { chars[i] = nbsp }
        }
        return String(chars)
    }

    /// Each of `phrases` found in `s` stays on one line: word joiners between its characters, a space in it becomes a
    /// no-break space. For the short lines whose good breaks no punctuation shows (Bibi's bubble: StoreBridge).
    static func bindPhrases(_ s: String, _ phrases: [String]) -> String {
        phrases.reduce(s) { out, phrase in
            guard out.contains(phrase) else { return out }   // most of the list, every time a text is laid out
            var bound = ""
            for c in phrase {
                if c == " " {
                    bound.append(nbsp)
                } else {
                    if let p = bound.last, p != nbsp { bound.append(wordJoiner) }
                    bound.append(c)
                }
            }
            return out.replacingOccurrences(of: phrase, with: bound)
        }
    }

    /// A Chinese character (any letter that isn't ASCII).
    private static func isHan(_ c: Character) -> Bool { c.isLetter && !c.isASCII }

    /// Punctuation that ends a line with the word before it: the pauses, 、, … , ～ and the closing quotes.
    private static func isMark(_ c: Character) -> Bool {
        pauses.contains(c) || closers.contains(c) || c == "\u{3001}" || c == "\u{2026}" || c == "\u{FF5E}"
    }

    private static func isDigit(_ c: Character) -> Bool { c.isASCII && c.isNumber }

    /// Whitespace (a line may break there anyway) or a binder already.
    private static func isBreakNeutral(_ c: Character) -> Bool {
        c == nbsp || c == wordJoiner || c.isWhitespace
    }
}

enum Metrics {
    static let gutter: CGFloat = 16
    /// iPad (1.4.0): the home fridge and other single-column pages stop growing here and sit centered on the wall.
    static let readableWidth: CGFloat = 760
    static let doorRadius: CGFloat = 34
}

/// Centered aspect-fit rect of an image inside a box.
func fitRect(_ image: CGSize, in box: CGSize) -> CGRect {
    guard image.width > 0, image.height > 0, box.width > 0, box.height > 0 else { return .zero }
    let s = min(box.width / image.width, box.height / image.height)
    let w = image.width * s, h = image.height * s
    return CGRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h)
}

/// Stable small pseudo-random number in -1...1 from an id (so prints hang slightly crooked, but always the same way).
func wobble(_ id: UUID, salt: Int = 0) -> Double {
    var h: UInt64 = 1469598103934665603
    for b in withUnsafeBytes(of: id.uuid, Array.init) + [UInt8(truncatingIfNeeded: salt)] {
        h = (h ^ UInt64(b)) &* 1099511628211
    }
    return Double(h % 2001) / 1000 - 1
}
