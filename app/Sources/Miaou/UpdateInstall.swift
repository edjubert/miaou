import AppKit
import CryptoKit
import Foundation

/// Why a self-update stopped before the app could be replaced. Each case
/// keeps what the settings pane needs to say out loud.
enum UpdateInstallFailure: Error, Equatable {
    /// The release publishes no archive for this Mac.
    case noArchive
    case download(String)
    case checksum
    case unpack(String)
    /// The archive does not hold this app, or not at the version asked for.
    case bundle
    case signature(String)
    /// The app does not run from a bundle it may rewrite: development
    /// build, disk image, read-only folder, Gatekeeper translocation.
    case notReplaceable(String)
    case script(String)
}

extension UpdateInstallFailure {
    /// One sentence for the settings pane and the menu.
    var message: String {
        switch self {
        case .noArchive: return L10n.t("update.install.failure.no_archive")
        case .download(let detail): return L10n.t("update.install.failure.download", detail)
        case .checksum: return L10n.t("update.install.failure.checksum")
        case .unpack(let detail): return L10n.t("update.install.failure.unpack", detail)
        case .bundle: return L10n.t("update.install.failure.bundle")
        case .signature(let detail): return L10n.t("update.install.failure.signature", detail)
        case .notReplaceable(let path): return L10n.t("update.install.failure.not_replaceable", path)
        case .script(let detail): return L10n.t("update.install.failure.script", detail)
        }
    }
}

/// One-click update: download the release archive, check it, then hand the
/// swap to a script that runs once this process quits. Replacing the bundle
/// under a running app is what leaves half-written files behind, and the
/// script keeps the previous bundle until the new one is in place.
///
/// The decisions are pure so the tests never touch the network or the disk;
/// only `install` runs the sequence end to end.
enum UpdateInstaller {
    static let bundleIdentifier = "com.edjubert.Miaou"
    /// Checksum list published next to the archives.
    static let checksumName = "SHA256SUMS"

    // MARK: - Decisions

    /// Where the new bundle goes, or why the app may not write there.
    static func refusal(bundleURL: URL,
                        fileManager: FileManager = .default) -> UpdateInstallFailure? {
        // A development build runs from `.build/debug`, and a quarantined
        // download runs from a read-only translocation path.
        guard bundleURL.pathExtension == "app",
              !bundleURL.path.contains("/AppTranslocation/") else {
            return .notReplaceable(bundleURL.path)
        }
        let parent = bundleURL.deletingLastPathComponent()
        guard fileManager.isWritableFile(atPath: parent.path) else {
            return .notReplaceable(parent.path)
        }
        return nil
    }

    /// "<digest>  Miaou-0.9.1-macos-arm64.zip" -> "<digest>", for the one
    /// file asked about. `shasum` writes two spaces, coreutils may add a
    /// `*` before the name.
    static func checksum(in sums: String, for name: String) -> String? {
        for line in sums.split(separator: "\n") {
            let fields = line.split(separator: " ", omittingEmptySubsequences: true)
            guard fields.count >= 2 else { continue }
            let digest = String(fields[0])
            var file = String(fields[1])
            if file.hasPrefix("*") { file.removeFirst() }
            if file == name, digest.count == 64 { return digest.lowercased() }
        }
        return nil
    }

    static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Single-quoted for the swap script, with any quote of its own escaped.
    static func quoted(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// LaunchServices' registration tool, the same one `make app` uses: a
    /// replaced bundle keeps its path, so the database needs a nudge.
    static let launchServicesRegister =
        "/System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks"
        + "/LaunchServices.framework/Versions/Current/Support/lsregister"

    /// The swap itself, kept as text so a test can run it for real.
    ///
    /// It waits for this process to exit, moves the old bundle aside, copies
    /// the new one in, and reopens whichever survives. The staging folder is
    /// removed on the way out.
    static func swapScript(staged: String, stage: String, target: String,
                           pid: Int32, log: String,
                           lsregister: String = UpdateInstaller.launchServicesRegister) -> String {
        let backup = target + ".old"
        return """
        #!/bin/sh
        # Written by Miaou's updater. Safe to delete.

        exec >>\(quoted(log)) 2>&1
        lsregister=\(quoted(lsregister))
        while kill -0 \(pid) 2>/dev/null; do /bin/sleep 0.2; done
        /bin/date -u '+%Y-%m-%dT%H:%M:%SZ'
        /bin/echo "update: replacing" \(quoted(target))
        /bin/rm -rf \(quoted(backup))
        if ! /bin/mv \(quoted(target)) \(quoted(backup)); then
            /bin/echo "update: cannot move the bundle aside"
            /bin/rm -rf \(quoted(stage))
            exit 1
        fi
        if /usr/bin/ditto \(quoted(staged)) \(quoted(target)); then
            /bin/rm -rf \(quoted(backup)) \(quoted(stage))
            # A replaced bundle keeps its path: nudge LaunchServices so the
            # next open runs the new build and not a cached registration.
            [ -x "$lsregister" ] && "$lsregister" -f \(quoted(target))
            /bin/echo "update: installed"
        else
            /bin/rm -rf \(quoted(target))
            /bin/mv \(quoted(backup)) \(quoted(target))
            /bin/rm -rf \(quoted(stage))
            /bin/echo "update: copy failed, kept the previous bundle"
            open \(quoted(target))
            exit 1
        fi
        open \(quoted(target))
        """
    }

    /// `~/Library/Logs/Miaou/update.log`: what the script did, for whoever
    /// has to explain a failed update later.
    static func logURL(fileManager: FileManager = .default) -> URL {
        let base = fileManager.urls(for: .libraryDirectory, in: .userDomainMask).first
            ?? fileManager.homeDirectoryForCurrentUser.appendingPathComponent("Library")
        return base.appendingPathComponent("Logs/Miaou/update.log")
    }

    // MARK: - The update itself

    static func install(release: UpdateRelease,
                        bundle: Bundle = .main,
                        session: URLSession = .shared,
                        fileManager: FileManager = .default,
                        completion: @escaping (Result<Void, UpdateInstallFailure>) -> Void) {
        guard let archive = release.archiveURL else {
            return completion(.failure(.noArchive))
        }
        let target = bundle.bundleURL
        if let refusal = refusal(bundleURL: target, fileManager: fileManager) {
            return completion(.failure(refusal))
        }
        let stage = fileManager.temporaryDirectory
            .appendingPathComponent("miaou-update-\(UUID().uuidString)", isDirectory: true)
        do {
            try fileManager.createDirectory(at: stage, withIntermediateDirectories: true)
        } catch {
            return completion(.failure(.unpack(error.localizedDescription)))
        }

        func fail(_ failure: UpdateInstallFailure) {
            try? fileManager.removeItem(at: stage)
            completion(.failure(failure))
        }

        let zip = stage.appendingPathComponent(archive.lastPathComponent)
        download(archive, session: session, to: zip) { result in
            switch result {
            case .failure(let failure):
                return fail(failure)
            case .success:
                break
            }
            checksumOutcome(zip: zip, archive: archive, session: session) { outcome in
                guard outcome != .mismatch else { return fail(.checksum) }
                unpack(zip, into: stage, fileManager: fileManager) { result in
                    switch result {
                    case .failure(let failure):
                        return fail(failure)
                    case .success(let staged):
                        if let failure = validation(of: staged, version: release.version) {
                            return fail(failure)
                        }
                        swap(staged: staged, stage: stage, target: target,
                             fileManager: fileManager, completion: completion)
                    }
                }
            }
        }
    }

    // MARK: - Steps

    private static func download(_ url: URL, session: URLSession, to destination: URL,
                                 completion: @escaping (Result<URL, UpdateInstallFailure>) -> Void) {
        var request = URLRequest(url: url)
        request.timeoutInterval = 120
        request.setValue("Miaou", forHTTPHeaderField: "User-Agent")
        session.downloadTask(with: request) { location, response, error in
            if let error {
                return completion(.failure(.download(error.localizedDescription)))
            }
            if let status = (response as? HTTPURLResponse)?.statusCode,
               !(200..<300).contains(status) {
                return completion(.failure(.download("HTTP \(status)")))
            }
            guard let location else {
                return completion(.failure(.download("empty reply")))
            }
            do {
                // The temporary file dies with this handler: move it now.
                try FileManager.default.moveItem(at: location, to: destination)
            } catch {
                return completion(.failure(.download(error.localizedDescription)))
            }
            completion(.success(destination))
        }.resume()
    }

    private enum ChecksumOutcome: Equatable {
        case verified
        /// The release publishes no list, or no line for this archive:
        /// nothing to compare against, the signature still gets checked.
        case unavailable
        case mismatch
    }

    private static func checksumOutcome(zip: URL, archive: URL, session: URLSession,
                                        completion: @escaping (ChecksumOutcome) -> Void) {
        let list = archive.deletingLastPathComponent().appendingPathComponent(checksumName)
        session.dataTask(with: list) { data, response, _ in
            guard let status = (response as? HTTPURLResponse)?.statusCode,
                  (200..<300).contains(status),
                  let data, let text = String(data: data, encoding: .utf8),
                  let expected = checksum(in: text, for: archive.lastPathComponent),
                  let payload = try? Data(contentsOf: zip) else {
                return completion(.unavailable)
            }
            completion(sha256(of: payload) == expected ? .verified : .mismatch)
        }.resume()
    }

    private static func unpack(_ zip: URL, into stage: URL, fileManager: FileManager,
                               completion: @escaping (Result<URL, UpdateInstallFailure>) -> Void) {
        let output = stage.appendingPathComponent("unpacked", isDirectory: true)
        do {
            try fileManager.createDirectory(at: output, withIntermediateDirectories: true)
        } catch {
            return completion(.failure(.unpack(error.localizedDescription)))
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        process.arguments = ["-x", "-k", zip.path, output.path]
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        do {
            try process.run()
        } catch {
            return completion(.failure(.unpack(error.localizedDescription)))
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return completion(.failure(.unpack(diagnostics(errors, fallback: "ditto"))))
        }
        guard let app = (try? fileManager.contentsOfDirectory(at: output, includingPropertiesForKeys: nil))?
            .first(where: { $0.pathExtension == "app" }) else {
            return completion(.failure(.bundle))
        }
        completion(.success(app))
    }

    /// The archive must hold this app, at the version of the release, and
    /// carry a signature that still verifies after the round trip.
    private static func validation(of app: URL, version: String) -> UpdateInstallFailure? {
        guard let bundle = Bundle(url: app),
              bundle.bundleIdentifier == bundleIdentifier,
              (bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) == version
        else { return .bundle }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", "--strict", "--deep", app.path]
        process.standardOutput = FileHandle.nullDevice
        let errors = Pipe()
        process.standardError = errors
        do {
            try process.run()
        } catch {
            return .signature(error.localizedDescription)
        }
        process.waitUntilExit()
        guard process.terminationStatus == 0 else {
            return .signature(diagnostics(errors, fallback: "codesign"))
        }
        return nil
    }

    private static func swap(staged: URL, stage: URL, target: URL, fileManager: FileManager,
                             completion: @escaping (Result<Void, UpdateInstallFailure>) -> Void) {
        let log = logURL(fileManager: fileManager)
        try? fileManager.createDirectory(at: log.deletingLastPathComponent(),
                                         withIntermediateDirectories: true)
        let script = stage.appendingPathComponent("install.sh")
        let text = swapScript(staged: staged.path, stage: stage.path, target: target.path,
                              pid: ProcessInfo.processInfo.processIdentifier, log: log.path)
        do {
            try text.write(to: script, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        } catch {
            return completion(.failure(.script(error.localizedDescription)))
        }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [script.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
        } catch {
            return completion(.failure(.script(error.localizedDescription)))
        }
        completion(.success(()))
    }

    private static func diagnostics(_ pipe: Pipe, fallback: String) -> String {
        let text = String(decoding: pipe.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? fallback : text
    }
}
