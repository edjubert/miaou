import AppKit
import Foundation
import Combine

/// A published Miaou release, reduced to what the update UI needs.
struct UpdateRelease: Equatable {
    /// Tag as published on GitHub, e.g. "v0.7.0".
    let tag: String
    /// Tag without its "v", e.g. "0.7.0": what the UI shows.
    let version: String
    /// Release page, opened when the app cannot replace itself.
    let url: URL
    /// The app archive published with the release. Nil when the release
    /// carries none: the UI falls back to the release page.
    var archiveURL: URL? = nil
}

/// Conclusion of one check. The installed version travels with it so the
/// UI can explain itself without asking the checker again.
enum UpdateOutcome: Equatable {
    case upToDate(installed: String)
    case available(installed: String, release: UpdateRelease)
    /// The installed build carries no comparable version (`swift run`
    /// reports "dev"): there is nothing to compare against.
    case unknown(installed: String)
}

enum UpdateFailure: Error, Equatable {
    /// The API answered outside 2xx (rate limit, proxy, outage).
    case httpStatus(Int)
    /// The payload lacks the fields a check needs.
    case malformedPayload
    case transport(String)
}

/// Numeric dotted version compared component by component, missing
/// components read as zero ("1.0" == "1.0.0"). A leading "v" and a
/// pre-release suffix are ignored: GitHub's `latest` endpoint never
/// returns a prerelease.
struct SemanticVersion: Equatable, Comparable {
    let components: [Int]

    init?(_ raw: String) {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        if let suffix = text.firstIndex(of: "-") {
            text = String(text[text.startIndex..<suffix])
        }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        var components: [Int] = []
        for part in parts {
            guard !part.isEmpty,
                  part.allSatisfy(\.isNumber),
                  let value = Int(part) else { return nil }
            components.append(value)
        }
        self.components = components
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        lhs.compared(to: rhs) == .orderedAscending
    }

    static func == (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        lhs.compared(to: rhs) == .orderedSame
    }

    /// Missing trailing components read as zero, so "1.0" and "1.0.0"
    /// are the same version, and equality agrees with the ordering.
    private func compared(to other: SemanticVersion) -> ComparisonResult {
        let count = max(components.count, other.components.count)
        for index in 0..<count {
            let left = index < components.count ? components[index] : 0
            let right = index < other.components.count ? other.components[index] : 0
            if left != right { return left < right ? .orderedAscending : .orderedDescending }
        }
        return .orderedSame
    }
}

/// GitHub's public releases endpoint, the app's only outbound request.
enum UpdateFeed {
    static let releasesURL = URL(string: "https://api.github.com/repos/edjubert/miaou/releases/latest")!

    /// Decode `GET /repos/edjubert/miaou/releases/latest`.
    static func release(fromJSON data: Data) throws -> UpdateRelease {
        struct Asset: Decodable {
            let name: String
            let browserDownloadUrl: String
        }
        struct Payload: Decodable {
            let tagName: String
            let htmlUrl: String?
            /// Releases published by hand may carry no asset at all.
            let assets: [Asset]?
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        guard let payload = try? decoder.decode(Payload.self, from: data),
              SemanticVersion(payload.tagName) != nil,
              let page = payload.htmlUrl.flatMap(URL.init(string:)) else {
            throw UpdateFailure.malformedPayload
        }
        let version = UpdateCheck.displayVersion(payload.tagName)
        let assets = payload.assets ?? []
        // The archive named for this version first: a release that also
        // keeps an older one around must not hand it over.
        let archive = assets.first { $0.name == UpdateCheck.appArchiveName(version: version) }
            ?? assets.first { UpdateCheck.isAppArchive($0.name) }
        return UpdateRelease(tag: payload.tagName,
                             version: version,
                             url: page,
                             archiveURL: archive.flatMap { URL(string: $0.browserDownloadUrl) })
    }
}

/// Decisions of the update check, kept pure so the tests never touch the
/// network or the bundle.
enum UpdateCheck {
    /// An automatic check runs at most once a day.
    static let interval: TimeInterval = 24 * 60 * 60

    /// "v0.7.0" -> "0.7.0".
    static func displayVersion(_ tag: String) -> String {
        var text = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("v") || text.hasPrefix("V") {
            text.removeFirst()
        }
        return text
    }

    /// "Miaou-0.9.2-macos-arm64.zip": the name `make app` gives the archive
    /// published with a release.
    static func appArchiveName(version: String) -> String {
        "Miaou-\(version)-macos-arm64.zip"
    }

    /// Any app archive, whatever version its name carries: the bundle
    /// inside is checked against the release before it is installed.
    static func isAppArchive(_ name: String) -> Bool {
        name.hasPrefix("Miaou-") && name.hasSuffix("-macos-arm64.zip")
    }

    /// Installed version from the bundle plist, stamped by `make app` from
    /// the CLI's Cargo.toml version. `swift run` carries none: "dev".
    static func installedVersion(in bundle: Bundle = .main) -> String {
        (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "dev"
    }

    static func evaluate(installed: String, release: UpdateRelease) -> UpdateOutcome {
        guard let current = SemanticVersion(installed),
              let latest = SemanticVersion(release.tag) else {
            return .unknown(installed: installed)
        }
        return latest > current
            ? .available(installed: installed, release: release)
            : .upToDate(installed: installed)
    }

    static func isDue(lastCheck: Date?, now: Date = Date(),
                      window: TimeInterval = UpdateCheck.interval) -> Bool {
        guard let lastCheck else { return true }
        return now.timeIntervalSince(lastCheck) >= window
    }
}

/// Runs the check and publishes what the menu bar and the settings show.
final class UpdateChecker: ObservableObject {
    static let shared = UpdateChecker()

    enum State: Equatable {
        case idle
        case checking
        case done(UpdateOutcome)
        case failed(UpdateFailure)
    }

    /// Where the one-click install stands: nothing, working, or what went
    /// wrong. A finished install never comes back, the app quits and
    /// relaunches instead.
    enum Install: Equatable {
        case idle
        case running
        case failed(UpdateInstallFailure)

        var isRunning: Bool { self == .running }
    }

    /// User defaults key shared with the settings toggle.
    static let automaticKey = "checkForUpdates"

    @Published private(set) var state: State = .idle
    /// Last check that produced a comparison, persisted across launches
    /// so an automatic check does not run on every start.
    @Published private(set) var lastCheck: Date?
    @Published private(set) var install: Install = .idle

    private let defaults: UserDefaults
    private let installedVersion: () -> String
    private let terminate: () -> Void
    private let installer: (UpdateRelease,
                            @escaping (Result<Void, UpdateInstallFailure>) -> Void) -> Void

    private enum Keys {
        static let lastCheck = "lastUpdateCheck"
    }

    init(defaults: UserDefaults = .standard,
         installedVersion: @escaping () -> String = { UpdateCheck.installedVersion() },
         terminate: @escaping () -> Void = { NSApplication.shared.terminate(nil) },
         install: @escaping (UpdateRelease,
                             @escaping (Result<Void, UpdateInstallFailure>) -> Void) -> Void
             = { release, completion in UpdateInstaller.install(release: release, completion: completion) }) {
        self.defaults = defaults
        self.installedVersion = installedVersion
        self.terminate = terminate
        self.installer = install
        self.lastCheck = defaults.object(forKey: Keys.lastCheck) as? Date
    }

    var isChecking: Bool { state == .checking }

    /// The release the menu bar and the settings offer to download.
    var available: UpdateRelease? {
        if case .done(.available(_, let release)) = state { return release }
        return nil
    }

    /// One click from the settings or the menu: the archive comes down in
    /// the background, then the app replaces itself and relaunches.
    func installUpdate() {
        guard let release = available else { return }
        runInstall(release)
    }

    /// Split from `installUpdate` so a test can run the state machine
    /// without a check in front of it.
    func runInstall(_ release: UpdateRelease) {
        guard !install.isRunning else { return }
        install = .running
        installer(release) { [weak self] result in
            self?.onMain {
                guard let self else { return }
                switch result {
                case .success:
                    // The state stays running: the app is about to quit and
                    // the script takes over from there.
                    self.terminate()
                case .failure(let failure):
                    self.install = .failed(failure)
                }
            }
        }
    }

    /// Network callbacks arrive off the main thread, a synchronous test
    /// completion arrives on it.
    private func onMain(_ work: @escaping () -> Void) {
        if Thread.isMainThread {
            work()
        } else {
            DispatchQueue.main.async(execute: work)
        }
    }

    /// Automatic checks are opt-out and off in development builds, which
    /// have no version to compare.
    var automatic: Bool {
        defaults.object(forKey: Self.automaticKey) as? Bool ?? true
    }

    /// Launch path: at most one automatic check per interval.
    func checkIfDue(now: Date = Date()) {
        guard automatic, !isChecking else { return }
        guard UpdateCheck.isDue(lastCheck: lastCheck, now: now) else { return }
        check(now: now)
    }

    /// Explicit check from the settings or the menu: ignores the interval.
    func check(now: Date = Date()) {
        guard !isChecking else { return }
        let installed = installedVersion()
        guard SemanticVersion(installed) != nil else {
            state = .done(.unknown(installed: installed))
            return
        }
        state = .checking

        var request = URLRequest(url: UpdateFeed.releasesURL)
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // GitHub answers 403 to requests without a User-Agent.
        request.setValue("Miaou/\(installed)", forHTTPHeaderField: "User-Agent")

        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            let result: Result<UpdateOutcome, UpdateFailure>
            if let error {
                result = .failure(.transport(error.localizedDescription))
            } else if let status = (response as? HTTPURLResponse)?.statusCode,
                      !(200..<300).contains(status) {
                result = .failure(.httpStatus(status))
            } else if let data, let release = try? UpdateFeed.release(fromJSON: data) {
                result = .success(UpdateCheck.evaluate(installed: installed, release: release))
            } else {
                result = .failure(.malformedPayload)
            }

            DispatchQueue.main.async {
                guard let self else { return }
                switch result {
                case .success(let outcome):
                    self.state = .done(outcome)
                    self.lastCheck = now
                    self.defaults.set(now, forKey: Keys.lastCheck)
                case .failure(let failure):
                    // A failed attempt stays out of the throttle, so the
                    // next launch retries instead of waiting a day.
                    self.state = .failed(failure)
                }
            }
        }.resume()
    }
}
