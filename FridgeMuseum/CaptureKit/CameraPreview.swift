import AVFoundation
import SwiftUI
import UIKit

/// UIView backed by an AVCaptureVideoPreviewLayer, with the live paper outline drawn on top. A tap focuses there
/// (fix/tap-focus) and shows a short-lived focus square, like the Camera app.
final class PreviewUIView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        // layerClass guarantees the type.
        layer as! AVCaptureVideoPreviewLayer
    }

    private let outline = CAShapeLayer()
    private var lastQuad: LiveQuad?
    /// Tap to focus: the tapped point in capture-device coordinates → whether the camera focuses there.
    var onTapFocus: (@MainActor (CGPoint) -> Bool)?
    private let focusSquare = UIView()
    private var lastLens: CameraLens?
    static let focusSquareSide: CGFloat = 76

    override init(frame: CGRect) {
        super.init(frame: frame)
        previewLayer.videoGravity = .resizeAspectFill
        outline.fillColor = UIColor(red: 0.18, green: 0.36, blue: 1, alpha: 0.18).cgColor
        outline.strokeColor = UIColor.white.cgColor
        outline.lineWidth = 3
        outline.lineJoin = .round
        outline.shadowColor = UIColor.black.cgColor
        outline.shadowOpacity = 0.35
        outline.shadowRadius = 3
        outline.shadowOffset = .zero
        layer.addSublayer(outline)

        // Brand yellow with a soft dark shadow, so it still shows on a white sheet.
        focusSquare.bounds = CGRect(x: 0, y: 0, width: Self.focusSquareSide, height: Self.focusSquareSide)
        // The camera screen is always dark: resolve the dark variant once (a cgColor doesn't follow trait changes).
        focusSquare.layer.borderColor = UIColor(Palette.yellow)
            .resolvedColor(with: UITraitCollection(userInterfaceStyle: .dark)).cgColor
        focusSquare.layer.borderWidth = 2
        focusSquare.layer.cornerRadius = 8
        focusSquare.layer.cornerCurve = .continuous
        focusSquare.layer.shadowColor = UIColor.black.cgColor
        focusSquare.layer.shadowOpacity = 0.45
        focusSquare.layer.shadowRadius = 2.5
        focusSquare.layer.shadowOffset = .zero
        focusSquare.alpha = 0
        focusSquare.isUserInteractionEnabled = false
        focusSquare.isAccessibilityElement = false
        addSubview(focusSquare)
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped(_:))))
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) is not used")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        outline.frame = bounds
        show(lastQuad)
    }

    @objc private func tapped(_ gesture: UITapGestureRecognizer) {
        guard gesture.state == .ended else { return }
        let point = gesture.location(in: self)
        // The view's own layer is the preview layer: view points are layer points.
        let devicePoint = previewLayer.captureDevicePointConverted(fromLayerPoint: point)
        guard onTapFocus?(devicePoint) == true else { return }
        showFocusSquare(at: point)
    }

    /// Pops in at the tapped point, stays a moment, fades (no pop with Reduce Motion).
    private func showFocusSquare(at point: CGPoint) {
        focusSquare.layer.removeAllAnimations()
        // Whole square on screen (corners, the Dynamic Island).
        let half = Self.focusSquareSide / 2
        let box = bounds.insetBy(dx: min(half, bounds.width / 2), dy: min(half, bounds.height / 2))
        focusSquare.center = CGPoint(x: min(max(point.x, box.minX), box.maxX), y: min(max(point.y, box.minY), box.maxY))
        let still = UIAccessibility.isReduceMotionEnabled
        focusSquare.transform = still ? .identity : CGAffineTransform(scaleX: 1.35, y: 1.35)
        focusSquare.alpha = 1
        if !still {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseOut]) {
                self.focusSquare.transform = .identity
            }
        }
        UIView.animate(withDuration: 0.35, delay: 1.3, options: [.curveEaseIn]) {
            self.focusSquare.alpha = 0
        }
    }

    /// 0.5× ⇄ 1× resets the focus: the square goes at once.
    func show(lens: CameraLens?) {
        guard lens != lastLens else { return }
        lastLens = lens
        focusSquare.layer.removeAllAnimations()
        focusSquare.alpha = 0
    }

    func show(_ quad: LiveQuad?) {
        lastQuad = quad
        guard let quad, quad.points.count == 4 else {
            outline.path = nil
            return
        }
        let pts = quad.points.map { previewLayer.layerPointConverted(fromCaptureDevicePoint: $0) }
        let path = UIBezierPath()
        path.move(to: pts[0])
        for p in pts.dropFirst() { path.addLine(to: p) }
        path.close()
        outline.path = path.cgPath
    }
}

struct CameraPreview: UIViewRepresentable {
    let model: CameraModel
    /// Passed explicitly so SwiftUI re-runs updateUIView when it changes.
    let quad: LiveQuad?
    /// 0.5× / 1× (nil: no choice); a switch clears the focus square.
    let lens: CameraLens?

    func makeUIView(context: Context) -> PreviewUIView {
        let view = PreviewUIView(frame: .zero)
        view.previewLayer.session = model.controller.session
        model.attach(previewLayer: view.previewLayer)
        view.onTapFocus = { [weak model] point in model?.focus(at: point) ?? false }
        return view
    }

    func updateUIView(_ uiView: PreviewUIView, context: Context) {
        uiView.show(quad)
        uiView.show(lens: lens)
    }
}
