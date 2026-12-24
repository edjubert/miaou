import Combine
import Foundation

/// One entry of the year's decoration calendar. Each season brings its own
/// screen effect and its own accessory for the desktop cat; only the winter
/// ones exist today, the rest are declared so the wiring and the settings
/// speak about seasons rather than about snow.
///
/// The windows follow the calendar, not the weather: the app never guesses
/// where the user lives.
enum Season: String, CaseIterable, Identifiable {
    /// Late December to the spring equinox: goggles, ski jumper, skis,
    /// snow.
    case winter
    /// February 14: rose petals and a Cupid costume.
    case valentine
    /// Spring equinox to the end of April: the giboulées, rain falling
    /// without piling up, and an umbrella over the cat.
    case aprilShowers
    /// May to the summer solstice: petals fall and a bed of grass and
    /// flowers grows along the bottom edge.
    case spring
    /// Summer solstice to the autumn equinox: a thin strip of beach along the
    /// bottom edge, with sandcastles, parasols, deckchairs, surfboards, beach
    /// balls, shells and an ice-cream tricycle appearing on it, and crabs that
    /// scuttle across.
    case summer
    /// Autumn equinox to late October: fallen leaves, still to draw. The
    /// umbrella moved to the spring showers.
    case autumn
    /// A few days around Halloween: zombies, bats, webs, a green cat.
    case halloween
    /// November to Christmas Eve: Santa hat and snow.
    case christmas

    var id: String { rawValue }

    var label: String { L10n.t("season.\(rawValue)") }

    /// Settings section title for this season, e.g. "Christmas mode".
    var title: String { L10n.t("season.title.\(rawValue)") }

    /// Label of the effect toggle, written for this season.
    var toggle: String { L10n.t("season.toggle.\(rawValue)") }

    /// The paragraph under the toggle, written for this season.
    var description: String { L10n.t("season.description.\(rawValue)") }

    /// Label of the cat accessory toggle, nil when nothing is drawn for this
    /// season and the control should stay hidden.
    var accessoryToggle: String? {
        effects.accessory.isDrawn ? L10n.t("season.accessoryToggle.\(rawValue)") : nil
    }

    /// True when the season has something to show today. A season whose
    /// effects are still to draw keeps its section out of the settings
    /// instead of announcing an empty theme.
    var hasVisibleEffect: Bool {
        // "No accessory" is drawn, in the sense that drawing it is a no-op:
        // only a real accessory counts, or autumn would announce a theme with
        // nothing on screen.
        effects.weather != .none
            || (effects.accessory != .none && effects.accessory.isDrawn)
    }

    /// What the season puts on screen today. Effects that are not written
    /// yet are declared but do nothing, so the settings can announce them
    /// without pretending.
    var effects: SeasonEffects {
        switch self {
        case .winter: return SeasonEffects(weather: .snow, accessory: .skiMask,
                                            settlesOnWindows: true)
        case .valentine: return SeasonEffects(weather: .rosePetals, accessory: .cupid)
        case .aprilShowers: return SeasonEffects(weather: .rain, accessory: .umbrella,
                                                 rainsOnWindows: true)
        case .spring: return SeasonEffects(weather: .petals, accessory: .flowers)
        case .summer: return SeasonEffects(weather: .beach, accessory: .sunglasses)
        case .autumn: return SeasonEffects(weather: .leaves, accessory: .none,
                                           rainsOnWindows: true)
        case .halloween: return SeasonEffects(weather: .halloween, accessory: .zombieCat)
        case .christmas: return SeasonEffects(weather: .snow, accessory: .santaHat,
                                              sleigh: true, settlesOnWindows: true)
        }
    }

    /// The season the app runs with: the calendar, unless a debug build was
    /// asked to pin one. Tests keep using `current(at:calendar:)`, which stays
    /// pure.
    static func effective(at date: Date = Date(), calendar: Calendar = .current,
                          override: Season? = SeasonDevOverride.forced) -> Season {
        override ?? current(at: date, calendar: calendar)
    }

    static var calendarChanges: AnyPublisher<Notification, Never> {
        let center = NotificationCenter.default
        return center.publisher(for: .NSCalendarDayChanged)
            .merge(with: center.publisher(for: .NSSystemTimeZoneDidChange),
                   center.publisher(for: .NSSystemClockDidChange))
            .receive(on: RunLoop.main)
            .eraseToAnyPublisher()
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
        case (2, 14): return .valentine
        case (1...2, _): return .winter
        case (3, 1...19): return .winter
        case (3, _), (4, _): return .aprilShowers
        case (5, _): return .spring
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

/// What falls on the screens of a season.
enum Weather: String {
    /// Nothing falls.
    case none
    /// Snow particles, and the drift they pile up along the bottom edge.
    case snow
    /// Rain streaks. They run down and vanish at the edge, nothing piles up.
    case rain
    /// Petals drifting down. They settle into a bed of grass and flowers
    /// along the bottom edge instead of a snow bank.
    case petals
    /// Rose petals drifting down and disappearing at the bottom edge.
    case rosePetals
    /// Russet leaves drifting down. They settle into a thin bed of leaves
    /// along the bottom edge, no deeper than a hand's width.
    case leaves
    /// Zombies and skeletons climbing out of the ground along the bottom
    /// edge, and bats crossing the screen. The cat goes green.
    case halloween
    /// Nothing falls: a thin strip of beach along the bottom edge, where
    /// sandcastles, parasols, deckchairs and the like appear one now and then
    /// and stay until the cat or the pointer walks through, and where crabs
    /// scuttle.
    case beach

    var hasPetals: Bool { self == .petals || self == .rosePetals }

    /// Petals and leaves turn over as they fall.
    var tumbles: Bool { hasPetals || self == .leaves }

    /// True when what falls settles along the bottom edge.
    var settles: Bool {
        switch self {
        case .none, .rain, .rosePetals, .beach, .halloween: return false
        case .snow, .petals, .leaves: return true
        }
    }
}

/// What a season changes on screen.
struct SeasonEffects {
    /// What falls over the windows, if anything.
    let weather: Weather
    /// Decoration the desktop cat wears.
    let accessory: CatAccessory
    /// True when the season offers Santa's sleigh to clear the bank on a
    /// desktop switch.
    var sleigh = false
    /// True when what falls also settles on the roofs of the other apps'
    /// windows, instead of falling past them to the ground. Declared per
    /// season so the window detection stays agnostic: it always observes,
    /// each season decides whether anything lands on what it sees.
    var settlesOnWindows = false
    /// True when the rain hits the roofs of the other apps' windows: the
    /// drops splash on the window edges and are gone, nothing piles.
    var rainsOnWindows = false
}

/// What the desktop cat wears, one per season.
enum CatAccessory: String, CaseIterable {
    case none
    case santaHat
    case skiMask
    case sunglasses
    case umbrella
    /// A garland of flowers on the head.
    case flowers
    /// The cat turns green for Halloween.
    case zombieCat
    /// Heart-shaped glasses and a Cupid bow.
    case cupid

    /// Accessories that exist today. The others fall back to none, so a
    /// season can announce itself before its art is drawn.
    var isDrawn: Bool {
        switch self {
        case .none, .santaHat, .skiMask, .umbrella, .flowers, .sunglasses, .cupid: return true
        default: return false
        }
    }

    /// The accessory actually shown: what exists, or nothing.
    var available: CatAccessory { isDrawn ? self : .none }
}


/// Pins a season without waiting for the calendar. Only compiled in debug
/// builds, so a release cannot be talked into showing the wrong theme:
///
///     defaults write com.edjubert.Miaou seasonDevOverride halloween
///     MIAOU_SEASON=summer swift run
enum SeasonDevOverride {
    static let defaultsKey = "seasonDevOverride"
    static let environmentKey = "MIAOU_SEASON"

    static var forced: Season? {
        // The environment variable is the portable switch: it only exists for
        // a process someone launched on purpose from a terminal, which a
        // double-clicked release never is.
        if let raw = ProcessInfo.processInfo.environment[environmentKey],
           let season = Season(rawValue: raw) {
            return season
        }
        // The preferences switch needs a build made for it, so a release
        // cannot be talked into the wrong theme by a stale default.
        #if SEASON_DEV
        if let raw = UserDefaults.standard.string(forKey: defaultsKey) {
            return Season(rawValue: raw)
        }
        #endif
        return nil
    }
}
