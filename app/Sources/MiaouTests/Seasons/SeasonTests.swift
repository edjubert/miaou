import AppKit
import XCTest
@testable import Miaou

/// The decoration calendar is pure date arithmetic: these tests pin every
/// boundary so a theme can never switch a day early or late.
final class SeasonTests: XCTestCase {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }

    private func date(_ month: Int, _ day: Int) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day))!
    }

    private func season(_ month: Int, _ day: Int) -> Season {
        Season.current(at: date(month, day), calendar: calendar)
    }

    func testEachWindowStartsAndEndsOnTheAgreedDay() {
        XCTAssertEqual(season(11, 1), .christmas)
        XCTAssertEqual(season(12, 24), .christmas)
        XCTAssertEqual(season(12, 25), .winter)
        XCTAssertEqual(season(1, 15), .winter)
        XCTAssertEqual(season(2, 13), .winter)
        XCTAssertEqual(season(2, 14), .valentine)
        XCTAssertEqual(season(2, 15), .winter)
        XCTAssertEqual(season(3, 19), .winter)
        XCTAssertEqual(season(3, 20), .aprilShowers)
        XCTAssertEqual(season(4, 30), .aprilShowers)
        XCTAssertEqual(season(5, 1), .spring)
        XCTAssertEqual(season(6, 20), .spring)
        XCTAssertEqual(season(6, 21), .summer)
        XCTAssertEqual(season(9, 21), .summer)
        XCTAssertEqual(season(9, 22), .autumn)
        XCTAssertEqual(season(10, 23), .autumn)
        XCTAssertEqual(season(10, 24), .halloween)
        XCTAssertEqual(season(10, 31), .halloween)
    }

    /// The calendar is a full cycle: every day of the year lands in a season,
    /// and the seasons come in their announced order.
    func testTheYearIsFullyCoveredAndCycles() {
        var seen: [Season] = []
        for month in 1...12 {
            for day in 1...28 {
                let value = season(month, day)
                if seen.last != value { seen.append(value) }
            }
        }
        XCTAssertEqual(seen, [.winter, .valentine, .winter, .aprilShowers, .spring, .summer, .autumn,
                              .halloween, .christmas, .winter])
    }

    func testValentinesDayStartsAndEndsAtLocalMidnight() throws {
        var local = calendar
        local.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Paris"))
        let start = date(2, 14).addingTimeInterval(-3600)
        let end = date(2, 15).addingTimeInterval(-3600)
        XCTAssertEqual(Season.current(at: start.addingTimeInterval(-1), calendar: local), .winter)
        XCTAssertEqual(Season.current(at: start, calendar: local), .valentine)
        XCTAssertEqual(Season.current(at: end.addingTimeInterval(-1), calendar: local), .valentine)
        XCTAssertEqual(Season.current(at: end, calendar: local), .winter)
    }

    func testEachSeasonAsksForItsOwnWeather() {
        let snowy = Season.allCases.filter { $0.effects.weather == .snow }
        XCTAssertEqual(Set(snowy), [.winter, .christmas])
        let rainy = Season.allCases.filter { $0.effects.weather == .rain }
        XCTAssertEqual(Set(rainy), [.aprilShowers])
        let petalled = Season.allCases.filter { $0.effects.weather == .petals }
        XCTAssertEqual(Set(petalled), [.spring])
        let rosePetals = Season.allCases.filter { $0.effects.weather == .rosePetals }
        XCTAssertEqual(Set(rosePetals), [.valentine])
        let seaside = Season.allCases.filter { $0.effects.weather == .beach }
        XCTAssertEqual(Set(seaside), [.summer])
        // Each season carries its own title, toggle and description.
        for season in Season.allCases {
            XCTAssertFalse(season.label.isEmpty)
            XCTAssertFalse(season.title.isEmpty)
            XCTAssertFalse(season.toggle.isEmpty)
            XCTAssertFalse(season.description.isEmpty)
        }
        // The title names the season, so the settings never speak about a
        // season they are not showing.
        let titles = Set(Season.allCases.map(\.title))
        XCTAssertEqual(titles.count, Season.allCases.count)
    }

    /// Winter and Christmas settle what falls on the roofs of the other
    /// apps' windows; the autumn and the April showers rain on them, and
    /// the rest does nothing with what the detection sees. The flags keep
    /// the window detection agnostic: it always observes, each season
    /// decides on its own.
    /// The decorations stand down on a display another app takes over by
    /// default, and the setting lets them stay up instead.
    func testTheEffectsStandDownOnAFullScreenByDefault() {
        let suite = UserDefaults(suiteName: "miaou-tests-fullscreen")!
        suite.removePersistentDomain(forName: "miaou-tests-fullscreen")
        XCTAssertFalse(SnowSettings.onFullScreen(suite))
        suite.set(true, forKey: "effectsOnFullScreen")
        XCTAssertTrue(SnowSettings.onFullScreen(suite))
    }

    func testWhichSeasonsUseTheWindows() {
        let settling = Season.allCases.filter { $0.effects.settlesOnWindows }
        XCTAssertEqual(Set(settling), [.winter, .christmas])
        let raining = Season.allCases.filter { $0.effects.rainsOnWindows }
        XCTAssertEqual(Set(raining), [.aprilShowers, .autumn])
    }

    /// The summer has its settings section, and it now wears its sunglasses:
    /// the section carries both toggles.
    func testTheSummerHasItsSettingsSectionWithSunglasses() {
        for season in Season.allCases {
            XCTAssertTrue(season.hasVisibleEffect, "\(season) has nothing to show")
        }
        XCTAssertNotNil(Season.summer.accessoryToggle, "the sunglasses are drawn now")
    }

    func testValentinesDayHasLocalizedSettingsAndAnAccessory() {
        XCTAssertEqual(Season.valentine.effects.accessory.available, .cupid)
        for language in ["en", "fr"] {
            for key in ["season.valentine", "season.title.valentine", "season.toggle.valentine",
                        "season.description.valentine", "season.accessoryToggle.valentine"] {
                XCTAssertNotEqual(L10n.t(key, language: language), key)
            }
        }
    }

    /// The cat on Halloween goes green: five steps, every one of them more
    /// green than anything else, from pale to dark.
    func testTheHalloweenCatTakesTheZombieRamp() {
        XCTAssertEqual(MistralLogo.zombie.count, MistralLogo.brand.count)
        let ramp = MistralLogo.zombie.compactMap { $0.usingColorSpace(.sRGB) }
        XCTAssertEqual(ramp.count, MistralLogo.zombie.count)
        for (index, colour) in ramp.enumerated() {
            XCTAssertGreaterThan(colour.greenComponent, colour.redComponent, "step \(index)")
            XCTAssertGreaterThan(colour.greenComponent, colour.blueComponent, "step \(index)")
        }
        XCTAssertGreaterThan(ramp[0].greenComponent, ramp[4].greenComponent,
                             "the ramp runs from pale to dark")
    }

    /// The autumn announces its leaves, in both languages.
    func testTheAutumnTextSpeaksOfItsLeaves() {
        let english = L10n.t("season.description.autumn", language: "en")
        let french = L10n.t("season.description.autumn", language: "fr")
        XCTAssertTrue(english.lowercased().contains("leaves"), "no leaves in: \(english)")
        XCTAssertTrue(french.lowercased().contains("feuilles"), "pas de feuilles dans : \(french)")
        XCTAssertNotEqual(english, french)
    }

    /// The summer announces what it shows, in both languages, instead of the
    /// placeholder the undrawn seasons keep.
    func testTheSummerTextSpeaksOfItsBeach() {
        let placeholder = [L10n.t("season.description.halloween", language: "en"),
                           L10n.t("season.description.halloween", language: "fr")]
        let english = L10n.t("season.description.summer", language: "en")
        let french = L10n.t("season.description.summer", language: "fr")
        XCTAssertFalse(placeholder.contains(english))
        XCTAssertFalse(placeholder.contains(french))
        for word in ["sandcastles", "parasols", "deckchairs", "surfboards", "beach balls",
                     "seashells", "crabs", "ice-cream"] {
            XCTAssertTrue(english.contains(word), "\(word) is missing from: \(english)")
        }
        for word in ["châteaux de sable", "parasols", "transats", "surfs", "ballons de plage",
                     "coquillages", "crabes", "marchand de glaces"] {
            XCTAssertTrue(french.contains(word), "\(word) est absent de : \(french)")
        }
        XCTAssertNotEqual(english, french)
    }

    /// A season with nothing to show stays out of the settings, and a bare
    /// "no accessory" does not count as something to show.
    func testOnlySeasonsWithSomethingToShowAppearInTheSettings() {
        for season in Season.allCases {
            let accessory = season.effects.accessory
            let shows = season.effects.weather != .none
                || (accessory != .none && accessory.isDrawn)
            XCTAssertEqual(season.hasVisibleEffect, shows, "\(season)")
        }
        XCTAssertTrue(Season.autumn.hasVisibleEffect, "autumn has its leaves")
        XCTAssertTrue(Season.halloween.hasVisibleEffect, "halloween has its graves")
        XCTAssertEqual(Season.halloween.effects.weather, .halloween)
    }

    /// An accessory that is not drawn yet falls back to nothing, so a season
    /// can announce itself before its art exists.
    func testUndrawnAccessoriesFallBackToNothing() {
        XCTAssertEqual(CatAccessory.santaHat.available, .santaHat)
        XCTAssertEqual(CatAccessory.none.available, .none)
        XCTAssertEqual(CatAccessory.skiMask.available, .skiMask)
        XCTAssertEqual(CatAccessory.umbrella.available, .umbrella)
        XCTAssertEqual(CatAccessory.sunglasses.available, .sunglasses)
        for accessory in [CatAccessory.zombieCat] {
            XCTAssertEqual(accessory.available, .none, "\(accessory) is not drawn yet")
        }
        XCTAssertEqual(Season.current(at: date(4, 1), calendar: calendar)
            .effects.accessory.available, .umbrella)
        XCTAssertEqual(Season.current(at: date(12, 24), calendar: calendar)
            .effects.accessory.available, .santaHat)
        XCTAssertEqual(Season.current(at: date(7, 1), calendar: calendar)
            .effects.accessory.available, .sunglasses)
    }
}
