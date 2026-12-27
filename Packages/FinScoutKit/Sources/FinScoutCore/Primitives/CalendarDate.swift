import Foundation

/// A day on the civil calendar with no time or time zone. Rule effective dates and seasons use this.
public struct CalendarDate: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let year: Int
    public let month: Int
    public let day: Int

    public init?(year: Int, month: Int, day: Int) {
        guard (1...9999).contains(year), (1...12).contains(month),
              (1...CalendarDate.daysIn(month: month, year: year)).contains(day) else { return nil }
        self.year = year
        self.month = month
        self.day = day
    }

    public init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard string.allSatisfy({ $0 == "-" || ("0"..."9").contains($0) }), parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2]) else { return nil }
        self.init(year: y, month: m, day: d)
    }

    /// The local calendar day of an instant in a given time zone.
    public init(_ date: Date, in timeZone: TimeZone) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.year = c.year ?? 1
        self.month = c.month ?? 1
        self.day = c.day ?? 1
    }

    public static func daysIn(month: Int, year: Int) -> Int {
        switch month {
        case 2: return (year % 4 == 0 && year % 100 != 0) || year % 400 == 0 ? 29 : 28
        case 4, 6, 9, 11: return 30
        default: return 31
        }
    }

    /// The first instant of this day in a time zone.
    public func startOfDay(in timeZone: TimeZone) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let noon = calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? .distantPast
        return calendar.startOfDay(for: noon)
    }

    public var description: String {
        func pad(_ n: Int, _ width: Int) -> String {
            let s = String(n)
            return String(repeating: "0", count: max(0, width - s.count)) + s
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))"
    }

    public static func < (a: CalendarDate, b: CalendarDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

extension CalendarDate: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = CalendarDate(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a calendar date (YYYY-MM-DD): \(s)")
        }
        self = v
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

/// One edge of a season: a fixed day, or a day that recurs every year ("--03-15").
public enum SeasonDay: Hashable, Sendable {
    case fixed(CalendarDate)
    case yearly(month: Int, day: Int)

    public init?(_ string: String) {
        if string.hasPrefix("--") {
            let parts = string.dropFirst(2).split(separator: "-", omittingEmptySubsequences: false)
            guard string.allSatisfy({ $0 == "-" || ("0"..."9").contains($0) }), parts.count == 2, parts[0].count == 2, parts[1].count == 2,
                  let m = Int(parts[0]), let d = Int(parts[1]), (1...12).contains(m),
                  // 2024 is a leap year, so "--02-29" is accepted.
                  (1...CalendarDate.daysIn(month: m, year: 2024)).contains(d) else { return nil }
            self = .yearly(month: m, day: d)
        } else {
            guard let d = CalendarDate(string) else { return nil }
            self = .fixed(d)
        }
    }

    public var text: String {
        switch self {
        case .fixed(let d): return d.description
        case .yearly(let m, let d): return "--" + (m < 10 ? "0" : "") + "\(m)-" + (d < 10 ? "0" : "") + "\(d)"
        }
    }
}

extension SeasonDay: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = SeasonDay(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Not a season day (YYYY-MM-DD or --MM-DD): \(s)")
        }
        self = v
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(text)
    }
}

/// An inclusive range of days. A yearly range may wrap past 31 December.
public struct SeasonPeriod: Hashable, Codable, Sendable {
    public var start: SeasonDay
    public var end: SeasonDay

    public init(start: SeasonDay, end: SeasonDay) {
        self.start = start
        self.end = end
    }

    /// nil when the two edges cannot be combined (one fixed, one yearly) or a fixed range runs backwards.
    public func contains(_ date: CalendarDate) -> Bool? {
        switch (start, end) {
        case (.fixed(let a), .fixed(let b)):
            guard a <= b else { return nil }
            return a <= date && date <= b
        case (.yearly(let m1, let d1), .yearly(let m2, let d2)):
            let key = date.month * 100 + date.day
            let a = m1 * 100 + d1
            let b = m2 * 100 + d2
            return a <= b ? (a <= key && key <= b) : (key >= a || key <= b)
        default:
            return nil
        }
    }
}
