import CoreGraphics
import Foundation
import Testing
import UIKit
@testable import FridgeMuseum

/// fix/tap-focus: the owner asked to focus by tapping the camera preview. The focus itself only runs on a real camera
/// (checked on the device); these cover what the simulator can: the preview takes taps, a camera that isn't running
/// ignores them, and the TestFlight capture log records a tapped focus without breaking older logs.
struct TapFocusTests {
    @MainActor @Test func previewTakesTaps() {
        let view = PreviewUIView(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        #expect(view.gestureRecognizers?.contains { $0 is UITapGestureRecognizer } == true)
        // the square is only drawn on top: it never takes a tap itself
        #expect(view.subviews.allSatisfy { !$0.isUserInteractionEnabled })
    }

    @MainActor @Test func aCameraThatIsNotRunningIgnoresTheTap() {
        let model = CameraModel()
        #expect(!model.focus(at: CGPoint(x: 0.5, y: 0.5)))
    }

    @Test func captureLogShowsATappedFocus() throws {
        var r = CaptureRecord()
        r.date = Date(timeIntervalSinceReferenceDate: 2000)
        #expect(!r.summary.contains("tap focus"))
        r.tapFocus = true
        #expect(r.summary.contains("tap focus"))
        let back = try JSONDecoder().decode(CaptureRecord.self, from: JSONEncoder().encode(r))
        #expect(back == r)
    }

    @Test func olderCaptureLogsStillDecode() throws {
        var r = CaptureRecord()
        r.date = Date(timeIntervalSinceReferenceDate: 3000)
        r.focusMode = "continuous"
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(r)) as? [String: Any])
        json.removeValue(forKey: "tapFocus")
        let back = try JSONDecoder().decode(CaptureRecord.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(back.tapFocus == nil)
        #expect(back.focusMode == "continuous")
    }
}
