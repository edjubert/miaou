import Foundation
import Combine
import AppKit

/// What the menu bar label shows.
enum BarMode: String, CaseIterable, Identifiable {
    case cost
    case percent
    case both
    /// Icon only: no text next to it, the icon is forced on.
    case none

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cost: return L10n.t("barMode.cost")
        case .percent: return L10n.t("barMode.percent")
        case .both: return L10n.t("barMode.both")
        case .none: return L10n.t("barMode.none")
        }
    }
}

/// Menu bar label computation, pure and testable.
enum BarTitle {
    static func text(_ mode: BarMode, dashboard: DashboardReport?) -> String {
        guard let d = dashboard else { return "…" }
        let status = d.budgetStatus
        let effective = status.budget.effectiveUsd
        let used = status.usedUsd

        let pct: String? = used.flatMap { u in
            effective.flatMap { e in
                e > 0 ? String(format: "%.0f%%", u / e * 100) : nil
            }
        }
        let cost: String? = used.map { String(format: "%.2f %@", $0, d.currency) }
        let tokens = formatTokens(Double(status.usedTokens))

        let base: String
        switch mode {
        case .none:
            base = ""
        case .percent:
            base = pct ?? tokens
        case .cost:
            base = cost ?? tokens
        case .both:
            switch (cost, pct) {
            case (let c?, let p?):
                base = "\(c) (\(p))"
            case (let c?, nil):
                base = c
            case (nil, let p?):
                base = p
            case (nil, nil):
                base = tokens
            }
        }
        return base
    }
}

/// Validation for the Console month cost entered in the menu.
enum ConsoleCost {
    /// Accept both decimal separators, including when the UI is in French.
    static func parse(_ text: String) -> Double? {
        let normalized = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let cost = Double(normalized), cost.isFinite, cost >= 0 else { return nil }
        return cost
    }
}

/// Polls miaou and publishes the values shown in the menu bar.
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published private(set) var dashboard: DashboardReport?
    @Published private(set) var lastError: String?
    @Published private(set) var lastRefresh: Date?

    private var timer: AnyCancellable?
    private var activityTimer: AnyCancellable?
    private var activityInFlight = false
    private var activity = SessionActivity(forcedIdleTokens:
        UserDefaults.standard.dictionary(forKey: "forcedIdleSessions") as? [String: String] ?? [:])
    private let widgetPublisher = MiaouWidgetPublisher()
    private let widgetWrites = DispatchQueue(label: "miaou.widget-writes", qos: .utility)

    /// Watcher on Vibe's active-session lock directory, so a session
    /// starting or stopping refreshes the icon immediately instead of
    /// waiting for the next poll tick.
    private var lockWatcher: DispatchSourceFileSystemObject?
    private var watcherRefresh: AnyCancellable?

    var pollInterval: TimeInterval = 60

    private init() {
        refresh()
        timer = Timer.publish(every: pollInterval, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refresh() }
        // ACP keeps its lease between prompts, so lock directory events alone
        // cannot report a turn starting or ending.
        activityTimer = Timer.publish(every: 2, on: .main, in: .common)
            .autoconnect()
            .sink { [weak self] _ in self?.refreshActivity() }
    }

    func refresh() {
        watchSessionLocks()
        refreshActivity()
        // The CLI subprocess blocks for its whole run. Never run it on the
        // main thread: the lock watcher fires exactly when a session ends
        // (when the pet freezes), and a slow `miaou dashboard` would hang
        // the menu bar for the duration of the call.
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            do {
                let dashboard = try MiaouCLI.dashboard()
                DispatchQueue.main.async {
                    self.recordActivity(ActivityReport(
                        generatedAtMs: dashboard.generatedAtMs, active: dashboard.active))
                    self.dashboard = self.activity.applying(to: dashboard)
                    self.lastError = nil
                    self.lastRefresh = Date()
                    self.publishWidget()
                }
            } catch {
                DispatchQueue.main.async {
                    self.lastError = Self.describe(error)
                }
            }
        }
    }

    private func refreshActivity() {
        guard !activityInFlight else { return }
        activityInFlight = true
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self else { return }
            let result = Result { try MiaouCLI.activity() }
            DispatchQueue.main.async {
                self.activityInFlight = false
                switch result {
                case .success(let report):
                    self.recordActivity(report)
                    guard let dashboard = self.dashboard,
                          let updated = self.activity.dashboardIfActivityChanged(dashboard) else { return }
                    self.dashboard = updated
                    self.publishWidget()
                case .failure(let error):
                    let message = Self.describe(error)
                    if self.lastError != message { self.lastError = message }
                }
            }
        }
    }

    private func recordActivity(_ report: ActivityReport) {
        let previous = activity.forcedIdleTokens
        activity.record(report)
        if previous != activity.forcedIdleTokens {
            saveForcedIdleSessions()
        }
    }

    var hasForcedIdleSessions: Bool { !activity.forcedIdleTokens.isEmpty }

    /// Reset Miaou's activity for this turn without touching Vibe's lease,
    /// journal or process. A new prompt restores detection automatically.
    func forceIdle(_ session: ActiveSessionReport) {
        activity.forceIdle(session)
        saveForcedIdleSessions()
        applyActivity()
    }

    func restoreAutomaticDetection() {
        activity.restoreAutomaticDetection()
        saveForcedIdleSessions()
        applyActivity()
        refresh()
    }

    private func saveForcedIdleSessions() {
        UserDefaults.standard.set(activity.forcedIdleTokens, forKey: "forcedIdleSessions")
    }

    private func applyActivity() {
        guard let dashboard else { return }
        self.dashboard = activity.applying(to: dashboard)
        publishWidget()
    }

    func publishWidget() {
        guard let dashboard else { return }
        let language = UserDefaults.standard.string(forKey: "language") ?? "system"
        // Keep writes and timeline reload decisions ordered without making
        // the main run loop wait for the shared container's filesystem.
        widgetWrites.async { [widgetPublisher] in
            widgetPublisher.publish(dashboard, language: language)
        }
    }

    /// Short label in the menu bar for the selected display mode.
    func barTitle(mode: BarMode) -> String {
        BarTitle.text(mode, dashboard: dashboard)
    }

    /// Whether a task is currently running in a Vibe session.
    var hasLiveSessions: Bool {
        dashboard?.liveSessions.isEmpty == false
    }

    /// True when Vibe's active model is Le Chonk (mistral-large-4): the
    /// pets then show the big cat, like the Vibe CLI banner.
    var isChonkModel: Bool {
        dashboard?.activeModel?.isChonk ?? false
    }

    /// Watch `logs/session/active` for lock files appearing or going away.
    /// Mirrors the CLI's VIBE_HOME resolution. The directory is created by
    /// Vibe, so a failed open is retried on every refresh.
    private func watchSessionLocks() {
        guard lockWatcher == nil else { return }
        let home = ProcessInfo.processInfo.environment["VIBE_HOME"]
            ?? NSHomeDirectory() + "/.vibe"
        let dir = URL(fileURLWithPath: home)
            .appendingPathComponent("logs/session/active")
        let fd = open(dir.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )
        source.setEventHandler { [weak self] in
            self?.scheduleWatcherRefresh()
        }
        source.setCancelHandler { close(fd) }
        source.resume()
        lockWatcher = source
    }

    /// Lock changes come in bursts: one dashboard run per burst.
    private func scheduleWatcherRefresh() {
        watcherRefresh?.cancel()
        watcherRefresh = Just(())
            .delay(for: .seconds(1), scheduler: DispatchQueue.main)
            .sink { [weak self] _ in self?.refresh() }
    }

    private static func describe(_ error: Error) -> String {
        switch error {
        case MiaouError.processFailed(let code):
            return L10n.t("error.exited", code)
        case MiaouError.badJSON:
            return L10n.t("error.bad_json")
        case MiaouError.invalidAnchorCost:
            return L10n.t("error.invalid_anchor_cost")
        default:
            return error.localizedDescription
        }
    }
}

func formatTokens(_ value: Double) -> String {
    let units: [(Double, String)] = [(1_000_000_000, "B"), (1_000_000, "M"), (1_000, "k")]
    for (divisor, suffix) in units where value >= divisor {
        return String(format: "%.1f%@", value / divisor, suffix)
    }
    return String(format: "%.0f", value)
}

/// "2026-10" formatted as a localized month title; unknown keys pass
/// through.
func monthTitle(_ ym: String) -> String {
    let parser = DateFormatter()
    parser.locale = Locale(identifier: "en_US_POSIX")
    parser.dateFormat = "yyyy-MM"
    guard let date = parser.date(from: ym) else { return ym }
    let formatter = DateFormatter()
    formatter.locale = L10n.locale
    formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
    let raw = formatter.string(from: date)
    return raw.prefix(1).uppercased() + raw.dropFirst()
}
