import Foundation

/// The snow counters' home: in-memory totals, persisted to a JSON file in
/// the app's config directory. Deliberately not UserDefaults. The snow
/// loop flushes every couple of seconds, and every UserDefaults write
/// posts `didChangeNotification`, which both decoration controllers
/// observe to re-read their whole settings and run an extra animation
/// tick. That periodic main-thread burst showed up as stutters in the
/// snow. A file write touches no notification channel but this store's
/// own, which only the settings window observes.
final class SnowStatsStore {
    static let shared = SnowStatsStore()

    /// Posted on the default center after every change. Nothing in the
    /// animation loop observes it.
    static let didChange = Notification.Name("miaou.snowStats.didChange")

    struct Totals: Codable, Equatable {
        var catMeters = 0.0
        var pointerMeters = 0.0
        var autoMeters = 0.0
        var fallenCm = 0.0
    }

    private(set) var totals = Totals()
    private let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL = fileURL ?? Self.defaultFileURL
        totals = Self.read(from: self.fileURL)
    }

    static var defaultFileURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config/miaou/snow-stats.json")
    }

    /// Adds one field's delta, converted at its screen's own scale: meters
    /// of bank cleared, centimeters of snow fallen. Main thread only, so
    /// the read-modify-write cannot race another panel.
    func add(_ delta: SnowStats.Delta, scale: Double) {
        guard !delta.isEmpty else { return }
        totals.catMeters += Double(delta.cat) * scale
        totals.pointerMeters += Double(delta.pointer) * scale
        totals.autoMeters += Double(delta.automatic) * scale
        totals.fallenCm += Double(delta.fallen) * scale * 100
        persist()
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    func reset() {
        totals = Totals()
        persist()
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    private func persist() {
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(totals) else { return }
        try? data.write(to: fileURL, options: .atomic)
    }

    private static func read(from url: URL) -> Totals {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(Totals.self, from: data)
        else { return Totals() }
        return decoded
    }
}
