import Foundation

public struct HourlyPeriod: Hashable, Sendable, Identifiable {
    public var start: Date
    public var end: Date
    public var isDaytime: Bool
    public var temperatureF: Double?
    public var precipitationChance: Int?
    /// The provider's own words, such as "5 to 10 mph".
    public var windText: String?
    public var windDirection: String?
    public var summary: String
    public var id: Date { start }
    /// The upper figure in the provider's wind text.
    public var windMPH: Int? {
        windText.flatMap { t in t.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }.max() }
    }
}

public struct WeatherGrid: Hashable, Sendable {
    public var hourlyURL: URL
    public var stationsURL: URL?
    public var timeZone: String
    public var placeName: String?
    public var forecastZone: String?
}

public struct HourlyForecast: Hashable, Sendable {
    public var issuedAt: Date?
    public var periods: [HourlyPeriod]
}

public struct WeatherObservation: Hashable, Sendable {
    public var stationName: String?
    public var observedAt: Date
    public var temperatureC: Double?
    public var windKPH: Double?
    public var windDegrees: Double?
    public var pressurePa: Double?
    public var summary: String?
}

public struct WeatherAlert: Hashable, Sendable, Identifiable {
    public var id: String
    public var event: String
    public var severity: String
    public var headline: String?
    public var details: String
    public var instruction: String?
    public var senderName: String?
    public var sent: Date?
    public var onset: Date?
    public var endsAt: Date?
    public func isCurrent(at date: Date) -> Bool { endsAt.map { $0 > date } ?? true }
}

/// National Weather Service, api.weather.gov. Public domain, no key.
public enum NWS {
    /// Two decimals, about a kilometre: enough for a forecast, less precise than a fishing spot.
    public static func rounded(_ v: Double) -> Double { (v * 100).rounded() / 100 }
    static func coordinate(_ lat: Double, _ lon: Double) -> String {
        func f(_ v: Double) -> String { let r = rounded(v); return r == r.rounded() ? String(Int(r)) : String(r) }
        return "\(f(lat)),\(f(lon))"
    }
    public static func pointURL(latitude: Double, longitude: Double) -> URL { URL(string: "https://api.weather.gov/points/\(coordinate(latitude, longitude))")! }
    public static func alertsURL(latitude: Double, longitude: Double) -> URL { URL(string: "https://api.weather.gov/alerts/active?point=\(coordinate(latitude, longitude))")! }

    static func date(_ s: String?) -> Date? {
        guard let s else { return nil }
        let f = ISO8601DateFormatter()
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: s)
    }
    /// The provider's links are followed only to its own host.
    static func ownURL(_ s: String?) -> URL? {
        guard let u = s.flatMap(URL.init(string:)), u.scheme == "https", u.host == "api.weather.gov" else { return nil }
        return u
    }

    struct Quantity: Decodable { var value: Double?; var unitCode: String? }

    public static func parseGrid(_ data: Data) throws -> WeatherGrid {
        struct Root: Decodable {
            struct P: Decodable {
                struct Rel: Decodable { struct R: Decodable { var city: String?; var state: String? }; var properties: R? }
                var forecastHourly: String?; var observationStations: String?; var timeZone: String?; var relativeLocation: Rel?; var forecastZone: String?
            }
            var properties: P
        }
        let p = try JSONDecoder().decode(Root.self, from: data).properties
        // Points over open water come back without forecast links.
        guard let hourly = ownURL(p.forecastHourly) else { throw ProviderError.notCovered }
        let place = [p.relativeLocation?.properties?.city, p.relativeLocation?.properties?.state].compactMap { $0 }.joined(separator: ", ")
        return WeatherGrid(hourlyURL: hourly, stationsURL: ownURL(p.observationStations), timeZone: p.timeZone ?? "UTC", placeName: place.isEmpty ? nil : place, forecastZone: p.forecastZone)
    }

    public static func parseHourly(_ data: Data) throws -> HourlyForecast {
        struct Root: Decodable {
            struct Period: Decodable {
                var startTime: String; var endTime: String; var isDaytime: Bool?; var temperature: Double?; var temperatureUnit: String?
                var probabilityOfPrecipitation: Quantity?; var windSpeed: String?; var windDirection: String?; var shortForecast: String?
            }
            struct P: Decodable { var updateTime: String?; var generatedAt: String?; var periods: [Period] }
            var properties: P
        }
        let p = try JSONDecoder().decode(Root.self, from: data).properties
        let periods = p.periods.compactMap { r -> HourlyPeriod? in
            guard let a = date(r.startTime), let b = date(r.endTime), a < b else { return nil }
            let f = r.temperature.map { r.temperatureUnit == "C" ? $0 * 9 / 5 + 32 : $0 }
            return HourlyPeriod(start: a, end: b, isDaytime: r.isDaytime ?? true, temperatureF: f, precipitationChance: r.probabilityOfPrecipitation?.value.map { Int($0) }, windText: r.windSpeed, windDirection: r.windDirection, summary: r.shortForecast ?? "")
        }
        guard !periods.isEmpty else { throw ProviderError.unreadable("no periods") }
        return HourlyForecast(issuedAt: date(p.updateTime) ?? date(p.generatedAt), periods: periods)
    }

    /// The nearest station's ID and name; the provider lists them nearest first.
    public static func parseStations(_ data: Data) throws -> [(id: String, name: String)] {
        struct Root: Decodable { struct F: Decodable { struct P: Decodable { var stationIdentifier: String; var name: String? }; var properties: P }; var features: [F] }
        return try JSONDecoder().decode(Root.self, from: data).features.map { ($0.properties.stationIdentifier, $0.properties.name ?? $0.properties.stationIdentifier) }
    }

    public static func observationURL(station: String) -> URL? {
        guard !station.isEmpty, station.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }
        return URL(string: "https://api.weather.gov/stations/\(station)/observations/latest")
    }

    public static func parseObservation(_ data: Data, stationName: String?) throws -> WeatherObservation {
        struct Root: Decodable {
            struct P: Decodable { var timestamp: String?; var textDescription: String?; var temperature: Quantity?; var windSpeed: Quantity?; var windDirection: Quantity?; var barometricPressure: Quantity? }
            var properties: P
        }
        let p = try JSONDecoder().decode(Root.self, from: data).properties
        guard let at = date(p.timestamp) else { throw ProviderError.unreadable("no time") }
        // A value in a unit this parser does not expect is dropped, never relabelled.
        func value(_ q: Quantity?, _ unit: String) -> Double? { q?.unitCode?.hasSuffix(":" + unit) == true ? q?.value : nil }
        return WeatherObservation(stationName: stationName, observedAt: at, temperatureC: value(p.temperature, "degC"), windKPH: value(p.windSpeed, "km_h-1"), windDegrees: value(p.windDirection, "degree_(angle)"), pressurePa: value(p.barometricPressure, "Pa"), summary: p.textDescription.flatMap { $0.isEmpty ? nil : $0 })
    }

    public static func parseAlerts(_ data: Data) throws -> [WeatherAlert] {
        struct Root: Decodable {
            struct F: Decodable {
                struct P: Decodable {
                    var id: String; var event: String; var severity: String?; var headline: String?; var description: String?; var instruction: String?; var senderName: String?
                    var sent: String?; var onset: String?; var expires: String?; var ends: String?; var status: String?; var messageType: String?
                }
                var properties: P
            }
            var features: [F]
        }
        let rank = ["Extreme": 0, "Severe": 1, "Moderate": 2, "Minor": 3]
        return try JSONDecoder().decode(Root.self, from: data).features.map(\.properties)
            .filter { ($0.status ?? "Actual") == "Actual" && $0.messageType != "Cancel" }
            .map { WeatherAlert(id: $0.id, event: $0.event, severity: $0.severity ?? "Unknown", headline: $0.headline, details: $0.description ?? "", instruction: $0.instruction, senderName: $0.senderName, sent: date($0.sent), onset: date($0.onset), endsAt: date($0.ends) ?? date($0.expires)) }
            .sorted { (rank[$0.severity] ?? 4, $0.id) < (rank[$1.severity] ?? 4, $1.id) }
    }
}
