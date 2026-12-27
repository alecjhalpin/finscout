import Foundation

/// An openly simple rule of thumb. It has not been tested against catch data, and the app says so wherever it appears.
public struct ActivityEstimate: Hashable, Sendable {
    public enum Level: String, Sendable {
        case lower, typical, higher, notRated
        public var title: String {
            switch self {
            case .lower: return "Lower"
            case .typical: return "Typical"
            case .higher: return "Higher"
            case .notRated: return "Not rated"
            }
        }
    }
    public var level: Level
    public var reasons: [String]

    public static let methodology = """
    Each hour starts at zero. Low light within 90 minutes of sunrise or sunset adds two. An overcast sky in daytime adds one. \
    Wind of 4 to 12 mph adds one, and wind over 18 mph takes away two. A total of two or more is Higher, zero or one is Typical, below zero is Lower. \
    Hours with thunderstorms are not rated. This is a common angling rule of thumb, not a prediction, and it has not been tested against real catches.
    """

    public static func estimate(for hour: HourlyPeriod, sun: SunTimes) -> ActivityEstimate {
        let text = hour.summary.lowercased()
        if text.contains("thunder") || text.contains("tornado") || text.contains("hurricane") {
            return ActivityEstimate(level: .notRated, reasons: ["Storms in the forecast. Stay off the water."])
        }
        var score = 0
        var reasons: [String] = []
        let middle = hour.start.addingTimeInterval(hour.end.timeIntervalSince(hour.start) / 2)
        if [sun.sunrise, sun.sunset].compactMap({ $0 }).contains(where: { abs($0.timeIntervalSince(middle)) <= 5_400 }) {
            score += 2
            reasons.append("Low light near sunrise or sunset")
        }
        if hour.isDaytime && (text.contains("cloudy") && !text.contains("partly") || text.contains("overcast")) {
            score += 1
            reasons.append("Overcast")
        }
        guard let wind = hour.windMPH else { return ActivityEstimate(level: .notRated, reasons: ["No wind forecast"]) }
        if (4...12).contains(wind) { score += 1; reasons.append("Light wind on the water") }
        if wind > 18 { score -= 2; reasons.append("Strong wind") }
        return ActivityEstimate(level: score >= 2 ? .higher : (score < 0 ? .lower : .typical), reasons: reasons)
    }

    /// A day in one line. The level is the one most rated hours share; a tie takes the lower one, so the summary never oversells.
    public struct Outlook: Hashable, Sendable {
        public var level: Level
        public var higher: Int
        public var rated: Int
        public var total: Int
    }
    public static func outlook(_ levels: [Level]) -> Outlook {
        let rated = levels.filter { $0 != .notRated }
        var best = Level.notRated, most = 0
        for l in [Level.lower, .typical, .higher] {
            let n = rated.filter { $0 == l }.count
            if n > most { best = l; most = n }
        }
        return Outlook(level: best, higher: rated.filter { $0 == .higher }.count, rated: rated.count, total: levels.count)
    }
}
