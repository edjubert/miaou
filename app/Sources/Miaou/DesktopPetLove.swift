import Foundation

enum DesktopPetReminderFrequency: String, CaseIterable {
    case off, daily, twiceDaily

    static let storageKey = "desktopPetReminderFrequency"
}

struct DesktopPetLove {
    static let countKey = "desktopPetDailyLove"
    private static let lastReminderKey = "desktopPetLastLoveReminder"
    private static let noon = 12
    private static let evening = 18

    private struct DailyTotal: Codable {
        let day: DateComponents
        let total: Int
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    var frequency: DesktopPetReminderFrequency {
        DesktopPetReminderFrequency(rawValue: defaults.string(forKey: DesktopPetReminderFrequency.storageKey) ?? "")
            ?? .daily
    }

    static func total(in stored: Data, at date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Int {
        total(in: stored, on: localDay(at: date, calendar: calendar))
    }

    func recordStroke(at date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) -> Int {
        let day = Self.localDay(at: date, calendar: calendar)
        let count = Self.total(in: defaults.data(forKey: Self.countKey), on: day)
        guard count < Int.max else { return count }
        let total = count + 1
        if let data = try? JSONEncoder().encode(DailyTotal(day: day, total: total)) {
            defaults.set(data, forKey: Self.countKey)
        }
        return total
    }

    private static func localDay(at date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.era, .year, .month, .day], from: date)
    }

    private static func total(in stored: Data?, on day: DateComponents) -> Int {
        guard let stored, let record = try? JSONDecoder().decode(DailyTotal.self, from: stored),
              record.day == day else { return 0 }
        return max(0, record.total)
    }

    static func isMilestone(_ total: Int, season: Season) -> Bool {
        if season == .valentine {
            return total >= 10 && total.isMultiple(of: 10)
        }
        return total == 10 || (total >= 100 && total.isMultiple(of: 100))
    }

    /// Only the latest slot of the local day can be shown after a late launch.
    func dueReminder(at date: Date, calendar: Calendar = .autoupdatingCurrent) -> Date? {
        let frequency = frequency
        guard frequency != .off else { return nil }
        let hour = calendar.component(.hour, from: date)
        guard hour >= Self.noon else { return nil }
        let scheduledHour = frequency == .twiceDaily && hour >= Self.evening ? Self.evening : Self.noon
        guard let slot = calendar.date(bySettingHour: scheduledHour, minute: 0, second: 0, of: date),
              slot <= date else { return nil }
        if let lastReminder, lastReminder >= slot { return nil }
        return slot
    }

    func markReminderShown(_ slot: Date) {
        if let lastReminder, lastReminder >= slot { return }
        defaults.set(slot, forKey: Self.lastReminderKey)
    }

    private var lastReminder: Date? {
        defaults.object(forKey: Self.lastReminderKey) as? Date
    }
}
