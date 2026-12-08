import Foundation
import StoreKit

/// 1.5 測試工具: hidden switches for the owner's real-device test rounds. Only TestFlight (StoreKit's sandbox
/// environment) and Debug builds can turn them on: 設定 › 關於 › tap「版本」7 times. An App Store install never shows
/// them, and clears them at launch if a TestFlight build left them on (same app data after the store update).
enum Diagnostics {
    static let enabledKey = "diagnostics.enabled"
    /// Editor: the flat-vs-craft scores card; camera: the depth line.
    static let kindScoresKey = "diagnostics.kindScores"
    /// Camera: put a multi-lens iPhone on its 1× main lens (where depth is available). Applies when the camera opens.
    static let mainLensKey = "diagnostics.cameraMainLens"

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }
    static var showsKindScores: Bool { isEnabled && UserDefaults.standard.bool(forKey: kindScoresKey) }
    /// Read by CameraController on its session queue (UserDefaults is thread-safe).
    static var cameraUsesMainLens: Bool { isEnabled && UserDefaults.standard.bool(forKey: mainLensKey) }

    static var isDebugBuild: Bool {
        #if DEBUG
        return true
        #else
        return false
        #endif
    }

    /// A Debug build, or an install from TestFlight (or Xcode): StoreKit's app transaction is not in production.
    @MainActor
    static func isAllowed() async -> Bool {
        if isDebugBuild { return true }
        guard let result = try? await AppTransaction.shared else { return false }
        let environment: AppStore.Environment
        switch result {
        case .verified(let transaction): environment = transaction.environment
        case .unverified(let transaction, _): environment = transaction.environment
        }
        return environment == .sandbox || environment == .xcode
    }

    /// Turns the tools on (the scores card starts on, the camera test off).
    @MainActor
    static func enable() {
        let defaults = UserDefaults.standard
        defaults.set(true, forKey: enabledKey)
        if defaults.object(forKey: kindScoresKey) == nil { defaults.set(true, forKey: kindScoresKey) }
    }

    @MainActor
    static func disable() {
        let defaults = UserDefaults.standard
        for key in [enabledKey, kindScoresKey, mainLensKey] { defaults.removeObject(forKey: key) }
    }

    /// At launch: only asks StoreKit when the tools are on, so App Store users who never saw them pay nothing.
    @MainActor
    static func revokeIfNotAllowed() async {
        guard isEnabled, !DemoMode.isActive else { return }
        if !(await isAllowed()) { disable() }
    }
}
