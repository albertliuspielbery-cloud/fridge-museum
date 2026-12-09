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
    /// 1.5: 0.5× / 1× on a phone with a dual-wide / triple camera and depth at 1× (it opens at 0.5×); nil when the
    /// camera offers no choice (iPad, single lens) — then nothing is shown.
    var lens: CameraLens?
    /// A lens switch is being applied (the shutter waits; switching reconfigures depth).
    var isSwitchingLens = false
    /// Diagnostics only: the constituent camera iOS is using right now ("WideAngleCamera", "UltraWideCamera" = macro).
    var activeLens: String?
    /// fix/kind-realdata: at 1× the lens is stuck at its nearest focus (or hunting) — Bibi says 「太近了，退後一點或點 .5」.
    var tooClose = false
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

    /// Show the flashlight hint / highlight: dim, flashlight off, and there is one.
    var suggestsTorch: Bool { hasTorch && isDim && !torchOn }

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
        controller.stop()        // also switches the flashlight off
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
        if tooClose != status.tooClose { tooClose = status.tooClose }
        // The system switched it off (overheating, another app, an interruption): accept it, don't turn it back on.
        if torch.deviceReported(active: status.torchActive, available: status.torchAvailable, now: Self.now) {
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
        guard state == .running, !isCapturing, !isSwitchingLens else { return nil }
        isCapturing = true
        shutterCount += 1
        defer { isCapturing = false }
        // Gravity only from moments the phone was clearly tilted (≥ 30°) in this session; otherwise the coordinator
        // (1.1.0), otherwise portrait. A near-flat reading never decides (see CaptureOrientation).
        let angle = captureRotationAngle(gravityAngle: gravity.currentAngle,
                                         coordinatorAngle: rotationCoordinator?.videoRotationAngleForHorizonLevelCapture)
        let data = try? await controller.capturePhoto(rotationAngle: angle)
        depthStatus = controller.depthStatus()   // diagnostics: whether this photo carried depth
        lastCapture = data == nil ? nil : controller.lastCaptureRecord()
        return data
    }

    /// 0.5× / 1× (only when `lens` is non-nil). Answers the tap at once; the controller turns depth off before 0.5×
    /// and back on at 1×. Not while a photo is being taken.
    func setLens(_ want: CameraLens) {
        guard state == .running, let current = lens, current != want, !isCapturing, !isSwitchingLens else { return }
        lens = want
        if want == .ultraWide { tooClose = false }   // the hint is about 1× only
        isSwitchingLens = true
        Task {
            let status = await controller.setLens(want)
            depthStatus = status
            lens = status.lens
            isSwitchingLens = false
        }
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
                MainActor.assumeIsolated { self?.isInterrupted = false }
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
