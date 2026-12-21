import CoreGraphics
import Foundation

/// The snow counters' units and scales. The totals live in
/// `SnowStatsStore`, persisted to a file rather than the user defaults so
/// the animation loop never writes defaults. Each screen converts its own
/// points to real units before handing them over, calibrated on the
/// display's physical width when the system knows it: crossing a screen
/// counts its real width in meters, and the snow depth reads in real
/// centimeters. When the physical size is unknown (virtual displays,
/// AirPlay), one point reads as one millimeter. The conversion is a
/// reading convention, not a measurement.
enum SnowStats {
    /// What one field accumulated since its last collection: bank width
    /// cleared, in points, for the three cleaners, and the average depth
    /// of new snow over the screen's columns, in points, for the fallen
    /// counter.
    struct Delta: Equatable {
        var cat: CGFloat = 0
        var pointer: CGFloat = 0
        var automatic: CGFloat = 0
        var fallen: CGFloat = 0

        var isEmpty: Bool {
            cat == 0 && pointer == 0 && automatic == 0 && fallen == 0
        }
    }

    /// The scale of a screen whose physical size is unknown: one point
    /// reads as one millimeter of snow.
    static let fallbackMetersPerPoint: Double = 0.001

    /// Real meters one point is worth on a screen, from its physical width
    /// in millimeters and its width in points. Unknown or absurd physical
    /// sizes fall back to the millimeter convention.
    static func scale(physicalWidthMM: Double, frameWidthPoints: Double) -> Double {
        guard (100...5000).contains(physicalWidthMM), frameWidthPoints > 0 else {
            return fallbackMetersPerPoint
        }
        return physicalWidthMM / 1000 / frameWidthPoints
    }

    /// The scale of one display, from the physical size the system reports.
    static func scale(for displayID: CGDirectDisplayID, frameWidthPoints: Double) -> Double {
        scale(physicalWidthMM: Double(CGDisplayScreenSize(displayID).width),
              frameWidthPoints: frameWidthPoints)
    }
}
