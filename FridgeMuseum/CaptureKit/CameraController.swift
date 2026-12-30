import AVFoundation
import CoreGraphics
import CoreMedia
import ImageIO
import Vision

/// Live paper outline in *capture-device* coordinates: (0,0) top-left, (1,1) bottom-right of the
/// unrotated sensor frame. AVCaptureVideoPreviewLayer converts these to view points.
struct LiveQuad: Sendable, Equatable {
    var points: [CGPoint]
}

/// 1.2.2: light and flashlight as seen on the analysed frames (sent only when something changed).
struct CameraLightStatus: Sendable, Equatable {
    var isDim = false
    var torchActive = false
    var torchAvailable = false
    /// fix/kind-realdata: at 1×, the lens is stuck at its nearest focus (or hunting): too close to focus.
    var tooClose = false
    /// fix/v16-camera: …and that may move the camera to 0.5× by itself (the lens is really near, and the ultra-wide
    /// focuses closer than the main lens). False with `tooClose`: only the hint.
    var tooCloseSwitches = false
}

enum CameraError: Error {
    case unavailable
    case cannotAddInput
    case noPhotoData
}

/// Owns the AVCaptureSession. All session work happens on `sessionQueue`, frame analysis on `videoQueue`.
/// Mutable state is confined to those queues (or guarded by `lock`), hence @unchecked Sendable.
final class CameraController: NSObject, @unchecked Sendable {
    let session = AVCaptureSession()

    private let sessionQueue = DispatchQueue(label: "fridgemuseum.camera.session")
    private let videoQueue = DispatchQueue(label: "fridgemuseum.camera.video", qos: .userInitiated)
    private let photoOutput = AVCapturePhotoOutput()
    private let videoOutput = AVCaptureVideoDataOutput()

    private let lock = NSLock()
    private var pendingPhotos: [Int64: CheckedContinuation<Data, Error>] = [:]
    private var quadHandler: (@Sendable (LiveQuad?) -> Void)?
    private var lightHandler: (@Sendable (CameraLightStatus) -> Void)?
    private var detectionEnabled = true
    /// The active format's maximum ISO, set when configured (0 = unknown). Guarded by `lock`.
    private var maxISO: Double = 0
    /// 1.5: what was decided about depth with each photo. Guarded by `lock`.
    private var depthStatusValue = CameraDepthStatus()
    /// fix/kind-realdata: how each photo is being taken (filled at the shutter, completed with the photo) and the last
    /// finished one. Guarded by `lock`.
    private var pendingRecords: [Int64: CaptureRecord] = [:]
    private var lastRecord: CaptureRecord?
    /// The camera shows 1× (main lens): watch the focus for 「太近了」. Guarded by `lock`.
    private var watchesFocus = false
    /// The 「太近了」 state of the latest analysed frame (recorded with each photo). Guarded by `lock`.
    private var lastTooClose = false
    /// fix/v16-camera: 0.5× helps a close-up here (the ultra-wide focuses closer than the main lens). Guarded by `lock`.
    private var autoSwitchHelps = false

    // sessionQueue only
    private var isConfigured = false
    private var depthConfigured = false
    /// 0.5× / 1× when the camera offers the choice (phones with a dual-wide / triple camera and depth at 1×).
    private var lensZooms: LensZooms?
    private var lens: CameraLens = .ultraWide
    /// fix/v16-camera: the current 0.5× came from the automatic switch (1× too close), not from the parent's tap.
    private var lensIsAutomatic = false
    /// Tap to focus: the tapped point is in use (iOS's own focus comes back when the scene changes).
    private var tapFocused = false
    private var subjectAreaObserver: (any NSObjectProtocol)?
    // videoQueue only
    private var lastDetection: CFAbsoluteTime = 0
    private var smoothed: [CGPoint]?
    private var misses = 0
    private var lastRectangles: CFAbsoluteTime = 0
    /// Best sheet-like rectangle of the previous rectangle pass (device coordinates).
    private var previousRectangle: Quad?
    private var lowLight = LowLightClassifier()
    private var lastLight: CameraLightStatus?
    private var closeFocus = CloseFocusDetector()

    /// Set once configured; read on the main actor afterwards.
    private(set) var device: AVCaptureDevice?

    func setQuadHandler(_ handler: @escaping @Sendable (LiveQuad?) -> Void) {
        lock.withLock { quadHandler = handler }
    }

    func setLightHandler(_ handler: @escaping @Sendable (CameraLightStatus) -> Void) {
        lock.withLock { lightHandler = handler }
    }

    func setDetectionEnabled(_ on: Bool) {
        lock.withLock { detectionEnabled = on }
    }

    /// Whether this camera has a flashlight (after `start()`).
    var hasTorch: Bool { device?.hasTorch ?? false }

    /// Whether a tap on the preview can move the focus (after `start()`): the virtual device and the camera it uses
    /// right now — the ultra-wide of iPhone 11–15 (not Pro) has fixed focus, so at 0.5× there a tap does nothing.
    var canTapToFocus: Bool {
        guard let device else { return false }
        return Self.focusesOnTap(device)
    }

    private static func focusesOnTap(_ device: AVCaptureDevice) -> Bool {
        let optics = device.activePrimaryConstituent ?? device
        return device.isFocusPointOfInterestSupported && device.isFocusModeSupported(.autoFocus)
            && optics.isFocusPointOfInterestSupported && optics.isFocusModeSupported(.autoFocus)
    }

    /// Back to the camera's own focus after a tap (the session was interrupted: the scene may be another one now).
    func resetFocus() {
        sessionQueue.async { self.resetTapFocus() }
    }

    deinit {
        if let subjectAreaObserver { NotificationCenter.default.removeObserver(subjectAreaObserver) }
    }

    /// Tap to focus (fix/tap-focus): focus once on `devicePoint` (capture-device coordinates, like `LiveQuad`) and keep
    /// it there until the scene changes (subject area change), then iOS's own continuous focus again. Only the focus
    /// moves: exposure stays automatic, since metering on a tapped white sheet would darken the whole photo. The
    /// 「太近了」 watch keeps working (it reads the lens, whatever the focus mode).
    func focus(at devicePoint: CGPoint) {
        sessionQueue.async {
            guard self.isConfigured, self.session.isRunning, let device = self.device, Self.focusesOnTap(device)
            else { return }
            do {
                try device.lockForConfiguration()
            } catch {
                return
            }
            // The point first, then the mode: the point only takes effect when a focus mode is set.
            device.focusPointOfInterest = CGPoint(x: min(max(devicePoint.x, 0), 1), y: min(max(devicePoint.y, 0), 1))
            device.focusMode = .autoFocus
            device.isSubjectAreaChangeMonitoringEnabled = true
            device.unlockForConfiguration()
            self.tapFocused = true
        }
    }

    /// sessionQueue only. After a tap to focus: back to the camera's own focus (continuous, in the middle, no scene watch).
    private func resetTapFocus() {
        guard tapFocused, let device else { return }
        tapFocused = false
        do {
            try device.lockForConfiguration()
        } catch {
            return
        }
        if device.isFocusPointOfInterestSupported { device.focusPointOfInterest = CGPoint(x: 0.5, y: 0.5) }
        if device.isFocusModeSupported(.continuousAutoFocus) { device.focusMode = .continuousAutoFocus }
        device.isSubjectAreaChangeMonitoringEnabled = false
        device.unlockForConfiguration()
    }

    /// 1.5: depth with each photo — on, or why not (after `start()`; the diagnostics line shows it).
    func depthStatus() -> CameraDepthStatus {
        lock.withLock { depthStatusValue }
    }

    /// fix/kind-realdata: how the last photo was taken (for the TestFlight capture log).
    func lastCaptureRecord() -> CaptureRecord? {
        lock.withLock { lastRecord }
    }

    /// `isPhone`: an iPhone (the 0.5× / 1× choice is for phones only; iPads keep their view).
    func start(isPhone: Bool) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            sessionQueue.async {
                do {
                    try self.configureIfNeeded()
                    self.configureDepthIfNeeded(isPhone: isPhone)
                    if !self.session.isRunning { self.session.startRunning() }
                    cont.resume()
                } catch {
                    cont.resume(throwing: error)
                }
            }
        }
    }

    func stop() {
        sessionQueue.async {
            self.applyTorch(false)
            self.resetTapFocus()    // the device is shared and keeps its focus settings
            if self.session.isRunning { self.session.stopRunning() }
            // The device (shared, it keeps its zoom) must be free to zoom in the next camera session: with depth on, a
            // virtual device only allows its depth zoom factors.
            if self.photoOutput.isDepthDataDeliveryEnabled {
                self.session.beginConfiguration()
                self.photoOutput.isDepthDataDeliveryEnabled = false
                self.session.commitConfiguration()
            }
        }
        videoQueue.async {
            self.lowLight.reset()
            self.lastLight = nil
            self.previousRectangle = nil
            self.closeFocus.reset()
        }
    }

    /// 1.5: 0.5× / 1× (only when `depthStatus().lens` is non-nil). Depth follows: on at 1× where the device delivers
    /// it, off at 0.5×. `automatic`: the camera's own move to 0.5× because 1× is too close (fix/v16-camera; the capture
    /// log records it). Returns the depth status afterwards (its `lens` is what the camera really shows) and whether the
    /// flashlight is on (a flashlight that was on is put back on if the switch turned it off).
    func setLens(_ want: CameraLens, automatic: Bool = false) async -> (status: CameraDepthStatus, torchOn: Bool) {
        await withCheckedContinuation { (cont: CheckedContinuation<(status: CameraDepthStatus, torchOn: Bool), Never>) in
            sessionQueue.async {
                self.switchLens(to: want, automatic: automatic)
                let torchOn = self.device.map { $0.hasTorch && $0.torchMode == .on } ?? false
                cont.resume(returning: (self.depthStatus(), torchOn))
            }
        }
    }

    /// 1.2.2: turns the flashlight on or off; returns whether it is on afterwards. When the device refuses
    /// (overheated, in use), it simply stays off. The photo flash itself stays off (AVCapturePhotoSettings default).
    func setTorch(_ on: Bool) async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            sessionQueue.async {
                cont.resume(returning: self.applyTorch(on))
            }
        }
    }

    /// sessionQueue only.
    @discardableResult
    private func applyTorch(_ on: Bool) -> Bool {
        guard let device, device.hasTorch else { return false }
        // A tap racing stop(): never light the torch on a stopped (or stopping) session.
        if on && (!device.isTorchAvailable || !session.isRunning) { return false }
        if !on && device.torchMode == .off { return false }
        do {
            try device.lockForConfiguration()
        } catch {
            return device.torchMode == .on
        }
        if on {
            // A little under full power: plenty for a sheet 30 cm away, less heat.
            try? device.setTorchModeOn(level: 0.8)
        } else if device.isTorchModeSupported(.off) {
            device.torchMode = .off
        }
        device.unlockForConfiguration()
        return device.torchMode == .on
    }

    /// Captures a still. `rotationAngle` comes from AVCaptureDevice.RotationCoordinator (horizon-level capture).
    func capturePhoto(rotationAngle: CGFloat) async throws -> Data {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data, Error>) in
            sessionQueue.async {
                guard self.isConfigured, self.session.isRunning else {
                    cont.resume(throwing: CameraError.unavailable)
                    return
                }
                let settings: AVCapturePhotoSettings
                if self.photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                    settings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
                } else {
                    settings = AVCapturePhotoSettings()
                }
                settings.photoQualityPrioritization = .balanced
                // 1.5: the depth map goes inside the photo file (HEIC auxiliary image), so the original we store carries
                // it and the editor reads it back with ImageIO. Only when the output is on for depth (1×; 0.5× turns it
                // off). Close up, iOS may move to the ultra-wide (macro): whether that photo still has depth is iOS's call.
                if self.photoOutput.isDepthDataDeliveryEnabled {
                    settings.isDepthDataDeliveryEnabled = true
                    settings.embedsDepthDataInPhoto = true
                    settings.isDepthDataFiltered = true
                }
                if let connection = self.photoOutput.connection(with: .video),
                   connection.isVideoRotationAngleSupported(rotationAngle) {
                    connection.videoRotationAngle = rotationAngle
                }
                let record = self.shutterRecord()
                self.lock.withLock {
                    self.pendingPhotos[settings.uniqueID] = cont
                    self.pendingRecords[settings.uniqueID] = record
                }
                self.photoOutput.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func configureIfNeeded() throws {
        guard !isConfigured else { return }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .photo
        // iPad Split View / Stage Manager (1.4.0): keep the camera running beside another app where supported.
        if session.isMultitaskingCameraAccessSupported {
            session.isMultitaskingCameraAccessEnabled = true
        }

        // Virtual multi-camera devices switch to the ultra-wide (macro) automatically when close to the paper.
        let device = AVCaptureDevice.default(.builtInTripleCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
            ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        guard let device else { throw CameraError.unavailable }
        let input = try AVCaptureDeviceInput(device: device)
        guard session.canAddInput(input) else { throw CameraError.cannotAddInput }
        session.addInput(input)

        if session.canAddOutput(photoOutput) {
            session.addOutput(photoOutput)
            photoOutput.maxPhotoQualityPrioritization = .quality
        }
        videoOutput.alwaysDiscardsLateVideoFrames = true
        videoOutput.setSampleBufferDelegate(self, queue: videoQueue)
        if session.canAddOutput(videoOutput) {
            session.addOutput(videoOutput)
        }
        self.device = device
        // Tap to focus: when the scene changes after a tap, iOS's own focus again (like the Camera app).
        subjectAreaObserver = NotificationCenter.default.addObserver(
            forName: AVCaptureDevice.subjectAreaDidChangeNotification, object: device, queue: nil
        ) { [weak self] _ in
            guard let self else { return }
            self.sessionQueue.async { self.resetTapFocus() }
        }
        let iso = Double(device.activeFormat.maxISO)
        lock.withLock { maxISO = iso }
        isConfigured = true
    }

    /// 1.5: depth (disparity) with each photo, embedded in the file, so the editor can tell a craft from a drawing and
    /// cut crafts out more completely. Its own configuration pass, after the preset has picked the active format and
    /// before the session runs (turning depth on in a running session briefly stalls the preview).
    ///
    /// Phones with a dual-wide / triple camera that deliver depth at 1× offer 0.5× / 1× (`DepthCapturePolicy.lensChoice`)
    /// and, since fix/v16-camera, open at 1× (zoom = the first switch-over factor), which turns depth on — set here,
    /// before the session runs, so opening costs no reconfiguration. With depth on iOS stays on the main lens, which
    /// can't focus as close: the camera watches the lens (`CloseFocusDetector`) and CameraModel moves to 0.5× by itself
    /// (zoom 1.0: iOS switches to the ultra-wide for close-ups; usually no depth). iPads, single-lens phones (SE, 16e)
    /// and anything without depth at 1× keep the camera's own view (zoom 1.0) and take photos exactly as before, with
    /// depth only where that view already allows it. TestFlight's 「相機改用 0.5 倍（測試用）」 makes a phone with the
    /// choice open at 0.5×, as 1.5.0 did.
    private func configureDepthIfNeeded(isPhone: Bool) {
        guard isConfigured, !depthConfigured, let device else { return }
        depthConfigured = true
        var status = CameraDepthStatus()
        status.device = device.deviceType.rawValue
        status.outputSupported = photoOutput.isDepthDataDeliverySupported
        let format = device.activeFormat
        status.hasDepthFormats = !format.supportedDepthDataFormats.isEmpty
        let ranges = format.supportedVideoZoomRangesForDepthDataDelivery.map { Double($0.lowerBound)...Double($0.upperBound) }
        status.zoomRanges = ranges
        let ultraWideBase = device.deviceType == .builtInTripleCamera || device.deviceType == .builtInDualWideCamera
        let zooms = DepthCapturePolicy.lensZooms(ultraWideBase: ultraWideBase,
                                                 switchOver: device.virtualDeviceSwitchOverVideoZoomFactors.map(\.doubleValue),
                                                 minZoom: Double(device.minAvailableVideoZoomFactor),
                                                 maxZoom: Double(device.maxAvailableVideoZoomFactor))
        lensZooms = DepthCapturePolicy.lensChoice(isPhone: isPhone, zooms: zooms, outputSupported: status.outputSupported,
                                                  hasDepthFormats: status.hasDepthFormats, zoomRanges: ranges)
        // fix/v16-camera: 1× too close moves the camera to 0.5× only where the ultra-wide focuses closer than the main lens.
        let ultraWide = device.constituentDevices.first { $0.deviceType == .builtInUltraWideCamera }
        let wide = device.constituentDevices.first { $0.deviceType == .builtInWideAngleCamera }
        status.ultraWideMinFocusMM = ultraWide?.minimumFocusDistance
        status.mainMinFocusMM = wide?.minimumFocusDistance
        status.autoSwitchHelps = lensZooms != nil && CloseUpLensSwitch.ultraWideFocusesCloser(
            ultraWideMinMM: ultraWide?.minimumFocusDistance,
            ultraWideAutoFocus: ultraWide?.isFocusModeSupported(.continuousAutoFocus) ?? false,
            mainMinMM: wide?.minimumFocusDistance)
        let helps = status.autoSwitchHelps
        lock.withLock { autoSwitchHelps = helps }
        if let choice = lensZooms {
            let testsUltraWide = Diagnostics.cameraStartsUltraWide
            let start = DepthCapturePolicy.startLens(testsUltraWide: testsUltraWide)
            if setZoom(choice.zoom(for: start), on: device) {
                lens = start
            } else {
                // The device refused the zoom: whatever it shows now.
                lens = abs(Double(device.videoZoomFactor) - choice.main) < 0.001 ? .main : .ultraWide
            }
            lensIsAutomatic = false
            status.ultraWideTest = lens == .ultraWide && testsUltraWide
        } else if let restore = DepthCapturePolicy.zoomToRestore(current: Double(device.videoZoomFactor)) {
            // No choice here, but the shared device may still have a zoom an earlier camera session gave it: back to the
            // camera's own view, as in 1.4.
            setZoom(restore, on: device)
        }
        lock.withLock { depthStatusValue = status }
        updateDepth()
    }

    /// sessionQueue only. 0.5× ⇄ 1×. Depth goes off BEFORE leaving 1×: with depth on, a virtual device only allows its
    /// depth zoom factors (Apple: setting another raises an exception when the ranges are fixed points like 2…2).
    /// The same path for the parent's tap and the automatic move to 0.5× (fix/v16-camera): one depth reconfiguration
    /// (the preview may hold still for a moment), then the zoom. Photos and taps wait their turn on this queue.
    private func switchLens(to want: CameraLens, automatic: Bool = false) {
        // The parent's tap (even one the device refuses) ends an automatic 0.5× as far as the test line is concerned.
        if !automatic {
            lensIsAutomatic = false
            lock.withLock { depthStatusValue.autoUltraWide = false }
        }
        guard isConfigured, session.isRunning, let device, let zooms = lensZooms, want != lens else { return }
        let began = CFAbsoluteTimeGetCurrent()
        // The depth reconfiguration may switch the flashlight off: put it back afterwards if it was on.
        let torchWasOn = device.hasTorch && device.torchMode == .on
        if want == .ultraWide, photoOutput.isDepthDataDeliveryEnabled {
            session.beginConfiguration()
            photoOutput.isDepthDataDeliveryEnabled = false
            session.commitConfiguration()
        }
        if setZoom(zooms.zoom(for: want), on: device) {
            lens = want
            lensIsAutomatic = automatic && want == .ultraWide
            resetTapFocus()     // the tapped point was on the other view
            // The outline smoothing would blend frames of the two views for a moment: start it afresh. So does the
            // 「太近了」 watch: 1× gets a fresh look (an old verdict must not send it straight back to 0.5×).
            videoQueue.async {
                self.smoothed = nil
                self.misses = 0
                self.previousRectangle = nil
                self.closeFocus.reset()
            }
        }
        lock.withLock { depthStatusValue.ultraWideTest = false }
        updateDepth()       // back at 1×: depth on again (the second reconfiguration of a switch to 1×)
        if torchWasOn && (device.torchMode != .on || !device.isTorchActive) {
            applyTorch(true)    // refused when the system can't light it now (overheated, in use): then it stays off
        }
        let ms = Int(((CFAbsoluteTimeGetCurrent() - began) * 1000).rounded())
        let automaticNow = lens == .ultraWide && lensIsAutomatic
        lock.withLock {
            depthStatusValue.lastSwitchMS = ms
            depthStatusValue.autoUltraWide = automaticNow
        }
    }

    /// sessionQueue only. Sets the zoom when the device allows it right now (its available range shrinks while depth
    /// is on); false when it doesn't — nothing is changed then, so no exception.
    @discardableResult
    private func setZoom(_ factor: Double, on device: AVCaptureDevice) -> Bool {
        let lo = device.minAvailableVideoZoomFactor, hi = device.maxAvailableVideoZoomFactor
        let z = CGFloat(factor)
        guard z >= 1, z >= lo - 0.001, z <= hi + 0.001 else { return false }
        if abs(device.videoZoomFactor - z) < 0.001 { return true }
        do {
            try device.lockForConfiguration()
        } catch {
            return false
        }
        device.videoZoomFactor = min(max(z, lo), hi)
        device.unlockForConfiguration()
        return true
    }

    /// sessionQueue only. Depth at the current zoom: on where the device delivers it, off elsewhere; records the status.
    private func updateDepth() {
        guard let device else { return }
        var status = lock.withLock { depthStatusValue }
        status.zoom = Double(device.videoZoomFactor)
        status.lens = lensZooms == nil ? nil : lens
        status.reason = DepthCapturePolicy.decide(outputSupported: status.outputSupported, hasDepthFormats: status.hasDepthFormats,
                                                  isVirtual: device.isVirtualDevice, zoomRanges: status.zoomRanges,
                                                  zoom: status.zoom)
        let want = status.reason == .enabled && photoOutput.isDepthDataDeliverySupported
        if photoOutput.isDepthDataDeliveryEnabled != want {
            session.beginConfiguration()
            photoOutput.isDepthDataDeliveryEnabled = want
            session.commitConfiguration()
        }
        status.enabled = photoOutput.isDepthDataDeliveryEnabled
        status.switching = Self.switchingName(device.activePrimaryConstituentDeviceSwitchingBehavior)
        let decided = status
        let watch = lensZooms != nil && lens == .main
        lock.withLock {
            depthStatusValue = decided
            watchesFocus = watch
        }
    }

    /// sessionQueue only: the camera's state as the shutter is pressed (completed with the photo in the delegate).
    private func shutterRecord() -> CaptureRecord {
        var r = CaptureRecord()
        guard let device else { return r }
        r.virtualDevice = device.deviceType.rawValue
        r.constituentAtShutter = device.activePrimaryConstituent?.deviceType.rawValue
        r.switching = Self.switchingName(device.activePrimaryConstituentDeviceSwitchingBehavior)
        r.zoom = Double(device.videoZoomFactor)
        r.lens = lensZooms == nil ? nil : lens.rawValue
        r.autoUltraWide = lensZooms != nil && lens == .ultraWide && lensIsAutomatic ? true : nil
        r.depthRequested = photoOutput.isDepthDataDeliveryEnabled
        let optics = device.activePrimaryConstituent ?? device
        r.lensPosition = Double(optics.lensPosition)
        r.focusMode = Self.focusModeName(optics.focusMode)
        r.adjustingFocus = optics.isAdjustingFocus
        r.tapFocus = tapFocused ? true : nil
        r.minimumFocusDistanceMM = optics.minimumFocusDistance
        r.iso = Double(optics.iso)
        let t = optics.exposureDuration.seconds
        r.exposureSeconds = t.isFinite ? t : nil
        r.torchOn = device.torchMode == .on
        return r
    }

    private static func focusModeName(_ m: AVCaptureDevice.FocusMode) -> String {
        switch m {
        case .locked: return "locked"
        case .autoFocus: return "auto"
        case .continuousAutoFocus: return "continuous"
        @unknown default: return "\(m.rawValue)"
        }
    }

    private static func switchingName(_ b: AVCaptureDevice.PrimaryConstituentDeviceSwitchingBehavior) -> String {
        switch b {
        case .unsupported: return "unsupported"
        case .auto: return "auto"
        case .restricted: return "restricted"
        case .locked: return "locked"
        @unknown default: return "\(b.rawValue)"
        }
    }
}

extension CameraController: AVCaptureVideoDataOutputSampleBufferDelegate {
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastDetection > 0.12 else { return }   // ~8 analyses per second is plenty
        lastDetection = now
        let (enabled, handler, light, isoMax, watchFocus, switchHelps) = lock.withLock {
            (detectionEnabled, quadHandler, lightHandler, maxISO, watchesFocus, autoSwitchHelps)
        }
        guard let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        // 1.2.2 low light (drawings and crafts; cheap: frame metadata + a sparse luma sample).
        if let light {
            let sample = lowLightSample(sampleBuffer, pixelBuffer: pixelBuffer, maxISO: isoMax)
            var status = CameraLightStatus(isDim: lowLight.update(sample, now: now))
            if let device, device.hasTorch {
                status.torchActive = device.isTorchActive
                status.torchAvailable = device.isTorchAvailable
            }
            // fix/kind-realdata: at 1× the main lens can't focus as close as the ultra-wide (macro) iOS uses at 0.5×.
            if watchFocus, let device {
                let optics = device.activePrimaryConstituent ?? device
                status.tooClose = closeFocus.update(lensPosition: optics.lensPosition, adjusting: optics.isAdjustingFocus,
                                                    now: now)
                // fix/v16-camera: the automatic move to 0.5× only when the lens is really near and 0.5× focuses closer.
                status.tooCloseSwitches = status.tooClose && closeFocus.switchesLens && switchHelps
            } else {
                closeFocus.reset()   // not at 1×: start fresh, so coming back to 1× doesn't inherit old timers
            }
            lock.withLock { lastTooClose = status.tooClose }
            if status != lastLight {
                lastLight = status
                light(status)
            }
        }

        guard enabled, let handler else { return }
        let width = Double(CVPixelBufferGetWidth(pixelBuffer)), height = Double(CVPixelBufferGetHeight(pixelBuffer))
        let aspect = height > 0 ? width / height : 4.0 / 3.0

        // Classic VN API on purpose: synchronous on this queue, no Sendable hops for the pixel buffer.
        let request = VNDetectDocumentSegmentationRequest()
        let requestHandler = VNImageRequestHandler(cvPixelBuffer: pixelBuffer, orientation: .up, options: [:])
        try? requestHandler.perform([request])

        var document: (quad: Quad, confidence: Double)?
        if let obs = request.results?.first, let q = Self.deviceQuad(obs) {
            document = (q, Double(obs.confidence))
        }
        // 1.2.2: the rectangle detector only when the document detector is unsure (dim light, white on white), and
        // at most every 0.3 s (heat).
        var rectangles: [(quad: Quad, confidence: Double)] = []
        let runRectangles = LivePaperPicker.wantsRectangles(documentConfidence: document?.confidence, now: now,
                                                           lastRectangles: lastRectangles)
        if runRectangles {
            lastRectangles = now
            let rect = VisionPaths.sheetRectanglesRequest()
            try? requestHandler.perform([rect])
            for o in rect.results ?? [] {
                if let q = Self.deviceQuad(o) { rectangles.append((quad: q, confidence: Double(o.confidence))) }
            }
        }
        let picked = LivePaperPicker.pick(document: document, rectangles: rectangles,
                                          previousRectangle: previousRectangle, imageAspect: aspect)
        if runRectangles {
            previousRectangle = rectangles.filter { $0.quad.isPlausible }.max { $0.confidence < $1.confidence }?.quad
        }
        // Between rectangle passes a rectangle-only outline is held by the smoothing below (3 misses ≈ 0.36 s).
        if let picked {
            let found = picked.points.map { CGPoint(x: $0.x, y: $0.y) }
            misses = 0
            if let prev = smoothed, prev.count == 4 {
                smoothed = zip(prev, found).map { p, n in CGPoint(x: p.x * 0.5 + n.x * 0.5, y: p.y * 0.5 + n.y * 0.5) }
            } else {
                smoothed = found
            }
        } else {
            misses += 1
            if misses >= 3 { smoothed = nil }
        }
        handler(smoothed.map { LiveQuad(points: $0) })
    }

    /// Vision: normalized, lower-left origin, in buffer (= sensor) orientation → device points (top-left origin).
    private static func deviceQuad(_ o: VNRectangleObservation) -> Quad? {
        let pts = [o.topLeft, o.topRight, o.bottomRight, o.bottomLeft].map { NormPoint(x: Double($0.x), y: 1 - Double($0.y)) }
        return CornerOrdering.order(pts)
    }

    /// Frame metadata (EXIF BrightnessValue / ISO / exposure), the device's ISO range, and a sparse mean luma.
    private func lowLightSample(_ sampleBuffer: CMSampleBuffer, pixelBuffer: CVPixelBuffer, maxISO: Double) -> LowLightSample {
        var s = LowLightSample()
        if let exif = CMGetAttachment(sampleBuffer, key: kCGImagePropertyExifDictionary, attachmentModeOut: nil) as? [String: Any] {
            s.brightnessValue = (exif[kCGImagePropertyExifBrightnessValue as String] as? NSNumber)?.doubleValue
            s.exposureSeconds = (exif[kCGImagePropertyExifExposureTime as String] as? NSNumber)?.doubleValue
            s.iso = (exif[kCGImagePropertyExifISOSpeedRatings as String] as? [NSNumber])?.first?.doubleValue
        }
        if s.iso == nil, let device {
            s.iso = Double(device.iso)
            let t = device.exposureDuration.seconds
            if t.isFinite, t > 0 { s.exposureSeconds = t }
        }
        if let iso = s.iso, maxISO > 0 { s.isoRatio = iso / maxISO }
        s.meanLuma = LumaSampler.mean(pixelBuffer)
        return s
    }
}

/// Mean luma of a camera frame from a sparse 24 × 18 grid (bi-planar YUV: the Y plane; BGRA: weighted RGB).
enum LumaSampler {
    static func mean(_ pb: CVPixelBuffer) -> Double? {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        let format = CVPixelBufferGetPixelFormatType(pb)
        let planar = CVPixelBufferIsPlanar(pb)
        let isBGRA = !planar && format == kCVPixelFormatType_32BGRA
        guard planar || isBGRA else { return nil }
        let w = planar ? CVPixelBufferGetWidthOfPlane(pb, 0) : CVPixelBufferGetWidth(pb)
        let h = planar ? CVPixelBufferGetHeightOfPlane(pb, 0) : CVPixelBufferGetHeight(pb)
        let bpr = planar ? CVPixelBufferGetBytesPerRowOfPlane(pb, 0) : CVPixelBufferGetBytesPerRow(pb)
        let rawBase = planar ? CVPixelBufferGetBaseAddressOfPlane(pb, 0) : CVPixelBufferGetBaseAddress(pb)
        guard w > 0, h > 0, let rawBase else { return nil }
        let bytes = rawBase.assumingMemoryBound(to: UInt8.self)
        var sum = 0.0, n = 0
        for gy in 0..<18 {
            let y = (gy * 2 + 1) * h / 36
            for gx in 0..<24 {
                let x = (gx * 2 + 1) * w / 48
                if planar {
                    sum += Double(bytes[y * bpr + x])
                } else {
                    let i = y * bpr + x * 4
                    sum += 0.114 * Double(bytes[i]) + 0.587 * Double(bytes[i + 1]) + 0.299 * Double(bytes[i + 2])
                }
                n += 1
            }
        }
        guard n > 0 else { return nil }
        let mean = sum / Double(n)
        // Video-range YUV: 16…235 → 0…255.
        if planar && format == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange {
            return ((mean - 16) * 255 / 219).clamped(0, 255)
        }
        return mean
    }
}

extension CameraController: AVCapturePhotoCaptureDelegate {
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let id = photo.resolvedSettings.uniqueID
        let hadDepth = photo.depthData != nil
        // fix/kind-realdata: which constituent camera really took it (1× may have become the ultra-wide for a close-up).
        let source = photo.sourceDeviceType?.rawValue
        var details = CaptureRecord()
        details.sourceDevice = source
        details.depthInPhoto = hadDepth
        if let d = photo.depthData {
            details.depthType = DepthReader.typeName(d.depthDataType)
            details.depthSize = "\(CVPixelBufferGetWidth(d.depthDataMap))×\(CVPixelBufferGetHeight(d.depthDataMap))"
            details.depthAccuracy = d.depthDataAccuracy == .absolute ? "absolute" : "relative"
            details.depthQuality = d.depthDataQuality == .high ? "high" : "low"
            details.depthFiltered = d.isDepthDataFiltered
            details.depthFocal = DepthReader.focalOverLongSide(d)
        }
        let dims = photo.resolvedSettings.photoDimensions
        details.photoSize = "\(dims.width)×\(dims.height)"
        let cont: CheckedContinuation<Data, Error>? = lock.withLock {
            depthStatusValue.lastPhotoDepth = hadDepth   // diagnostics: did this one really carry depth (macro, 0.5×)?
            depthStatusValue.lastPhotoLens = source
            var record = pendingRecords.removeValue(forKey: id) ?? CaptureRecord()
            record.sourceDevice = details.sourceDevice
            record.depthInPhoto = details.depthInPhoto
            record.depthType = details.depthType
            record.depthSize = details.depthSize
            record.depthAccuracy = details.depthAccuracy
            record.depthQuality = details.depthQuality
            record.depthFiltered = details.depthFiltered
            record.depthFocal = details.depthFocal
            record.photoSize = details.photoSize
            record.tooCloseHint = lastTooClose
            lastRecord = record
            return pendingPhotos.removeValue(forKey: id)
        }
        if let error {
            cont?.resume(throwing: error)
        } else if let data = photo.fileDataRepresentation() {
            cont?.resume(returning: data)
        } else {
            cont?.resume(throwing: CameraError.noPhotoData)
        }
    }
}
