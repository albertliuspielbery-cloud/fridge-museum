import Foundation

/// fix/kind-realdata (測試工具 only): how each photo was taken (`CaptureRecord`, from the camera), kept per artwork in a
/// small JSON file so the editor's diagnostics card and its export can show which constituent camera really took it,
/// the zoom, depth and focus. Written only while the TestFlight / Debug test tools are on (an App Store install writes
/// nothing), at most `limit` entries (newest kept); cleared when the tools are turned off. Not synced, not in the data
/// model. The photo's own EXIF lens line (`PhotoInfo`) is there for every photo, with or without this log.
@MainActor
enum CaptureLog {
    static let limit = 80

    private static var cache: [String: CaptureRecord]?

    private static var fileURL: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base.appendingPathComponent("Diagnostics", isDirectory: true).appendingPathComponent("captures.json")
    }

    /// Records how `artworkID` was taken (test tools on only).
    static func save(_ record: CaptureRecord, for artworkID: UUID) {
        guard Diagnostics.isEnabled, !DemoMode.isActive else { return }
        var all = load()
        all[artworkID.uuidString] = record
        if all.count > limit {
            let keep = all.sorted { $0.value.date > $1.value.date }.prefix(limit)
            all = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        cache = all
        write(all)
    }

    static func record(for artworkID: UUID) -> CaptureRecord? {
        load()[artworkID.uuidString]
    }

    static func clear() {
        cache = [:]
        if let url = fileURL { try? FileManager.default.removeItem(at: url) }
    }

    private static func load() -> [String: CaptureRecord] {
        if let cache { return cache }
        var all: [String: CaptureRecord] = [:]
        if let url = fileURL, let data = try? Data(contentsOf: url) {
            all = (try? JSONDecoder().decode([String: CaptureRecord].self, from: data)) ?? [:]
        }
        cache = all
        return all
    }

    private static func write(_ all: [String: CaptureRecord]) {
        guard let url = fileURL, let data = try? JSONEncoder().encode(all) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }
}
