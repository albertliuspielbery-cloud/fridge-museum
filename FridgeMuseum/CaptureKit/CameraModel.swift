import AVFoundation
import Observation
import UIKit

@MainActor
@Observable
final class CameraModel {
    enum State: Equatable {
        case idle
        case running
        case denied
        case unavailable
    }

    var state: State = .idle
    var liveQuad: LiveQuad?
    var isCapturing = false
    /// Increments on every shutter press (drives the flash animation).
    var shutterCount = 0
    /// 1.2.2 low-light assist: the scene is dim (from the analysed frames).
    var isDim = false
    /// The flashlight is on (as the device reports it).
    var torchOn = false
    /// This camera has a flashlight (false in the Simulator, so DemoMode / screenshots never show the button).
    var hasTorch = false
    /// iPad (1.4.0): the system paused the camera (Split View / Stage Manager without multitasking camera access,
    /// a call, another app). The preview freezes, so the shutter is disabled and a hint shows.
    var isInterrupted = false
    /// 1.5: depth with each photo — on, or why not (for the diagnostics line; nil until the camera runs).
    var depthStatus: CameraDepthStatus?
    /// 1.5: 0.5× / 1× on a phone with a dual-wide / triple camera and depth at 1× (it opens at 1× since fix/v16-camera);
    /// nil when the camera offers no choice (iPad, single lens) — then nothing is shown.
    var lens: CameraLens?
    /// A lens switch is being applied (the shutter waits; switching reconfigures depth).
    var isSwitchingLens = false
    /// Diagnostics only: the constituent camera iOS is using right now ("WideAngleCamera", "UltraWideCamera" = macro).
    var activeLens: String?
    /// fix/kind-realdata: at 1× the lens is stuck at its nearest focus (or hunting). Since fix/v16-camera that moves
    /// the camera to 0.5× by itself (`closeUp`) when `tooCloseSwitches`, else only the hint.
    var tooClose = false
    /// fix/v16-camera: the current 「太近了」 may move the camera to 0.5× (the lens is really near, and 0.5× focuses closer).
    @ObservationIgnored private var tooCloseSwitches = false
    /// fix/v16-camera: the rules of the automatic move to 0.5× (armed, settle time, automatic or the parent's choice).
    private(set) var closeUp = CloseUpLensSwitch()
    /// 「太近了，已切到 .5」 for a few seconds after the automatic switch.
    var autoSwitchNotice = false
    /// How the last photo was taken (constituent camera, zoom, depth, focus), for the TestFlight capture log.
    var lastCapture: CaptureRecord?

    let controller = CameraController()

    @ObservationIgnored private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    /// Keeps the preview level while an iPad turns (the app is portrait-only on iPhone, so it never changed before).
    @ObservationIgnored private var rotationObservation: NSKeyValueObservation?
    @ObservationIgnored private var interruptionObservers: [NSObjectProtocol] = []
    /// Diagnostics only: follows the virtual device's active constituent (macro switching).
    @ObservationIgnored private var lensObservation: NSKeyValueObservation?
    /// Gravity-based capture angle; also right when the phone is held (almost) flat over a table.
    @ObservationIgnored private let gravity = GravityOrientationTracker()
    @ObservationIgnored private weak var previewLayer: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var torch = TorchState()
    /// The lens switch under way (the shutter waits for it instead of failing).
    @ObservationIgnored private var lensTask: Task<Void, Never>?
    /// An armed automatic switch waiting for 1×'s settle time.
    @ObservationIgnored private var settleTask: Task<Void, Never>?
    /// Ends `autoSwitchNotice`.
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    /// Between a successful `start()` and `stop()`: only then may the camera switch by itself. Also tells the screen
    /// whether a photo that didn't come back was a failure (still open) or the camera being closed (say nothing).
    @ObservationIgnored private(set) var isActive = false

    /// Show the flashlight hint / highlight: dim, flashlight off, and there is one.
    var suggestsTorch: Bool { hasTorch && isDim && !torchOn }

    /// 「太近了，退後一點或點 .5」: 1× is too close and the automatic switch isn't coming (the signal doesn't allow it —
    /// the lens only hunts well out, or the ultra-wide doesn't focus closer — or it was tried and the camera stayed at
    /// 1×). Not while a switch is armed or under way — then 0.5× is a moment away.
    var showsTooCloseHint: Bool { tooClose && lens == .main && !closeUp.armed && !isSwitchingLens }

    var paperFound: Bool { liveQuad != nil }

    func start() async {
        var authorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
            authorized = await AVCaptureDevice.requestAccess(for: .video)
        }
        guard authorized else {
            state = .denied
            return
        }
        gravity.start()
        controller.setQuadHandler { quad in
            Task { @MainActor in self.updateQuad(quad) }
        }
        controller.setLightHandler { status in
            Task { @MainActor in self.updateLight(status) }
        }
        do {
            try await controller.start(isPhone: UIDevice.current.userInterfaceIdiom == .phone)
            state = .running
            hasTorch = controller.hasTorch
            let status = controller.depthStatus()
            depthStatus = status
            lens = status.lens
            closeUp.lensChanged(to: status.lens, now: Self.now)
            isActive = true
            setUpRotation()
            observeInterruptions()
            observeActiveLens()
        } catch {
            state = .unavailable
        }
    }

    func stop() {
        for observer in interruptionObservers { NotificationCenter.default.removeObserver(observer) }
        interruptionObservers = []
        lensObservation?.invalidate()
        lensObservation = nil
        isInterrupted = false
        _ = torch.leave(now: Self.now)
        torchOn = false
        isDim = false
        tooClose = false
        isActive = false
        tooCloseSwitches = false
        settleTask?.cancel()
        settleTask = nil
        noticeTask?.cancel()
        noticeTask = nil
        autoSwitchNotice = false
        closeUp = CloseUpLensSwitch()
        controller.stop()        // also switches the flashlight off (after a switch under way: same queue)
        gravity.stop()
        liveQuad = nil
    }

    /// Tap to focus (the preview): true when the camera focuses there — the preview then shows its focus square.
    func focus(at devicePoint: CGPoint) -> Bool {
        guard state == .running, !isInterrupted, !isCapturing, !isSwitchingLens, controller.canTapToFocus else { return false }
        controller.focus(at: devicePoint)
        return true
    }

    /// The flashlight button.
    func toggleTorch() {
        guard state == .running, hasTorch else { return }
        let want = torch.toggle(available: true, now: Self.now)
        torchOn = want          // answer the tap at once; corrected below if the device refuses
        Task {
            let on = await controller.setTorch(want)
            torch.applied(on, now: Self.now)
            torchOn = on
        }
    }

    /// Leaving the app (background): flashlight off; it stays off when the user comes back.
    func turnTorchOff() {
        guard torch.leave(now: Self.now) || torchOn else { return }
        torchOn = false
        Task { _ = await controller.setTorch(false) }
    }

    private func updateLight(_ status: CameraLightStatus) {
        if isDim != status.isDim { isDim = status.isDim }
        let switches = status.tooClose && status.tooCloseSwitches
        if tooClose != status.tooClose || tooCloseSwitches != switches {
            tooClose = status.tooClose
            tooCloseSwitches = switches
            // Only a signal that may switch arms the automatic move; the others leave Bibi's 「退後一點或點 .5」.
            closeUp.tooCloseChanged(switches, lens: lens)
            considerCloseUpSwitch()
        }
        // The system switched it off (overheating, another app, an interruption): accept it, don't turn it back on.
        // Not during a lens switch: its depth reconfiguration may blink the flashlight, which the switch puts back on
        // itself (`switchLens`).
        if !isSwitchingLens,
           torch.deviceReported(active: status.torchActive, available: status.torchAvailable, now: Self.now) {
            torchOn = false
            // keep the device's mode in step with the button (no-op if it is already off)
            Task { _ = await controller.setTorch(false) }
        }
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    func setDetectionEnabled(_ on: Bool) {
        controller.setDetectionEnabled(on)
        if !on { liveQuad = nil }
    }

    func attach(previewLayer layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        setUpRotation()
    }

    /// Takes a photo; returns encoded HEIC/JPEG data with orientation metadata (EXIF set from the capture angle).
    func capture() async -> Data? {
        guard state == .running, !isCapturing else { return nil }
        isCapturing = true
        shutterCount += 1
        defer {
            isCapturing = false
            considerCloseUpSwitch()   // a 「太近了」 that came during the photo switches now
        }
        // The shutter came just as a lens switch began (the automatic one can start at any moment; the button only
        // greys out on the next frame): the photo waits for it and is taken at the new lens, instead of failing.
        if let lensTask { await lensTask.value }
        guard state == .running, isActive else { return nil }
        // Gravity only from moments the phone was clearly tilted (≥ 30°) in this session; otherwise the coordinator
        // (1.1.0), otherwise portrait. A near-flat reading never decides (see CaptureOrientation).
        let angle = captureRotationAngle(gravityAngle: gravity.currentAngle,
                                         coordinatorAngle: rotationCoordinator?.videoRotationAngleForHorizonLevelCapture)
        let data = try? await controller.capturePhoto(rotationAngle: angle)
        depthStatus = controller.depthStatus()   // diagnostics: whether this photo carried depth
        lastCapture = data == nil ? nil : controller.lastCaptureRecord()
        return data
    }

    /// 0.5× / 1× — the parent's tap (only when `lens` is non-nil). Answers the tap at once; the controller turns depth
    /// off before 0.5× and back on at 1×. Not while a photo is being taken or another switch is under way. Their choice
    /// stands: the camera doesn't switch back by itself; at 1× a new 「太近了」 moves it to 0.5× again.
    func setLens(_ want: CameraLens) {
        guard state == .running, isActive, let current = lens, current != want, !isCapturing, !isSwitchingLens
        else { return }
        closeUp.parentChose(want, now: Self.now)
        endAutoSwitchNotice()
        tooClose = false        // the camera's watch starts afresh at the new lens
        tooCloseSwitches = false
        switchLens(to: want, automatic: false)
    }

    /// fix/v16-camera: 1× too close → 0.5× by itself, when `closeUp` says it is due (armed, at 1×, nothing busy, 1×'s
    /// settle time over — or waits for it). Called whenever one of those may have changed.
    private func considerCloseUpSwitch() {
        settleTask?.cancel()
        settleTask = nil
        guard isActive, state == .running else { return }
        let busy = isCapturing || isSwitchingLens || isInterrupted
        guard let wait = closeUp.due(lens: lens, busy: busy, now: Self.now) else { return }
        if wait > 0 {
            settleTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(wait))
                guard !Task.isCancelled else { return }
                self?.considerCloseUpSwitch()
            }
            return
        }
        closeUp.begin()
        showAutoSwitchNotice()
        switchLens(to: .ultraWide, automatic: true)
    }

    /// Both kinds of switch. `lens` answers at once (the toggle's dot moves, the 1× hints go); the controller does the
    /// rest on its queue, where a photo or a tap to focus waits its turn.
    private func switchLens(to want: CameraLens, automatic: Bool) {
        lens = want
        isSwitchingLens = true
        let torchWanted = torch.wanted
        lensTask = Task { [weak self] in
            guard let self else { return }
            let (status, torchNow) = await self.controller.setLens(want, automatic: automatic)
            self.depthStatus = status
            self.lens = status.lens
            self.isSwitchingLens = false
            self.lensTask = nil
            guard self.isActive else { return }
            // The flashlight was on and the parent didn't turn it off meanwhile: take what the switch left (put back on,
            // or off when the system refused). `applied` restarts TorchState's settle time, so the hardware's lag right
            // after the switch isn't read as the system turning it off.
            if torchWanted && self.torch.wanted {
                self.torch.applied(torchNow, now: Self.now)
                self.torchOn = torchNow
            }
            if automatic {
                // Didn't land at 0.5× (the camera refused): no notice; 「太近了，退後一點或點 .5」 shows instead.
                if !self.closeUp.finished(lens: status.lens, now: Self.now) { self.endAutoSwitchNotice() }
            } else {
                self.closeUp.lensChanged(to: status.lens, now: Self.now)
            }
            self.considerCloseUpSwitch()
        }
    }

    /// The system's pause ended (background, a call, the lock screen): at 1× the settle time starts afresh (the camera's
    /// focus watch starts afresh by itself: `CloseFocusDetector.maxGap`), then a 「太近了」 that waited out the pause.
    private func resumeAfterPause() {
        isInterrupted = false
        closeUp.restartSettle(now: Self.now)
        considerCloseUpSwitch()
    }

    private func showAutoSwitchNotice() {
        autoSwitchNotice = true
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(CloseUpLensSwitch.noticeSeconds))
            guard !Task.isCancelled else { return }
            self?.autoSwitchNotice = false
        }
    }

    private func endAutoSwitchNotice() {
        noticeTask?.cancel()
        noticeTask = nil
        autoSwitchNotice = false
    }

    private func updateQuad(_ quad: LiveQuad?) {
        if liveQuad != quad { liveQuad = quad }
    }

    private func setUpRotation() {
        guard rotationCoordinator == nil, let device = controller.device, let layer = previewLayer else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: layer)
        rotationCoordinator = coordinator
        let target = WeakPreviewLayer(layer: layer)
        // Like Apple's AVCam: follow the coordinator, so the preview stays level when an iPad turns.
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            Task { @MainActor in
                guard let connection = target.layer?.connection, connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
    }

    /// Diagnostics only (the depth line is on): which physical camera the virtual device uses right now, so a test can
    /// see the automatic switch to the ultra-wide for close-ups and whether depth survives it.
    private func observeActiveLens() {
        guard lensObservation == nil, Diagnostics.showsKindScores, let device = controller.device, device.isVirtualDevice
        else { return }
        let target = WeakCameraModel(model: self)
        lensObservation = device.observe(\.activePrimaryConstituent, options: [.initial, .new]) { d, _ in
            let name = d.activePrimaryConstituent?.deviceType.rawValue ?? "-"
            Task { @MainActor in
                if let model = target.model { model.activeLens = name }
            }
        }
    }

    private func observeInterruptions() {
        guard interruptionObservers.isEmpty else { return }
        let center = NotificationCenter.default
        let session = controller.session
        interruptionObservers = [
            center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.isInterrupted = true
                    self?.controller.resetFocus()   // a tapped focus would still hold the old scene when it comes back
                }
            },
            center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.resumeAfterPause() }
            },
        ]
    }
}

/// The preview layer for the rotation observer (KVO calls back on any thread; the layer is only touched on main).
private struct WeakPreviewLayer: @unchecked Sendable {
    weak var layer: AVCaptureVideoPreviewLayer?
}

/// The model for the diagnostics lens observer (no retain cycle through the observation; only touched on main).
private struct WeakCameraModel: @unchecked Sendable {
    weak var model: CameraModel?
}
