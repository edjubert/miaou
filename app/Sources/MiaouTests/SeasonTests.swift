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
        XCTAssertEqual(seen, [.winter, .aprilShowers, .spring, .summer, .autumn,
                              .halloween, .christmas, .winter])
    }

    /// The two winter seasons call for snow, the spring showers for rain,
    /// and nothing else falls.
    func testEachSeasonAsksForItsOwnWeather() {
        let snowy = Season.allCases.filter { $0.effects.weather == .snow }
        XCTAssertEqual(Set(snowy), [.winter, .christmas])
        let rainy = Season.allCases.filter { $0.effects.weather == .rain }
        XCTAssertEqual(Set(rainy), [.aprilShowers])
        let petalled = Season.allCases.filter { $0.effects.weather == .petals }
        XCTAssertEqual(Set(petalled), [.spring])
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

    /// An accessory that is not drawn yet falls back to nothing, so a season
    /// can announce itself before its art exists.
    func testUndrawnAccessoriesFallBackToNothing() {
        XCTAssertEqual(CatAccessory.santaHat.available, .santaHat)
        XCTAssertEqual(CatAccessory.none.available, .none)
        XCTAssertEqual(CatAccessory.skiMask.available, .skiMask)
        XCTAssertEqual(CatAccessory.umbrella.available, .umbrella)
        for accessory in [CatAccessory.sunglasses, .zombieCat] {
            XCTAssertEqual(accessory.available, .none, "\(accessory) is not drawn yet")
        }
        XCTAssertEqual(Season.current(at: date(4, 1), calendar: calendar)
            .effects.accessory.available, .umbrella)
        XCTAssertEqual(Season.current(at: date(12, 24), calendar: calendar)
            .effects.accessory.available, .santaHat)
        XCTAssertEqual(Season.current(at: date(7, 1), calendar: calendar)
            .effects.accessory.available, .none)
    }
}
