import SwiftUI
import UIKit

// 1.6 冰冰動畫 — the views. When a move may play, which one and how long it lasts: UI/BibiMotion.swift (tested).
// Everything here only moves, scales, turns or fades Bibi (or draws over it): the layout never changes, nothing takes
// taps, and with Reduce Motion or in screenshot runs (DemoMode) these views show exactly the still picture of 1.5.

// MARK: Hint line

/// The hint line's Bibi (bibi-mini): a small bounce when the line appears or its main message changes, a happy hop
/// when the capture is ready, and a small breath (3 % taller) now and then — at most three after each new message,
/// and only while `breathes` (no tool, 比較 or part picking open).
struct BibiHintFigure: View {
    var state: BibiMotion.HintState
    var breathes = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cue = 0
    @State private var move: BibiMotion.HintMove = .bounce
    @State private var breathing = false

    /// The breathing restarts (up to three breaths again) when the main message changes, and stops when not allowed.
    private struct BreathKey: Equatable {
        var on: Bool
        var message: String
    }

    private struct Frame {
        var lift: Double = 0
        var scaleX: Double = 1
        var scaleY: Double = 1
    }

    private var moves: Bool { BibiMotion.isAllowed(reduceMotion: reduceMotion) }

    var body: some View {
        let hop = move == .hop
        // Up (stretched), down, a small rebound (squashed on landing for the hop), settle: 2 + 1.5 + 1 + 1 steps.
        let step: Double = BibiMotion.Timing.hint / 5.5
        let steps: [Double] = [step * 2, step * 1.5, step, step]
        let lift: [Double] = hop ? [-9, 0, -2, 0] : [-3, 0, -0.5, 0]
        let tall: [Double] = hop ? [1.08, 0.9, 1.02, 1] : [1.05, 0.97, 1.02, 1]
        let wide: [Double] = hop ? [0.94, 1.08, 0.99, 1] : [0.97, 1.03, 0.99, 1]
        KeyframeAnimator(initialValue: Frame(), trigger: cue) { f in
            Image("bibi-mini").resizable().scaledToFit()
                .scaleEffect(x: f.scaleX, y: f.scaleY * (breathing ? 1.03 : 1), anchor: .bottom)
                .offset(y: f.lift)
        } keyframes: { _ in
            KeyframeTrack(\.lift) {
                CubicKeyframe(lift[0], duration: steps[0])
                CubicKeyframe(lift[1], duration: steps[1])
                CubicKeyframe(lift[2], duration: steps[2])
                CubicKeyframe(lift[3], duration: steps[3])
            }
            KeyframeTrack(\.scaleY) {
                CubicKeyframe(tall[0], duration: steps[0])
                CubicKeyframe(tall[1], duration: steps[1])
                CubicKeyframe(tall[2], duration: steps[2])
                CubicKeyframe(tall[3], duration: steps[3])
            }
            KeyframeTrack(\.scaleX) {
                CubicKeyframe(wide[0], duration: steps[0])
                CubicKeyframe(wide[1], duration: steps[1])
                CubicKeyframe(wide[2], duration: steps[2])
                CubicKeyframe(wide[3], duration: steps[3])
            }
        }
        .onAppear { play(BibiMotion.hintMove(from: nil, to: state)) }
        .onChange(of: state) { old, new in play(BibiMotion.hintMove(from: old, to: new)) }
        .task(id: BreathKey(on: moves && breathes && !state.waiting, message: state.motionKey)) {
            await breathe(on: moves && breathes && !state.waiting)
        }
    }

    private func play(_ next: BibiMotion.HintMove) {
        guard moves, next != .none else { return }
        move = next
        cue += 1
    }

    /// Up to three breaths, one every few seconds (up and back half a second each); stops early when the line goes
    /// away, a tool opens or the message changes (the task restarts then).
    private func breathe(on: Bool) async {
        defer {
            if breathing { withAnimation(.easeOut(duration: 0.2)) { breathing = false } }
        }
        guard on else { return }
        let half = BibiMotion.Timing.breathHalf
        for _ in 0..<BibiMotion.breathsPerMessage {
            try? await Task.sleep(for: .seconds(BibiMotion.Timing.breathPause))
            if Task.isCancelled { return }
            withAnimation(.easeInOut(duration: half)) { breathing = true }
            try? await Task.sleep(for: .seconds(half))
            withAnimation(.easeInOut(duration: half)) { breathing = false }
            try? await Task.sleep(for: .seconds(half))
            if Task.isCancelled { return }
        }
    }
}

// MARK: 自動判斷 card

/// The KindAdviceBanner icon: when the card first shows, the cube (or page) turns into bibi-think, tilting its head
/// as if thinking it over, and turns back. Same 42 pt frame, so the card never moves.
struct ThinkingKindIcon: View {
    let to: ArtworkKind
    /// Play once, the first time the card shows for this answer.
    var playsIntro: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var intro = 0

    private struct Frame {
        var think: Double = 0
        var tilt: Double = 0
    }

    var body: some View {
        let t = BibiMotion.Timing.think
        KeyframeAnimator(initialValue: Frame(), trigger: intro) { f in
            ZStack {
                Circle().fill(Palette.color(for: to).opacity(0.14))
                Image(systemName: to == .craft ? "cube.fill" : "doc.richtext")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(Palette.color(for: to))
                    .opacity(1 - f.think)
                if f.think > 0 {
                    Image("bibi-think").resizable().scaledToFit()
                        .frame(width: 50, height: 50)
                        .rotationEffect(.degrees(f.tilt), anchor: .bottom)
                        .opacity(f.think)
                }
            }
        } keyframes: { _ in
            KeyframeTrack(\.think) {
                LinearKeyframe(1, duration: t * 0.16)
                LinearKeyframe(1, duration: t * 0.63)
                LinearKeyframe(0, duration: t * 0.21)
            }
            KeyframeTrack(\.tilt) {
                CubicKeyframe(-12, duration: t * 0.26)
                CubicKeyframe(-5, duration: t * 0.21)
                CubicKeyframe(-11, duration: t * 0.21)
                CubicKeyframe(0, duration: t * 0.32)
            }
        }
        .frame(width: 42, height: 42)
        .accessibilityHidden(true)
        .onAppear {
            if playsIntro, BibiMotion.isAllowed(reduceMotion: reduceMotion) { intro += 1 }
        }
    }
}

// MARK: 已掛上冰箱！ banner

/// Bibi in the 已掛上冰箱！ / 已存到手機！ banner. After a keep or save from the editor, the artwork's preview shrinks into
/// Bibi, then Bibi gives a little wiggle. At the museum's 10th / 50th / 100th artwork Bibi waves (bibi-wave) with a
/// burst of confetti. All of it ends within a second; the banner itself and its timing are unchanged.
struct CelebrationBibi: View {
    /// The editor's preview of the artwork just kept (nil: nothing flies).
    var flyImage: UIImage?
    /// 10 / 50 / 100 when this keep reached a museum milestone for the first time (MuseumMilestones).
    var milestone: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var play = 0

    private struct Sway {
        var angle: Double = 0
    }

    var body: some View {
        let moves = BibiMotion.isAllowed(reduceMotion: reduceMotion)
        let flies = moves && flyImage != nil
        let waves = milestone != nil
        let start = BibiMotion.Timing.swayStart(flies: flies)
        let length = waves ? BibiMotion.Timing.wave : BibiMotion.Timing.wiggle
        let angles: [Double] = waves ? [-10, 9, -8, 6, 0] : [-7, 6, -4, 2, 0]
        KeyframeAnimator(initialValue: Sway(), trigger: play) { s in
            Image(waves ? "bibi-wave" : "bibi-cheer").resizable().scaledToFit()
                .rotationEffect(.degrees(s.angle), anchor: .bottom)
        } keyframes: { _ in
            KeyframeTrack(\.angle) {
                LinearKeyframe(0, duration: start)
                CubicKeyframe(angles[0], duration: length / 5)
                CubicKeyframe(angles[1], duration: length / 5)
                CubicKeyframe(angles[2], duration: length / 5)
                CubicKeyframe(angles[3], duration: length / 5)
                CubicKeyframe(angles[4], duration: length / 5)
            }
        }
        .background {
            // Behind Bibi, bigger than Bibi's frame (the pieces fly out over the banner); takes no taps, no layout.
            if moves, waves {
                ConfettiBurst(trigger: play)
                    .frame(width: 240, height: 220)
            }
        }
        .overlay {
            if flies, let flyImage {
                FlyingPrint(image: flyImage, trigger: play)
            }
        }
        .onAppear {
            if moves { play += 1 }
        }
    }
}

/// The kept artwork as a small white print, flying from under the banner into Bibi and fading as it goes in.
private struct FlyingPrint: View {
    let image: UIImage
    let trigger: Int

    private struct Frame {
        var x: Double = 34
        var y: Double = 46
        var scale: Double = 1
        var opacity: Double = 1
        var angle: Double = -8
    }

    var body: some View {
        let wait = BibiMotion.Timing.flyDelay, fly = BibiMotion.Timing.fly
        KeyframeAnimator(initialValue: Frame(), trigger: trigger) { f in
            Image(uiImage: image).resizable().scaledToFill()
                .frame(width: 36, height: 42)
                .clipped()
                .padding(3)
                .background(Palette.print)
                .overlay(Rectangle().strokeBorder(Palette.line, lineWidth: 1))   // no shadow: an outline shows the print
                .rotationEffect(.degrees(f.angle))
                .scaleEffect(f.scale)
                .offset(x: f.x, y: f.y)
                .opacity(f.opacity)
        } keyframes: { _ in
            KeyframeTrack(\.x) {
                LinearKeyframe(34, duration: wait)
                CubicKeyframe(0, duration: fly)
            }
            KeyframeTrack(\.y) {
                LinearKeyframe(46, duration: wait)
                CubicKeyframe(6, duration: fly)
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(1, duration: wait)
                CubicKeyframe(0.2, duration: fly)
            }
            KeyframeTrack(\.opacity) {
                LinearKeyframe(1, duration: wait + fly * 0.55)
                LinearKeyframe(0, duration: fly * 0.45)
            }
            KeyframeTrack(\.angle) {
                LinearKeyframe(-8, duration: wait)
                CubicKeyframe(10, duration: fly)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// A small burst of confetti behind Bibi, drawn as simple shapes in the brand colours (no packages, no images).
struct ConfettiBurst: View {
    let trigger: Int

    private struct Frame {
        var t: Double = 0
    }

    private static let colors: [Color] = [Palette.red, Palette.orange, Palette.yellow, Palette.blue, Palette.green,
                                          Palette.pink, Palette.purple]

    var body: some View {
        let colors = Self.colors
        KeyframeAnimator(initialValue: Frame(), trigger: trigger) { f in
            Canvas { ctx, size in
                // Nothing before it starts or after it ends (the animator rests on the last value).
                guard f.t > 0, f.t < 1 else { return }
                let centre = CGPoint(x: size.width / 2, y: size.height / 2)
                for piece in BibiMotion.confettiPieces {
                    let at = BibiMotion.confettiPosition(piece, t: f.t)
                    var c = ctx
                    c.opacity = at.opacity
                    c.translateBy(x: centre.x + at.x, y: centre.y + at.y)
                    c.rotate(by: .degrees(at.angle))
                    let s = piece.size
                    let rect = piece.round ? CGRect(x: -s / 2, y: -s / 2, width: s, height: s)
                        : CGRect(x: -s / 2, y: -s * 0.3, width: s, height: s * 0.6)
                    let shape = piece.round ? Path(ellipseIn: rect) : Path(roundedRect: rect, cornerRadius: 1)
                    c.fill(shape, with: .color(colors[piece.color % colors.count]))
                }
            }
        } keyframes: { _ in
            KeyframeTrack(\.t) {
                LinearKeyframe(0, duration: BibiMotion.Timing.confettiDelay)
                LinearKeyframe(1, duration: BibiMotion.Timing.confetti)
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
