import Foundation

/// One entry of the year's decoration calendar. Each season brings its own
/// screen effect and its own accessory for the desktop cat; only the winter
/// ones exist today, the rest are declared so the wiring and the settings
/// speak about seasons rather than about snow.
///
/// The windows follow the calendar, not the weather: the app never guesses
/// where the user lives.
enum Season: String, CaseIterable, Identifiable {
    /// Late December to the spring equinox: ski mask, skis, snow.
    case winter
    /// Spring equinox to the summer solstice: flowers grow and drift.
    case spring
    /// Summer solstice to the autumn equinox: a strip of sea and sand.
    case summer
    /// Autumn equinox to late October: umbrella and fallen leaves.
    case autumn
    /// A few days around Halloween: zombies, bats, webs, a green cat.
    case halloween
    /// November to Christmas Eve: Santa hat and snow.
    case christmas

    var id: String { rawValue }

    var label: String { L10n.t("season.\(rawValue)") }

    /// What the season puts on screen today. Effects that are not written
    /// yet are declared but do nothing, so the settings can announce them
    /// without pretending.
    var effects: SeasonEffects {
        switch self {
        case .winter: return SeasonEffects(snow: true, accessory: .skiMask)
        case .spring: return SeasonEffects(snow: false, accessory: .none)
        case .summer: return SeasonEffects(snow: false, accessory: .sunglasses)
        case .autumn: return SeasonEffects(snow: false, accessory: .umbrella)
        case .halloween: return SeasonEffects(snow: false, accessory: .zombieCat)
        case .christmas: return SeasonEffects(snow: true, accessory: .santaHat)
        }
    }

    /// The season of a date, in the user's own calendar and time zone.
    static func current(at date: Date = Date(), calendar: Calendar = .current) -> Season {
        let components = calendar.dateComponents([.month, .day], from: date)
        let month = components.month ?? 1
        let day = components.day ?? 1
        switch (month, day) {
        case (11, _): return .christmas
        case (12, 1...24): return .christmas
        case (12, _): return .winter
        case (1...2, _): return .winter
        case (3, 1...19): return .winter
        case (3, _): return .spring
        case (4...5, _): return .spring
        case (6, 1...20): return .spring
        case (6, _): return .summer
        case (7...8, _): return .summer
        case (9, 1...21): return .summer
        case (9, _): return .autumn
        case (10, 1...23): return .autumn
        case (10, _): return .halloween
        default: return .christmas
        }
    }
}

/// What a season changes on screen.
struct SeasonEffects {
    /// Falling snow and the bank it piles up.
    let snow: Bool
    /// Decoration the desktop cat wears.
    let accessory: CatAccessory

    /// One line describing the season, for the settings.
    var summary: String {
        L10n.t("season.effects.\(accessory.rawValue)")
    }
}

/// What the desktop cat wears, one per season.
enum CatAccessory: String, CaseIterable {
    case none
    case santaHat
    case skiMask
    case sunglasses
    case umbrella
    /// The cat turns green for Halloween.
    case zombieCat

    var label: String { L10n.t("season.accessory.\(rawValue)") }

    /// Accessories that exist today. The others fall back to none, so a
    /// season can announce itself before its art is drawn.
    var isDrawn: Bool {
        switch self {
        case .none, .santaHat: return true
        default: return false
        }
    }

    /// The accessory actually shown: what exists, or nothing.
    var available: CatAccessory { isDrawn ? self : .none }
}
