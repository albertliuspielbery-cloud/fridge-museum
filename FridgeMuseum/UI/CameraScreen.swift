import SwiftData
import SwiftUI
import UIKit

/// Full-screen camera (opened from the counter shutter). Live paper outline for drawings; one shot → editor.
/// 連拍 (burst): each shot becomes a pending capture without opening the editor; 完成 goes home, where the sticky
/// note lists them (繼續 steps through them one by one).
struct CameraScreen: View {
    let onCaptured: (UUID) -> Void

    @Environment(AppModel.self) private var app
    @Environment(\.modelContext) private var modelContext
    @Environment(\.openURL) private var openURL
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @Query(sort: \Child.createdAt) private var children: [Child]

    @State private var camera = CameraModel()
    @State private var flash = false
    /// 連拍 on.
    @State private var burst = false
    /// This visit's burst shots (newest last): id + a small thumbnail for the stack beside the shutter.
    @State private var burstShots: [BurstShot] = []
    /// Short pause after a burst shot so one tap can't take two photos.
    @State private var cooldown = false
    /// 1.5 測試工具 (TestFlight / Debug only): a line saying whether photos carry depth, and why not.
    @AppStorage(Diagnostics.enabledKey) private var diagnosticsOn = false
    @AppStorage(Diagnostics.kindScoresKey) private var showsKindScores = false
    /// 1.5: Bibi's hint suggests 「.5」 (a drawing at 1× and no paper found for a while; once per camera visit).
    @State private var wideLensHint = false
    @State private var wideLensHintShown = false

    struct BurstShot: Identifiable {
        let id: UUID
        let image: UIImage?
    }

    private var currentChild: Child? { children.first { $0.id == app.currentChildID } }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            CameraPreview(model: camera, quad: camera.liveQuad, lens: camera.lens)
                .ignoresSafeArea()
            statusOverlay
            if flash {
                Color.white.ignoresSafeArea().allowsHitTesting(false)
            }
            if isLandscapePad {
                // iPad landscape: the shutter sits at the right edge, mid-height, where a thumb reaches it.
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        topBar
                        Spacer()
                        hint
                            .padding(.bottom, 18)
                    }
                    sideBar
                }
            } else {
                VStack(spacing: 0) {
                    topBar
                    Spacer()
                    hint
                    bottomBar
                }
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { screenSize = $0 }
        .environment(\.colorScheme, .dark)
        .statusBarHidden()
        .task {
            await camera.start()
            // Closed before the session finished starting: don't leave the camera running behind the editor.
            if Task.isCancelled {
                camera.stop()
                return
            }
            camera.setDetectionEnabled(app.captureKind == .flat)
        }
        .onDisappear {
            camera.stop()
            // Closed mid-burst (✕ or 完成): the shots stay on the sticky note; their exports may run now.
            app.endBurst(context: modelContext)
        }
        // 1.5: a big sheet at 1× may not fit, and then no paper is found. After 5 s, once per visit, the hint points
        // at 「.5」; it goes back to the usual line as soon as paper is found (or the lens, the kind or burst changes).
        .task(id: mayNotFitAtMain) {
            guard mayNotFitAtMain else {
                if wideLensHint { withAnimation(.easeInOut(duration: 0.25)) { wideLensHint = false } }
                return
            }
            guard !wideLensHintShown else { return }
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            wideLensHintShown = true
            withAnimation(.easeInOut(duration: 0.25)) { wideLensHint = true }
        }
        .onChange(of: app.captureKind) { _, kind in
            camera.setDetectionEnabled(kind == .flat)
            app.persistPreferences()
        }
        .onChange(of: burst) { _, on in
            if on {
                app.beginBurst()
            } else {
                app.endBurst(context: modelContext)
            }
        }
        // Flashlight off when the app leaves the foreground (it stays off on return; the user turns it on again).
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { camera.turnTorchOff() }
        }
        // fix/v16-camera: VoiceOver hears the automatic move to 0.5× too (the hint changes without focus moving) — once
        // the switch has really landed at 0.5× (`CloseUpLensSwitch.count` counts only those).
        .onChange(of: camera.closeUp.count) { old, new in
            guard new > old else { return }
            UIAccessibility.post(notification: .announcement,
                                 argument: NSAttributedString(string: String(localized: "太近了，已切到 .5"),
                                                              attributes: [.accessibilitySpeechQueueAnnouncement: true]))
        }
        .sensoryFeedback(.impact(weight: .medium), trigger: camera.shutterCount)
        .sensoryFeedback(.selection, trigger: camera.torchOn)
    }

    private var topBar: some View {
        VStack(spacing: 6) {
            topButtons
            if diagnosticsOn, showsKindScores, !DemoMode.isActive, let status = camera.depthStatus {
                Text(verbatim: status.summary(activeLens: camera.activeLens))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white)
                    .lineLimit(4)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).fill(Color.black.opacity(0.6)))
                    .padding(.horizontal, 16)
                    .allowsHitTesting(false)
            }
        }
    }

    private var topButtons: some View {
        HStack {
            Button {
                // Closed mid-burst: same as 完成 (the shots wait on the sticky note).
                if burstShots.isEmpty { dismiss() } else { finishBurst() }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(.black.opacity(0.45)))
            }
            .accessibilityLabel(Text("關閉"))
            if camera.hasTorch && camera.state == .running {
                torchButton
                    .padding(.leading, 10)
            }
            Spacer()
            KindSwitch(kind: Bindable(app).captureKind, long: false, compact: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .contentShape(Rectangle())   // a near-miss on a button doesn't focus the camera there (fix/tap-focus)
    }

    /// 1.2.2 flashlight (torch, not the photo flash). Highlighted in yellow when the scene is dim and it is off.
    private var torchButton: some View {
        let on = camera.torchOn
        let nudge = camera.suggestsTorch
        return Button {
            camera.toggleTorch()
        } label: {
            Image(systemName: on ? "flashlight.on.fill" : "flashlight.off.fill")
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(on ? Palette.cardInk : (nudge ? Palette.yellow : Color.white))
                .frame(width: 44, height: 44)
                .background(Circle().fill(on ? Palette.yellow : Color.black.opacity(0.45)))
                .overlay(Circle().strokeBorder(Palette.yellow, lineWidth: nudge ? 2 : 0))
                .contentShape(Circle())
                .environment(\.colorScheme, .light)
        }
        .buttonStyle(.plain)
        .animation(.easeInOut(duration: 0.2), value: nudge)
        .accessibilityLabel(Text("手電筒"))
        .accessibilityValue(on ? Text("開") : Text("關"))
        .accessibilityHint(Text("光線不夠時打開，拍得更清楚"))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var hint: some View {
        let text: String   // a catalog key
        switch (app.captureKind, camera.paperFound) {
        // fix/v16-camera: 1× was too close and the camera moved to 0.5× by itself — say so for a moment, first.
        case _ where camera.autoSwitchNotice && camera.lens == .ultraWide: text = "太近了，已切到 .5"
        // fix/kind-realdata: at 1× (depth) the main lens can't focus as close as 0.5× (iOS's macro), and there is no
        // automatic switch (the lens only hunts well out, the ultra-wide doesn't focus closer, or the camera refused).
        case _ where camera.showsTooCloseHint: text = "太近了，退後一點或點 .5"
        case (.flat, true): text = "找到紙張了，按下快門"
        case (.flat, false) where camera.suggestsTorch: text = "有點暗，開手電筒會更清楚"
        case (.flat, false) where wideLensHint && camera.lens == .main: text = "畫太大放不進來？點「.5」拍寬一點"
        case (.flat, false): text = "把整張畫放進畫面，四個角都要拍到"
        case (.craft, _) where camera.suggestsTorch: text = "有點暗，開手電筒會更清楚"
        case (.craft, _): text = "把勞作放在桌上，拍清楚一點"
        }
        // The row below takes taps over 44 pt but looks 38 pt tall (3 pt more above and below, see `chipTapSlop`);
        // the spacing and the bottom padding are 3 pt smaller, so everything sits where it did with the 38 pt row.
        return VStack(spacing: 10 - Self.chipTapSlop) {
            if burst && !showsCloseUpHint {
                burstHint
            } else {
                hintBubble(ClauseText(key: text))
            }
            HStack(spacing: 10) {
                if camera.lens != nil {
                    lensToggle
                }
                burstToggle
            }
        }
        .padding(.bottom, 14 - Self.chipTapSlop)
        .opacity(camera.state == .running ? 1 : 0)
    }

    /// Drawing at 1× with no paper outline and nothing else to say (not dim, not burst): what a sheet too big to fit
    /// looks like. Drives `wideLensHint`.
    private var mayNotFitAtMain: Bool {
        camera.state == .running && !camera.isInterrupted && camera.lens == .main && app.captureKind == .flat
            && !camera.paperFound && !camera.suggestsTorch && !burst && !camera.tooClose
    }

    /// 「太近了，已切到 .5」 or 「太近了，退後一點或點 .5」: shown over 連拍's line too.
    private var showsCloseUpHint: Bool {
        (camera.autoSwitchNotice && camera.lens == .ultraWide) || camera.showsTooCloseHint
    }

    /// 連拍 and 「.5｜1」 look 38 pt tall; this much more above and below takes taps (44 pt, the HIG minimum).
    private static let chipTapSlop: CGFloat = 3

    @ViewBuilder private var burstHint: some View {
        let n = burstShots.count
        if n == 0 {
            hintBubble(ClauseText(key: "連拍：一張拍完換下一張，最後按「完成」"))
        } else {
            hintBubble(Text("已拍 \(n) 張，換下一張"))
        }
    }

    /// Round 4: a hint too long for one line breaks between its clauses (ClauseText; iPhone SE: 連拍's line).
    private func hintBubble(_ text: some View) -> some View {
        HStack(spacing: 8) {
            Image("bibi-head").resizable().scaledToFit().frame(width: 26, height: 20)
                .accessibilityHidden(true)
            text.font(.fmSubhead(true))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Capsule().fill(.black.opacity(0.5)))
        .padding(.horizontal, 16)
    }

    /// 連拍 chip above the shutter.
    private var burstToggle: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.2)) { burst.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "square.stack.3d.down.right")
                    .font(.system(size: 14, weight: .bold))
                    .accessibilityHidden(true)
                Text("連拍")
                    .font(.fmSubhead(true))
                    .lineLimit(1)
                if burst {
                    Image(systemName: "checkmark")
                        .font(.system(size: 12, weight: .heavy))
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(burst ? Palette.cardInk : Color.white)
            .padding(.horizontal, 16)
            .frame(minHeight: 38)
            .background(Capsule().fill(burst ? Palette.yellow : Color.black.opacity(0.5)))
            .overlay(Capsule().strokeBorder(Color.white.opacity(burst ? 0 : 0.6), lineWidth: 1.5))
            .padding(.vertical, Self.chipTapSlop)
            .contentShape(Rectangle())
            .environment(\.colorScheme, .light)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("連拍"))
        .accessibilityValue(burst ? Text("開") : Text("關"))
        .accessibilityHint(Text("連續拍很多張，回到廚房再一張張整理"))
        .accessibilityAddTraits(burst ? .isSelected : [])
    }

    /// 1.5: 0.5× / 1× beside 連拍, like the system Camera's lens buttons — only on phones with a dual-wide / triple
    /// camera that give depth at 1× (`camera.lens` non-nil). 1× is where the camera opens (fix/v16-camera): its photos
    /// carry depth, which tells crafts from drawings, but the main lens can't focus as close — then the camera moves to
    /// 0.5× by itself (iOS's macro lens up close; big sheets fit too) and stays there until the parent taps 1. A tap
    /// while a photo is being taken or a switch is being applied is ignored (CameraModel.setLens); the control doesn't
    /// dim for that, which would flicker on every switch. Looks like 連拍: a 38 pt capsule, black 50 % with the white
    /// rim; the yellow dot sits on the chosen end, 3 pt in, like a switch knob (it slides for the automatic switch too).
    /// Each half takes taps over 44 × 44 pt (`chipTapSlop` above and below).
    private var lensToggle: some View {
        HStack(spacing: 0) {
            lensButton(.ultraWide)
            lensButton(.main)
        }
        .animation(.easeInOut(duration: 0.2), value: camera.lens)
        .background(Capsule().fill(Color.black.opacity(0.5)).padding(.vertical, Self.chipTapSlop))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.6), lineWidth: 1.5).padding(.vertical, Self.chipTapSlop))
        .environment(\.colorScheme, .light)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text("鏡頭"))
    }

    /// The numbers use the bundled rounded font (Chiron GoRound TC Bold, like 連拍 and the burst count) in every
    /// language: digits, "." and "×" are in the subset, and Japanese's Hiragino has a full-width "×" (「.5 ×」).
    /// Fixed size like the system Camera's lens buttons (the dot can't grow); with larger accessibility text sizes a long
    /// press shows the name big (Large Content Viewer).
    private func lensButton(_ lens: CameraLens) -> some View {
        let selected = camera.lens == lens
        let title: String
        switch lens {
        case .ultraWide: title = selected ? ".5×" : ".5"
        case .main: title = selected ? "1×" : "1"
        }
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { camera.setLens(lens) }
        } label: {
            Text(verbatim: title)
                .font(.custom("ChironGoRoundTC-Bold", fixedSize: 14))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(selected ? Palette.cardInk : Color.white)
                .frame(width: 32, height: 32)
                .background(Circle().fill(selected ? Palette.yellow : Color.clear))
                .padding(.horizontal, 3)
                .frame(width: 44, height: 38 + 2 * Self.chipTapSlop, alignment: lens == .ultraWide ? .leading : .trailing)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(lens == .main ? Text("1 倍") : Text("0.5 倍廣角"))
        .accessibilityHint(lens == .main ? Text("平常用這個，比較能分辨畫作和勞作") : Text("大張的畫拍不進去時用"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityShowsLargeContentViewer()
    }

    @ViewBuilder
    private var statusOverlay: some View {
        switch camera.state {
        case .denied:
            VStack(spacing: 14) {
                Image("bibi-oops").resizable().scaledToFit().frame(height: 120)
                Text("需要相機權限才能拍作品").font(.fmBody(true))
                Button("打開設定") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                .buttonStyle(PrimaryCapsuleStyle())
                .frame(width: 220)
                Text("也可以回到廚房，按「相簿」從照片挑選").font(.fmFootnote())
            }
            .foregroundStyle(.white)
            .padding()
        case .unavailable:
            VStack(spacing: 14) {
                Image("bibi-think").resizable().scaledToFit().frame(height: 120)
                Text("這台裝置不能使用相機\n可以回到廚房，按「相簿」從照片挑選")
                    .font(.fmCallout())
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .padding()
        default:
            if camera.isInterrupted {
                VStack(spacing: 14) {
                    Image("bibi-think").resizable().scaledToFit().frame(height: 120)
                    Text("相機暫時停住了\n分割畫面時，請把冰箱美術館放大成全螢幕再拍")
                        .font(.fmCallout())
                        .multilineTextAlignment(.center)
                }
                .foregroundStyle(.white)
                .padding()
                .background(RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Color.black.opacity(0.55)))
            }
        }
    }

    @State private var screenSize: CGSize = .zero

    private var isLandscapePad: Bool { screenSize.width > screenSize.height && screenSize.width >= 900 }

    private var shutter: some View {
        ShutterButton(action: shoot)
            .disabled(camera.state != .running || camera.isCapturing || cooldown || camera.isInterrupted || camera.isSwitchingLens)
            .environment(\.colorScheme, .light)
            .keyboardShortcut(.space, modifiers: [])  // iPad keyboard
    }

    private var sideBar: some View {
        VStack(spacing: 28) {
            burstTray
            shutter
            CaptureChildMenu(style: .camera)
        }
        .frame(maxHeight: .infinity)
        .padding(.trailing, 28)
        .padding(.leading, 12)
        .contentShape(Rectangle())   // the control column takes its own taps (no focus behind the shutter)
    }

    private var bottomBar: some View {
        HStack {
            // Who this shot is for (each new capture goes to this child; change it here between shots).
            CaptureChildMenu(style: .camera)
            Spacer()
            shutter
            Spacer()
            burstTray
        }
        .padding(.horizontal, 28)
        .padding(.bottom, 18)
        .contentShape(Rectangle())   // a near-miss on the shutter doesn't focus on the table edge (fix/tap-focus)
    }

    /// 連拍: the last few shots as a little stack with the count, and 完成.
    @ViewBuilder
    private var burstTray: some View {
        if burstShots.isEmpty {
            Color.clear.frame(width: 72, height: 58)
        } else {
            Button(action: finishBurst) {
                VStack(spacing: 6) {
                    burstStack
                        .frame(width: 52, height: 52)
                        .overlay(alignment: .topTrailing) {
                            Text(verbatim: "\(burstShots.count)")
                                .font(.fmCaption2(true))
                                .foregroundStyle(Palette.cardInk)
                                .padding(.horizontal, 6)
                                .frame(minWidth: 22, minHeight: 22)
                                .background(Capsule().fill(Palette.yellow))
                                .offset(x: 10, y: -8)
                        }
                    Text("完成")
                        .font(.fmFootnote(true))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(Palette.cardInk)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 28)
                        .background(Capsule().fill(Palette.yellow))
                }
                .frame(width: 72)
                .contentShape(Rectangle())
                .environment(\.colorScheme, .light)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("完成，已拍 \(burstShots.count) 張"))
            .transition(.scale.combined(with: .opacity))
        }
    }

    /// Up to three of the newest shots, fanned out (newest on top, straight).
    private var burstStack: some View {
        let recent = Array(burstShots.suffix(3))
        return ZStack {
            ForEach(Array(recent.enumerated()), id: \.element.id) { index, shot in
                burstThumb(shot)
                    .rotationEffect(.degrees(Double(index - recent.count + 1) * 7))
            }
        }
    }

    private func burstThumb(_ shot: BurstShot) -> some View {
        Group {
            if let image = shot.image {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Color.white.opacity(0.8)
            }
        }
        .frame(width: 44, height: 44)
        .clipShape(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Radius.xs, style: .continuous).strokeBorder(.white, lineWidth: 2))
        .elevation(.printSmall)
    }

    private func shoot() {
        guard !cooldown else { return }
        let isBurst = burst
        // Burst: hold the shutter for a moment so one tap (or a bounce) can't take two photos.
        if isBurst { cooldown = true }
        Task {
            flash = true
            try? await Task.sleep(for: .milliseconds(90))
            withAnimation(.easeOut(duration: 0.25)) { flash = false }
        }
        Task {
            if let data = await camera.capture() {
                if isBurst {
                    await addBurstShot(data)
                } else {
                    let a = app.ingest(data, kind: app.captureKind, child: currentChild, capturedAt: Date(), context: modelContext,
                                       opensEditor: true)
                    if let record = camera.lastCapture { CaptureLog.save(record, for: a.id) }   // test tools only
                    onCaptured(a.id)
                }
            } else if camera.isActive {
                // Closed while the photo waited (for a lens switch, say): nothing failed, say nothing.
                app.show(String(localized: "拍照失敗，再試一次"), style: .problem)
            }
            if isBurst {
                try? await Task.sleep(for: .milliseconds(500))
                cooldown = false
            }
        }
    }

    /// A burst shot: a pending capture for the current child, no editor. Its paper corners are found in the
    /// background now; the export waits until the burst ends (AppModel.beginBurst) and then runs one at a time.
    private func addBurstShot(_ data: Data) async {
        let a = app.ingest(data, kind: app.captureKind, child: currentChild, capturedAt: Date(), context: modelContext)
        if let record = camera.lastCapture { CaptureLog.save(record, for: a.id) }   // test tools only
        let thumbData = await Task.detached(priority: .userInitiated) {
            ImageMetadata.uprightThumbnail(of: data, maxPixelSize: 160).flatMap { ImageEncoding.jpegData($0, quality: 0.7) }
        }.value
        let shot = BurstShot(id: a.id, image: thumbData.flatMap { UIImage(data: $0) })
        withAnimation(.spring(duration: 0.3)) { burstShots.append(shot) }
    }

    /// 完成: back to the kitchen; the sticky note lists the shots (繼續 / 全部收進 / 全部不要).
    private func finishBurst() {
        let n = burstShots.count
        app.endBurst(context: modelContext)
        if n > 0 {
            app.show(String(localized: "拍好 \(n) 張了，在便利貼上一張張整理。"), seconds: 4)
        }
        dismiss()
    }
}
