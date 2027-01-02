import Foundation

/// Keeps a timer's numbers in a range the app can count with and save. Converting a huge number or "infinity" to a
/// whole number stops the app, and JSON can't hold infinity, so show.json wouldn't save.
extension TimerDef {
    /// 1,000 hours, far past any countdown in a service.
    static let longestMinutes = 60_000.0
    static var tooLong: String { "A timer can be \(Int(longestMinutes)) minutes at most." }

    /// Minutes as typed or sent, in seconds; nil when out of range.
    static func seconds(minutes: Double) -> Double? {
        minutes.isFinite && abs(minutes) <= longestMinutes ? minutes * 60 : nil
    }

    /// Whole seconds of any value, also one from a file: a huge one is cut down, and one that isn't a number is 0.
    static func wholeSeconds(_ s: Double, _ rule: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> Int {
        s.isFinite ? Int(min(max(s, -1e12), 1e12).rounded(rule)) : 0
    }
}
