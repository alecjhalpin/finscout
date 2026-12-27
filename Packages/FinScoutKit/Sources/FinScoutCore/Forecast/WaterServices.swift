import Foundation

public struct Station: Codable, Hashable, Sendable, Identifiable {
    public enum Provider: String, Codable, Sendable { case usgs, noaaTides, ndbc }
    public var id: String
    public var provider: Provider
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var waterbodyName: String?
    public var waterClasses: [WaterClass]
    public var parameters: [String]
    public var officialURL: String?

    /// The provider's own number: "noaa-8670870" is "8670870", "usgs-02336000" is "02336000".
    public var providerID: String {
        for p in ["noaa-", "usgs-", "USGS-", "ndbc-"] where id.hasPrefix(p) { return String(id.dropFirst(p.count)) }
        return id
    }
    var hasSafeID: Bool { !providerID.isEmpty && providerID.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) } }
}

public struct StationPack: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var version: String
    public var dataClass: DataClass
    public var sources: [Source]
    public var stations: [Station]
}

public struct TideEvent: Hashable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case high, low }
    public var at: Date
    public var feet: Double
    public var kind: Kind
    public var id: Date { at }
}

public struct WaterReading: Hashable, Sendable, Identifiable {
    public enum Quantity: String, Sendable { case temperatureC, flowCFS, gageHeightFt, waterLevelFt }
    public var quantity: Quantity
    public var value: Double
    public var observedAt: Date
    public var isProvisional: Bool
    public var id: String { quantity.rawValue }

    public enum Age: Sendable { case current, old, discontinued }
    /// "Latest" can be years old at a gauge that no longer reports, so the observation time decides, not the download time.
    public func age(at now: Date) -> Age {
        let a = now.timeIntervalSince(observedAt)
        return a <= FreshnessPolicy.water.staleAfter ? .current : (a <= 7 * 86_400 ? .old : .discontinued)
    }
}

/// NOAA CO-OPS tides and coastal readings. Public domain, no key.
public enum TidesAndCurrents {
    static let base = "https://api.tidesandcurrents.noaa.gov/api/prod/datagetter"

    /// Times are always requested in GMT because responses carry no zone.
    public static func predictionsURL(_ s: Station, from day: CalendarDate, days: Int) -> URL? {
        guard s.hasSafeID else { return nil }
        let d = day.description.replacingOccurrences(of: "-", with: "")
        return URL(string: "\(base)?station=\(s.providerID)&product=predictions&interval=hilo&datum=MLLW&units=english&time_zone=gmt&begin_date=\(d)&range=\(days * 24)&format=json&application=FinScout")
    }
    public static func latestURL(_ s: Station, product: String) -> URL? {
        guard s.hasSafeID else { return nil }
        // english units: feet and Fahrenheit. Temperature is asked for in metric so every provider's temperature is Celsius.
        let units = product == "water_temperature" ? "metric" : "english"
        let datum = product == "water_level" ? "&datum=MLLW" : ""
        return URL(string: "\(base)?station=\(s.providerID)&product=\(product)&date=latest\(datum)&units=\(units)&time_zone=gmt&format=json&application=FinScout")
    }

    static func gmt(_ s: String) -> Date? {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.date(from: s)
    }
    private struct Failure: Decodable { struct E: Decodable { var message: String }; var error: E }
    /// Errors can arrive with a success status, so the body is checked first.
    private static func check(_ data: Data) throws {
        if let f = try? JSONDecoder().decode(Failure.self, from: data) { throw ProviderError.refused(f.error.message.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    public static func parsePredictions(_ data: Data) throws -> [TideEvent] {
        try check(data)
        struct Root: Decodable { struct P: Decodable { var t: String; var v: String; var type: String? }; var predictions: [P] }
        return try JSONDecoder().decode(Root.self, from: data).predictions.compactMap { p in
            guard let at = gmt(p.t), let v = Double(p.v), let kind = p.type.flatMap({ $0.hasPrefix("H") ? TideEvent.Kind.high : $0.hasPrefix("L") ? .low : nil }) else { return nil }
            return TideEvent(at: at, feet: v, kind: kind)
        }
    }

    public static func parseLatest(_ data: Data, quantity: WaterReading.Quantity) throws -> WaterReading {
        try check(data)
        struct Root: Decodable { struct P: Decodable { var t: String; var v: String; var q: String? }; var data: [P] }
        let rows = try JSONDecoder().decode(Root.self, from: data).data
        guard let r = rows.last(where: { Double($0.v) != nil }), let at = gmt(r.t), let v = Double(r.v) else { throw ProviderError.unreadable("no reading") }
        return WaterReading(quantity: quantity, value: v, observedAt: at, isProvisional: r.q != "v")
    }
}

/// USGS Water Data API v1. The older waterservices host closes on 22 February 2027 and is not used.
public enum USGSWater {
    public static func latestURL(_ s: Station) -> URL? {
        guard s.hasSafeID else { return nil }
        return URL(string: "https://api.waterdata.usgs.gov/ogcapi/v1/collections/latest-continuous/items?f=json&monitoring_location_id=USGS-\(s.providerID)&limit=50")
    }

    public static func parseLatest(_ data: Data) throws -> [WaterReading] {
        struct Root: Decodable {
            struct F: Decodable { struct P: Decodable { var parameter_code: String; var value: String?; var time: String; var unit_of_measure: String?; var approval_status: String? }; var properties: P }
            var features: [F]
        }
        let map: [String: (WaterReading.Quantity, String)] = ["00010": (.temperatureC, "degC"), "00060": (.flowCFS, "ft^3/s"), "00065": (.gageHeightFt, "ft")]
        var newest: [WaterReading.Quantity: WaterReading] = [:]
        for p in try JSONDecoder().decode(Root.self, from: data).features.map(\.properties) {
            guard let (q, unit) = map[p.parameter_code], p.unit_of_measure == unit, let v = p.value.flatMap(Double.init), let at = NWS.date(p.time) else { continue }
            // -999999 is the USGS "no data" marker. Large negative flows are real where the tide pushes a river upstream.
            guard v > -999_000, q != .temperatureC || (-5...60).contains(v) else { continue }
            if let old = newest[q], old.observedAt >= at { continue }
            newest[q] = WaterReading(quantity: q, value: v, observedAt: at, isProvisional: p.approval_status != "Approved")
        }
        return newest.values.sorted { $0.quantity.rawValue < $1.quantity.rawValue }
    }
}
