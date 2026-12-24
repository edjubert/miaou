import XCTest
@testable import Miaou

final class DesktopPetLoveTests: XCTestCase {
    private let suite = "MiaouDesktopPetLoveTests-\(UUID().uuidString)"
    private var defaults: UserDefaults!
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Paris")!
        return calendar
    }

    override func setUp() {
        super.setUp()
        defaults = UserDefaults(suiteName: suite)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        defaults = nil
        super.tearDown()
    }

    private func date(_ day: Int, at hour: Int, minute: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour, minute: minute))!
    }

    private func total(at date: Date) -> Int {
        DesktopPetLove.total(in: defaults.data(forKey: DesktopPetLove.countKey) ?? Data(),
                             at: date, calendar: calendar)
    }

    private func seedTotal(_ total: Int, at date: Date) throws {
        struct StoredTotal: Encodable {
            let day: DateComponents
            let total: Int
        }
        let day = calendar.dateComponents([.era, .year, .month, .day], from: date)
        defaults.set(try JSONEncoder().encode(StoredTotal(day: day, total: total)),
                     forKey: DesktopPetLove.countKey)
    }

    func testEachStrokeIncreasesThePersistentTotalForTheSameDay() {
        let morning = date(28, at: 8)
        let afternoon = date(28, at: 16)
        XCTAssertEqual(DesktopPetLove(defaults: defaults).recordStroke(at: morning, calendar: calendar), 1)
        let reopened = UserDefaults(suiteName: suite)!
        XCTAssertEqual(DesktopPetLove(defaults: reopened).recordStroke(at: afternoon, calendar: calendar), 2)
        XCTAssertEqual(total(at: afternoon), 2)
    }

    func testCounterResetsAtLocalMidnight() {
        let love = DesktopPetLove(defaults: defaults)
        let lastMinute = date(28, at: 23, minute: 59)
        let midnight = date(29, at: 0)
        XCTAssertEqual(love.recordStroke(at: lastMinute, calendar: calendar), 1)
        XCTAssertEqual(total(at: lastMinute), 1)
        XCTAssertEqual(total(at: midnight), 0)
        XCTAssertEqual(love.recordStroke(at: midnight, calendar: calendar), 1)
        XCTAssertEqual(total(at: midnight), 1)
    }

    func testLegacyTotalDoesNotCarryOverToTheDailyCounter() {
        defaults.set(22, forKey: "desktopPetLoveCount")
        let now = date(28, at: 12)
        XCTAssertEqual(total(at: now), 0)
        XCTAssertEqual(DesktopPetLove(defaults: defaults).recordStroke(at: now, calendar: calendar), 1)
    }

    func testTheTenthStrokeCanBeCelebratedAgainTheNextDay() {
        let love = DesktopPetLove(defaults: defaults)
        for now in [date(28, at: 20), date(29, at: 8)] {
            let counts = (1...11).map { _ in love.recordStroke(at: now, calendar: calendar) }
            XCTAssertEqual(counts.filter { DesktopPetLove.isMilestone($0, season: .winter) }, [10])
        }
    }

    func testCounterRemainsNonnegativeAndSaturatesAtIntMax() throws {
        let love = DesktopPetLove(defaults: defaults)
        let now = date(28, at: 12)
        try seedTotal(-2, at: now)
        XCTAssertEqual(love.recordStroke(at: now, calendar: calendar), 1)
        try seedTotal(Int.max, at: now)
        XCTAssertEqual(love.recordStroke(at: now, calendar: calendar), Int.max)
    }

    func testTenAndEveryHundredAreMilestonesOnlyOnTheStrokeThatReachesThem() throws {
        let love = DesktopPetLove(defaults: defaults)
        let now = date(28, at: 12)
        for milestone in [10, 100, 200, 300, 1_000, 1_100] {
            try seedTotal(milestone - 2, at: now)
            let counts = (1...3).map { _ in love.recordStroke(at: now, calendar: calendar) }
            XCTAssertEqual(counts.filter { DesktopPetLove.isMilestone($0, season: .winter) }, [milestone])
        }
        for total in [-100, 0, 1, 20, 50, 150, 350, Int.max] {
            XCTAssertFalse(DesktopPetLove.isMilestone(total, season: .winter))
        }
    }

    func testValentinesDayCelebratesEveryPositiveMultipleOfTen() {
        let totals = (-10...110).filter { DesktopPetLove.isMilestone($0, season: .valentine) }
        XCTAssertEqual(totals, Array(stride(from: 10, through: 110, by: 10)))
    }

    func testDefaultReminderStartsAtLocalNoonEvenOnTheDaylightSavingTransition() {
        let love = DesktopPetLove(defaults: defaults)
        XCTAssertEqual(love.frequency, .daily)
        XCTAssertNil(love.dueReminder(at: date(28, at: 11, minute: 59), calendar: calendar))
        let noon = date(28, at: 12)
        XCTAssertEqual(love.dueReminder(at: noon, calendar: calendar), noon)
        love.markReminderShown(noon)
        XCTAssertNil(love.dueReminder(at: date(28, at: 22), calendar: calendar))
        XCTAssertNil(love.dueReminder(at: date(29, at: 9), calendar: calendar))
        XCTAssertEqual(love.dueReminder(at: date(29, at: 12), calendar: calendar), date(29, at: 12))
    }

    func testTurningRemindersOffPreventsPresentation() {
        defaults.set(DesktopPetReminderFrequency.off.rawValue, forKey: DesktopPetReminderFrequency.storageKey)
        let love = DesktopPetLove(defaults: defaults)
        XCTAssertEqual(love.frequency, .off)
        XCTAssertNil(love.dueReminder(at: date(28, at: 22), calendar: calendar))
    }

    func testTwiceDailyReminderPresentsNoonAndEveningOnceAcrossLaunches() {
        defaults.set(DesktopPetReminderFrequency.twiceDaily.rawValue, forKey: DesktopPetReminderFrequency.storageKey)
        let love = DesktopPetLove(defaults: defaults)
        let noon = date(28, at: 12)
        let evening = date(28, at: 18)
        XCTAssertEqual(love.dueReminder(at: noon, calendar: calendar), noon)
        love.markReminderShown(noon)

        let reopened = DesktopPetLove(defaults: UserDefaults(suiteName: suite)!)
        XCTAssertNil(reopened.dueReminder(at: date(28, at: 17, minute: 59), calendar: calendar))
        XCTAssertEqual(reopened.dueReminder(at: evening, calendar: calendar), evening)
        reopened.markReminderShown(evening)
        XCTAssertNil(love.dueReminder(at: date(28, at: 23), calendar: calendar))
    }

    func testLateLaunchAndFrequencyChangesDoNotReplayEarlierSlots() {
        defaults.set(DesktopPetReminderFrequency.twiceDaily.rawValue, forKey: DesktopPetReminderFrequency.storageKey)
        let love = DesktopPetLove(defaults: defaults)
        let now = date(28, at: 22)
        let evening = date(28, at: 18)
        XCTAssertEqual(love.dueReminder(at: now, calendar: calendar), evening)
        love.markReminderShown(evening)

        defaults.set(DesktopPetReminderFrequency.daily.rawValue, forKey: DesktopPetReminderFrequency.storageKey)
        XCTAssertNil(love.dueReminder(at: now, calendar: calendar))
        defaults.set(DesktopPetReminderFrequency.twiceDaily.rawValue, forKey: DesktopPetReminderFrequency.storageKey)
        XCTAssertNil(love.dueReminder(at: now, calendar: calendar))
    }
}
