import Foundation

/// Sun and moon times worked out on the device, so they are available offline.
public struct SunTimes: Hashable, Sendable {
    public var civilDawn: Date?
    public var sunrise: Date?
    public var sunset: Date?
    public var civilDusk: Date?
}

public enum Astronomy {
    /// NOAA solar equations. Good to about a minute at the latitudes of the contiguous US. nil fields mean the sun does not cross that altitude that day.
    public static func sunTimes(latitude: Double, longitude: Double, on day: CalendarDate, in timeZone: TimeZone) -> SunTimes {
        let noonUTC = day.startOfDay(in: timeZone).addingTimeInterval(12 * 3600)
        func event(altitude: Double, rising: Bool) -> Date? {
            // Two passes: the second uses the sun's position at the estimated time of the event.
            var t = noonUTC
            for _ in 0..<3 {
                guard let next = estimate(altitude: altitude, rising: rising, near: t, anchor: noonUTC, latitude: latitude, longitude: longitude) else { return nil }
                t = next
            }
            return t
        }
        return SunTimes(civilDawn: event(altitude: -6, rising: true), sunrise: event(altitude: -0.833, rising: true),
                        sunset: event(altitude: -0.833, rising: false), civilDusk: event(altitude: -6, rising: false))
    }

    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }
    private static func julianDay(_ d: Date) -> Double { d.timeIntervalSince1970 / 86_400 + 2_440_587.5 }

    private static func estimate(altitude: Double, rising: Bool, near t: Date, anchor: Date, latitude: Double, longitude: Double) -> Date? {
        let c = (julianDay(t) - 2_451_545) / 36_525
        let meanLong = (280.46646 + c * (36_000.76983 + 0.0003032 * c)).truncatingRemainder(dividingBy: 360)
        let anomaly = 357.52911 + c * (35_999.05029 - 0.0001537 * c)
        let ecc = 0.016708634 - c * (0.000042037 + 0.0000001267 * c)
        let m = rad(anomaly)
        let center = sin(m) * (1.914602 - c * (0.004817 + 0.000014 * c)) + sin(2 * m) * (0.019993 - 0.000101 * c) + sin(3 * m) * 0.000289
        let omega = rad(125.04 - 1934.136 * c)
        let apparent = rad(meanLong + center - 0.00569 - 0.00478 * sin(omega))
        let obliquity = rad(23 + (26 + (21.448 - c * (46.815 + c * (0.00059 - c * 0.001813))) / 60) / 60 + 0.00256 * cos(omega))
        let declination = asin(sin(obliquity) * sin(apparent))
        let y = pow(tan(obliquity / 2), 2)
        let l = rad(meanLong)
        let equation = 4 * deg(y * sin(2 * l) - 2 * ecc * sin(m) + 4 * ecc * y * sin(m) * cos(2 * l) - 0.5 * y * y * sin(4 * l) - 1.25 * ecc * ecc * sin(2 * m))
        let phi = rad(latitude)
        let cosHour = (sin(rad(altitude)) - sin(phi) * sin(declination)) / (cos(phi) * cos(declination))
        guard abs(cosHour) <= 1 else { return nil }
        let hour = deg(acos(cosHour))
        let minutesUTC = 720 - 4 * (longitude + (rising ? hour : -hour)) - equation
        let midnight = floor(anchor.timeIntervalSince1970 / 86_400) * 86_400
        var result = Date(timeIntervalSince1970: midnight + minutesUTC * 60)
        // Pick the occurrence that falls on the requested local day.
        while result.timeIntervalSince(anchor) > 43_200 { result.addTimeInterval(-86_400) }
        while result.timeIntervalSince(anchor) < -43_200 { result.addTimeInterval(86_400) }
        return result
    }

    public struct Moon: Hashable, Sendable {
        /// 0 is new, 0.5 is full.
        public var phase: Double
        public var illumination: Double
        public var name: String {
            switch phase {
            case ..<0.033, 0.967...: return "New moon"
            case ..<0.217: return "Waxing crescent"
            case ..<0.283: return "First quarter"
            case ..<0.467: return "Waxing gibbous"
            case ..<0.533: return "Full moon"
            case ..<0.717: return "Waning gibbous"
            case ..<0.783: return "Last quarter"
            default: return "Waning crescent"
            }
        }
    }

    /// Meeus, low-precision series: illumination good to about one percent.
    public static func moon(at date: Date) -> Moon {
        let t = (julianDay(date) - 2_451_545) / 36_525
        let d = 297.8501921 + 445_267.1114034 * t
        let m = 357.5291092 + 35_999.0502909 * t
        let mp = 134.9633964 + 477_198.8675055 * t
        let angle = 180 - d - 6.289 * sin(rad(mp)) + 2.100 * sin(rad(m)) - 1.274 * sin(rad(2 * d - mp)) - 0.658 * sin(rad(2 * d)) - 0.214 * sin(rad(2 * mp)) - 0.110 * sin(rad(d))
        let illumination = (1 + cos(rad(angle))) / 2
        var elongation = (180 - angle).truncatingRemainder(dividingBy: 360)
        if elongation < 0 { elongation += 360 }
        return Moon(phase: elongation / 360, illumination: illumination)
    }
}
