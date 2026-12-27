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

    /// A day in one line: the level most rated hours share, or none when two levels tie or nothing is rated.
    public struct Outlook: Hashable, Sendable {
        public var leading: Level?
        public var higher = 0, typical = 0, lower = 0, notRated = 0
        public var rated: Int { higher + typical + lower }
        public var total: Int { rated + notRated }

        public init(_ levels: [Level]) {
            for l in levels {
                switch l { case .higher: higher += 1; case .typical: typical += 1; case .lower: lower += 1; case .notRated: notRated += 1 }
            }
            let most = max(higher, typical, lower)
            let leaders = [(Level.higher, higher), (.typical, typical), (.lower, lower)].filter { $0.1 == most }
            leading = most > 0 && leaders.count == 1 ? leaders[0].0 : nil
        }
        public var title: String { rated == 0 ? "Not rated" : leading.map { "Mostly \($0.title.lowercased())" } ?? "Mixed" }
        /// The counts behind the title, so the two can never disagree.
        public var details: String {
            let parts = [(higher, "higher"), (typical, "typical"), (lower, "lower"), (notRated, "not rated")].filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }
            return "\(total) \(total == 1 ? "hour" : "hours"): \(parts.joined(separator: ", "))"
        }
    }
}
