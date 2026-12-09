import XCTest
@testable import Miaou

/// The update check decides on versions and a GitHub payload, never on the
/// network: these tests cover the pure paths and the throttled launch path.
final class UpdateCheckTests: XCTestCase {
    private let suite = "MiaouUpdateCheckTests"
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
        defaults.removePersistentDomain(forName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private func release(tag: String = "v0.7.0") -> UpdateRelease {
        UpdateRelease(tag: tag,
                      version: UpdateCheck.displayVersion(tag),
                      url: URL(string: "https://github.com/edjubert/miaou/releases/tag/\(tag)")!)
    }

    // MARK: - Versions

    func testVersionsCompareComponentByComponent() {
        XCTAssertLessThan(SemanticVersion("0.6.9")!, SemanticVersion("0.7.0")!)
        XCTAssertLessThan(SemanticVersion("0.6.9")!, SemanticVersion("0.6.10")!)
        XCTAssertLessThan(SemanticVersion("0.9")!, SemanticVersion("1")!)
        XCTAssertEqual(SemanticVersion("1.0")!, SemanticVersion("1.0.0")!)
        XCTAssertGreaterThan(SemanticVersion("v0.7.0")!, SemanticVersion("0.6.9")!)
    }

    func testVersionParsingAcceptsTagsAndIgnoresPrereleaseSuffix() {
        XCTAssertEqual(SemanticVersion("v0.7.0")!.components, [0, 7, 0])
        XCTAssertEqual(SemanticVersion(" 0.7.0 ")!.components, [0, 7, 0])
        XCTAssertEqual(SemanticVersion("v0.7.0-beta.1")!, SemanticVersion("0.7.0")!)
        XCTAssertEqual(UpdateCheck.displayVersion("v0.7.0"), "0.7.0")
        XCTAssertEqual(UpdateCheck.displayVersion("0.7.0"), "0.7.0")
    }

    func testVersionParsingRejectsWhatTheBundleReportsWithoutAVersion() {
        XCTAssertNil(SemanticVersion("dev"))
        XCTAssertNil(SemanticVersion(""))
        XCTAssertNil(SemanticVersion("v1.x.0"))
        XCTAssertNil(SemanticVersion("1..2"))
    }

    // MARK: - Outcomes

    func testNewerReleaseIsOfferedAsAnUpdate() {
        let outcome = UpdateCheck.evaluate(installed: "0.6.9", release: release(tag: "v0.7.0"))
        XCTAssertEqual(outcome, .available(installed: "0.6.9", release: release(tag: "v0.7.0")))
    }

    func testSameOrNewerInstalledVersionIsUpToDate() {
        XCTAssertEqual(UpdateCheck.evaluate(installed: "0.7.0", release: release()),
                       .upToDate(installed: "0.7.0"))
        XCTAssertEqual(UpdateCheck.evaluate(installed: "0.7.1", release: release()),
                       .upToDate(installed: "0.7.1"))
    }

    func testDevelopmentBuildHasNothingToCompare() {
        XCTAssertEqual(UpdateCheck.evaluate(installed: "dev", release: release()),
                       .unknown(installed: "dev"))
    }

    // MARK: - Payload

    func testDecodesTheReleasesEndpointPayload() throws {
        let payload = """
        {"tag_name": "v0.7.0", "name": "v0.7.0", "draft": false, "prerelease": false,
         "html_url": "https://github.com/edjubert/miaou/releases/tag/v0.7.0"}
        """
        let decoded = try UpdateFeed.release(fromJSON: Data(payload.utf8))
        XCTAssertEqual(decoded, release())
    }

    func testPayloadWithoutFieldsACheckNeedsIsRejected() {
        for payload in [
            "{}",
            #"{"tag_name": "v0.7.0"}"#,
            #"{"tag_name": "main", "html_url": "https://github.com/edjubert/miaou"}"#,
            "not json",
        ] {
            XCTAssertThrowsError(try UpdateFeed.release(fromJSON: Data(payload.utf8)), payload) { error in
                XCTAssertEqual(error as? UpdateFailure, .malformedPayload)
            }
        }
    }

    // MARK: - Scheduling

    func testAutomaticCheckRunsOncePerDay() {
        let now = Date()
        XCTAssertTrue(UpdateCheck.isDue(lastCheck: nil, now: now))
        XCTAssertFalse(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-23 * 3600), now: now))
        XCTAssertTrue(UpdateCheck.isDue(lastCheck: now.addingTimeInterval(-25 * 3600), now: now))
    }

    // MARK: - Checker

    func testAutomaticChecksAreOnUnlessTurnedOff() {
        let checker = UpdateChecker(defaults: defaults, installedVersion: { "0.6.9" })
        XCTAssertTrue(checker.automatic)
        defaults.set(false, forKey: UpdateChecker.automaticKey)
        XCTAssertFalse(checker.automatic)
    }

    func testLaunchCheckHonoursTheSetting() {
        defaults.set(false, forKey: UpdateChecker.automaticKey)
        let checker = UpdateChecker(defaults: defaults, installedVersion: { "dev" })
        checker.checkIfDue()
        XCTAssertEqual(checker.state, .idle)
    }

    func testLaunchCheckHonoursTheRecordedInterval() {
        defaults.set(Date(), forKey: "lastUpdateCheck")
        let checker = UpdateChecker(defaults: defaults, installedVersion: { "dev" })
        checker.checkIfDue()
        XCTAssertEqual(checker.state, .idle)

        defaults.set(Date().addingTimeInterval(-25 * 3600), forKey: "lastUpdateCheck")
        let stale = UpdateChecker(defaults: defaults, installedVersion: { "dev" })
        stale.checkIfDue()
        XCTAssertEqual(stale.state, .done(.unknown(installed: "dev")))
    }

    /// A build without a version never reaches the network, so the state
    /// settles synchronously instead of polling an endpoint.
    func testDevelopmentBuildSkipsTheRequest() {
        let checker = UpdateChecker(defaults: defaults, installedVersion: { "dev" })
        checker.check()
        XCTAssertEqual(checker.state, .done(.unknown(installed: "dev")))
        XCTAssertFalse(checker.isChecking)
    }
}
