import XCTest
@testable import Miaou

/// The self-update decides on a payload, a checksum list and a script: these
/// tests cover those pure paths, then run the swap script for real against
/// throwaway bundles, with a stub `open` so nothing gets relaunched.
final class UpdateInstallTests: XCTestCase {
    private var work: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        work = FileManager.default.temporaryDirectory
            .appendingPathComponent("miaou-install-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: work, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: work)
        work = nil
        try super.tearDownWithError()
    }

    // MARK: - Picking the archive

    private func payload(_ assets: String, tag: String = "v0.9.2") -> Data {
        Data("""
        {"tag_name": "\(tag)",
         "html_url": "https://github.com/edjubert/miaou/releases/tag/\(tag)",
         "assets": [\(assets)]}
        """.utf8)
    }

    func testTheReleasePayloadCarriesTheArchiveForThisMac() throws {
        let release = try UpdateFeed.release(fromJSON: payload("""
            {"name": "miaou-0.9.2-aarch64-apple-darwin.tar.gz",
             "browser_download_url": "https://example.test/cli.tar.gz"},
            {"name": "Miaou-0.9.2-macos-arm64.zip",
             "browser_download_url": "https://example.test/app.zip"}
            """))
        XCTAssertEqual(release.version, "0.9.2")
        XCTAssertEqual(release.archiveURL?.absoluteString, "https://example.test/app.zip")
    }

    func testTheArchiveNamedForThisVersionWinsOverAnOlderOne() throws {
        let release = try UpdateFeed.release(fromJSON: payload("""
            {"name": "Miaou-0.9.1-macos-arm64.zip",
             "browser_download_url": "https://example.test/old.zip"},
            {"name": "Miaou-0.9.2-macos-arm64.zip",
             "browser_download_url": "https://example.test/new.zip"}
            """))
        XCTAssertEqual(release.archiveURL?.absoluteString, "https://example.test/new.zip")
    }

    func testAReleaseWithoutAnAppArchiveKeepsThePageOnly() throws {
        for assets in [
            "",
            #"{"name": "miaou-0.9.2-aarch64-unknown-linux-musl.tar.gz", "browser_download_url": "https://example.test/linux.tar.gz"}"#,
        ] {
            let release = try UpdateFeed.release(fromJSON: payload(assets))
            XCTAssertNil(release.archiveURL, assets)
            XCTAssertEqual(release.url.absoluteString,
                           "https://github.com/edjubert/miaou/releases/tag/v0.9.2")
        }
    }

    // MARK: - Checksum

    func testTheChecksumLineIsFoundAmongTheSums() {
        let digest = String(repeating: "b", count: 64)
        let sums = """
        \(String(repeating: "a", count: 64))  miaou-0.9.2-aarch64-apple-darwin.tar.gz
        \(digest)  Miaou-0.9.2-macos-arm64.zip
        """
        XCTAssertEqual(UpdateInstaller.checksum(in: sums, for: "Miaou-0.9.2-macos-arm64.zip"), digest)
        XCTAssertEqual(UpdateInstaller.checksum(in: "\(digest) *Miaou-0.9.2-macos-arm64.zip",
                                                 for: "Miaou-0.9.2-macos-arm64.zip"), digest)
        XCTAssertNil(UpdateInstaller.checksum(in: sums, for: "Miaou-0.9.3-macos-arm64.zip"))
    }

    func testAShortOrMissingDigestIsRefused() {
        XCTAssertNil(UpdateInstaller.checksum(in: "short  Miaou-0.9.2-macos-arm64.zip",
                                              for: "Miaou-0.9.2-macos-arm64.zip"))
        XCTAssertNil(UpdateInstaller.checksum(in: "nonsense", for: "Miaou-0.9.2-macos-arm64.zip"))
    }

    func testTheDigestOfAnArchiveMatchesThePublishedLine() throws {
        let data = Data("archive".utf8)
        let digest = UpdateInstaller.sha256(of: data)
        XCTAssertEqual(digest.count, 64)
        XCTAssertEqual(UpdateInstaller.checksum(in: "\(digest)  Miaou-0.9.2-macos-arm64.zip",
                                                for: "Miaou-0.9.2-macos-arm64.zip"), digest)
    }

    // MARK: - Where the app may write

    func testADevelopmentBuildIsNotReplaceable() {
        for path in ["/Users/me/miaou/app/.build/debug", "/Users/me/miaou/app/Miaou"] {
            guard case .notReplaceable? = UpdateInstaller.refusal(bundleURL: URL(fileURLWithPath: path)) else {
                return XCTFail("\(path) should be refused")
            }
        }
    }

    func testATranslocatedBundleIsNotReplaceable() {
        let url = URL(fileURLWithPath:
            "/private/var/folders/xy/T/AppTranslocation/1234/d/Miaou.app")
        guard case .notReplaceable? = UpdateInstaller.refusal(bundleURL: url) else {
            return XCTFail("a quarantined download must not update itself")
        }
    }

    func testAWritableFolderHoldsTheNewBundle() throws {
        let applications = work.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        let target = applications.appendingPathComponent("Miaou.app", isDirectory: true)
        try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        XCTAssertNil(UpdateInstaller.refusal(bundleURL: target))
    }

    // MARK: - The swap script

    func testTheScriptWaitsForThisProcessAndQuotesEveryPath() {
        let script = UpdateInstaller.swapScript(
            staged: "/tmp/stage/Miaou.app", stage: "/tmp/stage",
            target: "/Users/me/Applications/Miaou.app", pid: 42,
            log: "/Users/me/Library/Logs/Miaou/update.log")
        XCTAssertTrue(script.contains("while kill -0 42"), script)
        XCTAssertTrue(script.contains(
            "/bin/mv '/Users/me/Applications/Miaou.app' '/Users/me/Applications/Miaou.app.old'"), script)
        XCTAssertTrue(script.contains(
            "/usr/bin/ditto '/tmp/stage/Miaou.app' '/Users/me/Applications/Miaou.app'"), script)
        XCTAssertTrue(script.contains("lsregister='\(UpdateInstaller.launchServicesRegister)'"), script)
        XCTAssertTrue(script.contains("open '/Users/me/Applications/Miaou.app'"), script)
        // Once the copy has landed the old bundle goes, and if it has not
        // the old bundle comes back instead.
        let afterCopy = String(script[script.range(of: "/usr/bin/ditto")!.lowerBound...])
        XCTAssertTrue(afterCopy.contains(
            "/bin/rm -rf '/Users/me/Applications/Miaou.app.old' '/tmp/stage'"), script)
        XCTAssertTrue(afterCopy.contains(
            "/bin/mv '/Users/me/Applications/Miaou.app.old' '/Users/me/Applications/Miaou.app'"), script)
    }

    func testTheScriptSurvivesAPathWithAQuote() {
        let script = UpdateInstaller.swapScript(
            staged: "/tmp/stage/Miaou.app", stage: "/tmp/stage",
            target: "/Users/o'brien/Applications/Miaou.app", pid: 1,
            log: "/tmp/update.log")
        XCTAssertTrue(script.contains(#"/Users/o'\''brien/Applications/Miaou.app"#), script)
    }

    func testTheSwapReplacesTheBundleAndDropsTheStagingFolder() throws {
        let applications = work.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        let target = try bundle(at: applications.appendingPathComponent("Miaou.app"), marker: "old")
        let stage = work.appendingPathComponent("stage", isDirectory: true)
        let staged = try bundle(at: stage.appendingPathComponent("Miaou.app"), marker: "new")

        let result = try runSwap(staged: staged, stage: stage, target: target)

        XCTAssertEqual(result.status, 0)
        XCTAssertEqual(try marker(of: target), "new")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path + ".old"))
        XCTAssertFalse(FileManager.default.fileExists(atPath: stage.path))
        XCTAssertEqual(result.opened, [target.path])
    }

    func testTheSwapPutsThePreviousBundleBackWhenTheCopyFails() throws {
        let applications = work.appendingPathComponent("Applications", isDirectory: true)
        try FileManager.default.createDirectory(at: applications, withIntermediateDirectories: true)
        let target = try bundle(at: applications.appendingPathComponent("Miaou.app"), marker: "old")
        let stage = work.appendingPathComponent("stage", isDirectory: true)
        try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: true)
        // Nothing to copy: `ditto` fails and the old bundle must come back.
        let missing = stage.appendingPathComponent("Miaou.app")

        let result = try runSwap(staged: missing, stage: stage, target: target)

        XCTAssertEqual(result.status, 1)
        XCTAssertEqual(try marker(of: target), "old")
        XCTAssertFalse(FileManager.default.fileExists(atPath: target.path + ".old"))
        XCTAssertEqual(result.opened, [target.path])
    }

    // MARK: - Helpers

    /// A throwaway "app": the script only moves directories, it does not
    /// care what is inside.
    private func bundle(at url: URL, marker text: String) throws -> URL {
        let contents = url.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        try text.write(to: contents.appendingPathComponent("marker"),
                       atomically: true, encoding: .utf8)
        return url
    }

    private func marker(of bundle: URL) throws -> String {
        try String(contentsOf: bundle.appendingPathComponent("Contents/marker"), encoding: .utf8)
    }

    private func runSwap(staged: URL, stage: URL, target: URL) throws -> (status: Int32, opened: [String]) {
        let shims = work.appendingPathComponent("shims", isDirectory: true)
        try FileManager.default.createDirectory(at: shims, withIntermediateDirectories: true)
        let openedLog = work.appendingPathComponent("opened.log")
        let open = shims.appendingPathComponent("open")
        try "#!/bin/sh\n/bin/echo \"$@\" >> \(UpdateInstaller.quoted(openedLog.path))\n"
            .write(to: open, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: open.path)

        let script = UpdateInstaller.swapScript(
            staged: staged.path, stage: stage.path, target: target.path,
            pid: try deadProcessIdentifier(), log: work.appendingPathComponent("update.log").path,
            // The real one would register a throwaway bundle in the
            // LaunchServices database of whoever runs the tests.
            lsregister: "/usr/bin/true")
        let scriptURL = work.appendingPathComponent("install.sh")
        try script.write(to: scriptURL, atomically: true, encoding: .utf8)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [scriptURL.path]
        process.environment = ["PATH": shims.path + ":/usr/bin:/bin:/usr/sbin:/sbin"]
        try process.run()
        process.waitUntilExit()

        let opened = (try? String(contentsOf: openedLog, encoding: .utf8))?
            .split(separator: "\n").map(String.init) ?? []
        return (process.terminationStatus, opened)
    }

    /// A pid the script does not have to wait for.
    private func deadProcessIdentifier() throws -> Int32 {
        let child = Process()
        child.executableURL = URL(fileURLWithPath: "/bin/sh")
        child.arguments = ["-c", "exit 0"]
        try child.run()
        child.waitUntilExit()
        return child.processIdentifier
    }
}
