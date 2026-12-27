#if DEBUG
import FinScoutCore
import FinScoutFixtures
import SwiftUI
import UIKit

/// Invented data for tests and screenshots, started with the launch argument "-demo". Release builds do not contain it.
@MainActor
enum Demo {
    static var isRequested: Bool { ProcessInfo.processInfo.arguments.contains("-demo") }

    static func model() -> AppModel? {
        guard isRequested else { return nil }
        let folder = FileManager.default.temporaryDirectory.appending(path: "FinScoutDemo")
        try? FileManager.default.removeItem(at: folder)
        let defaults = UserDefaults(suiteName: "demo") ?? .standard
        defaults.removePersistentDomain(forName: "demo")

        var d = AppData()
        d.manifestVersion = "demo"
        d.rules = Synthetic.pack()
        // The guide holds only sourced text and openly licensed photos, so it is real here too. The rules and places are not.
        if let pack = species { d.species = SpeciesIndex(pack.taxa); d.speciesSources = pack.sources }
        d.access = AccessPack(version: "demo", dataClass: .synthetic, sources: [Synthetic.source("demo-access")], points: places)
        d.stations = stations
        let offline = ProcessInfo.processInfo.arguments.contains("-offline")
        let model = AppModel(data: d, identifier: DemoIdentifier(), evaluator: RuleEvaluator(environment: .testing), fetcher: DemoFetcher(offline: offline),
                             directory: folder, caches: folder, defaults: defaults, isDemo: true, now: { Synthetic.now })
        model.preferences.hasSeenIntro = !ProcessInfo.processInfo.arguments.contains("-showIntro")
        model.preferences.homeJurisdictionID = Synthetic.state
        model.preferences.forecastPlace = SavedPlace(name: "Demo Lake", coordinate: Coordinate(latitude: 33.4, longitude: -83.2))
        if !ProcessInfo.processInfo.arguments.contains("-empty") { fill(model) }
        return model
    }

    /// The bundled guide, with four fish answering to the invented rules' names.
    static let species: SpeciesPack? = {
        guard let u = Bundle.main.url(forResource: "species", withExtension: "json"), var text = try? String(contentsOf: u, encoding: .utf8) else { return nil }
        for (real, demo) in [("itis-168160", Synthetic.bass), ("itis-168161", Synthetic.lookAlike), ("itis-161989", Synthetic.trout), ("itis-553269", Synthetic.sturgeon)] {
            text = text.replacingOccurrences(of: "\"\(real)\"", with: "\"\(demo)\"")
        }
        return try? FinScoutJSON.decoder().decode(SpeciesPack.self, from: Data(text.utf8))
    }()
    private static func fish(_ name: String) -> Taxon? { species?.taxa.first { $0.name == name } }

    /// A licensed photo of the species, by its place in the guide's gallery.
    static func photo(_ file: String) -> UIImage? {
        Bundle.main.url(forResource: (file as NSString).lastPathComponent, withExtension: nil).flatMap { UIImage(contentsOfFile: $0.path) }
    }
    static var scanPhoto: String { fish("Largemouth Bass")?.images.dropFirst().first?.file ?? "" }

    static let places: [AccessPoint] = {
        func p(_ n: Int, _ name: String, _ kinds: [AccessPoint.Kind], _ lat: Double, _ lon: Double, op: AccessPoint.Operation = .open, v: AccessPoint.Verification = .verified) -> AccessPoint {
            var place = AccessPoint(id: "demo-\(n)", sourceID: "demo-access", name: name, kinds: kinds, waterClasses: [.freshwater], waterbodyName: "Demo Lake", latitude: lat, longitude: lon, coordinateQuality: .entrance,
                        access: .public, operation: op, managingAgency: "Synthetic Test Agency", county: "Demo", amenities: .init(parking: .yes, restrooms: .yes, wheelchairAccessible: n == 1 ? .yes : .unknown), fee: n == 2 ? .yes : .no, permitRequired: .no,
                        officialURL: "https://example.com", lastCheckedAt: Synthetic.date("2026-06-01T00:00:00Z"), refreshBy: Synthetic.day("2026-09-01"), verification: v)
            if n == 2 { place.hours = "Demo hours: open Saturday to Monday only, sunrise to sunset" }
            return place
        }
        return [p(1, "Demo North Ramp", [.boatRamp, .dock], 33.52, -83.28), p(2, "Demo Pier Park", [.pier, .bank], 33.41, -83.19), p(3, "Demo Mill Launch", [.carryInLaunch], 33.33, -83.36), p(4, "Demo Closed Ramp", [.boatRamp], 33.45, -83.05, op: .closed), p(5, "Demo Old Landing", [.bank], 33.38, -83.45, v: .unverified)]
    }()

    static let stations: StationPack? = try? FinScoutJSON.decoder().decode(StationPack.self, from: Data("""
    {"schemaVersion":1,"version":"demo","dataClass":"synthetic","sources":[],"stations":[
    {"id":"noaa-0000001","provider":"noaaTides","name":"Demo Tide Station","latitude":33.45,"longitude":-83.2,"waterClasses":["tidal"],"parameters":["tidePrediction","waterTemperature"],"officialURL":"https://example.com"},
    {"id":"usgs-00000001","provider":"usgs","name":"Demo River at Demo Bridge","latitude":33.38,"longitude":-83.25,"waterClasses":["freshwater"],"parameters":["waterTemperature","flow","gageHeight"],"officialURL":"https://example.com"}]}
    """.utf8))

    private static func fill(_ model: AppModel) {
        let start = Synthetic.now
        let place = RecordedPlace(jurisdictionID: Synthetic.state, waterbodyID: Synthetic.lake, name: "Demo Lake", waterClass: .freshwater)
        let trip = Trip(name: "Demo morning on the lake", startedAt: start.addingTimeInterval(-4 * 3_600), timeZoneID: "America/New_York", place: place, checklist: [.init(text: "Fishing license", isDone: true), .init(text: "Ruler and scale", isDone: true), .init(text: "Check closures and weather")])
        // Species, picture, length, weight, days ago. The first four are today's trip.
        let log: [(String, Int, String, String?, Int, Disposition)] = [
            ("Largemouth Bass", 0, "18.5", "3.4", 0, .kept), ("Brown Trout", 1, "14.0", nil, 0, .kept), ("Black Crappie", 0, "11.5", "1.1", 0, .kept), ("Spotted Bass", 0, "12.0", nil, 0, .released),
            ("Rainbow Trout", 1, "16.8", "1.9", 6, .released), ("Bluegill", 1, "7.6", nil, 9, .released), ("Smallmouth Bass", 0, "17.1", "2.8", 15, .released), ("Chain Pickerel", 0, "22.5", "3.1", 21, .released), ("Yellow Perch", 0, "10.2", nil, 30, .kept),
            ("Channel Catfish", 0, "24.6", "5.2", 41, .released), ("Red Drum", 1, "26.0", "6.8", 58, .released), ("Largemouth Bass", 1, "15.5", "2.1", 74, .released), ("Bluegill", 2, "6.9", nil, 88, .released), ("Largemouth Bass", 2, "9.5", nil, 103, .released),
        ]
        model.edit { j in
            j.start(trip)
            for (i, e) in log.enumerated() {
                guard let t = fish(e.0) else { continue }
                var c = CatchRecord(createdAt: start, caughtAt: start.addingTimeInterval(e.4 == 0 ? Double(-i - 1) * 2_400 : Double(-e.4) * 86_400), timeZoneID: "America/New_York", taxonID: t.id, speciesName: t.name, place: place,
                                    length: Synthetic.length(e.2), weight: e.3.map { WeightReading(value: Synthetic.n($0), unit: .pounds, source: .physical) }, disposition: e.5, tripID: e.4 == 0 ? trip.id : nil, bait: ["Spinner", "Worm", "Spinner"][i % 3], technique: "Casting", notes: i == 0 ? "Overcast, near the old dock." : nil)
                if t.images.indices.contains(e.1), let d = photo(t.images[e.1].file)?.jpegData(compressionQuality: 0.9), let id = try? model.photos.save(d) { c.photoIDs = [id] }
                if i % 4 == 0 { c.place.fix = LocationFix(coordinate: Coordinate(latitude: 33.4 + Double(i) * 0.01, longitude: -83.2), horizontalAccuracy: 10, takenAt: c.caughtAt) }
                j.add(c)
            }
            j.toggleSaved(places[0])
            j.gear = [GearItem(name: "Silver spinner", kind: .lure)]
            j.licences = [LicenceReminder(name: "Demo license", expires: Synthetic.day("2026-12-31"))]
        }
    }
}

private struct DemoIdentifier: FishIdentifying {
    var unavailableReason: String? { nil }
    var isDemo: Bool { true }
    func identify(imageData: Data) async throws -> IdentificationOutcome {
        .ambiguous(IdentificationRecord(modelID: "demo", modelVersion: "demo", inferredAt: Synthetic.now, candidates: [.init(taxonID: Synthetic.bass, label: "Largemouth Bass", score: 0.6), .init(taxonID: Synthetic.lookAlike, label: "Spotted Bass", score: 0.3)], isDemo: true))
    }
}

/// Answers in the providers' own formats, so the real parsers run.
private struct DemoFetcher: HTTPFetching {
    var offline: Bool
    /// Answers each address once and then loses the connection, to show how saved data looks.
    private let answered = Answered()
    private actor Answered { var urls: Set<URL> = []; func isFirst(_ u: URL) -> Bool { urls.insert(u).inserted } }
    init(offline: Bool) { self.offline = offline }

    func get(_ url: URL) async throws -> Data {
        let arguments = ProcessInfo.processInfo.arguments
        if offline { throw ProviderError.offline }
        if arguments.contains("-slow") { try await Task.sleep(for: .seconds(60)) }
        if arguments.contains("-offlineAfterFirst"), await !answered.isFirst(url) { throw ProviderError.offline }
        let iso = ISO8601DateFormatter(), s = url.absoluteString
        let object: [String: Any]
        if s.contains("/points/") {
            object = ["properties": ["forecastHourly": "https://api.weather.gov/demo/hourly", "observationStations": "https://api.weather.gov/demo/stations", "timeZone": "America/New_York"]]
        } else if s.hasSuffix("/hourly") {
            let words = ["Partly Sunny", "Mostly Cloudy", "Cloudy", "Chance Showers", "Slight Chance Thunderstorms", "Partly Cloudy", "Mostly Clear", "Clear"]
            object = ["properties": ["updateTime": iso.string(from: Synthetic.now.addingTimeInterval(-3_600)), "periods": (0..<140).map { i -> [String: Any] in
                let at = Synthetic.now.addingTimeInterval(Double(i) * 3_600), hour = (12 + i) % 24
                return ["startTime": iso.string(from: at), "endTime": iso.string(from: at.addingTimeInterval(3_600)), "isDaytime": (6..<21).contains(hour), "temperature": 72 + Int(10 * sin(Double(hour - 9) * .pi / 12)), "temperatureUnit": "F",
                        "probabilityOfPrecipitation": ["value": (i * 7) % 50, "unitCode": "wmoUnit:percent"], "windSpeed": "\(4 + i % 9) mph", "windDirection": ["SW", "W", "S"][i % 3], "shortForecast": words[(i / 2) % words.count]]
            }]]
        } else if s.hasSuffix("/stations") {
            object = ["features": [["properties": ["stationIdentifier": "KDEMO", "name": "Demo Airfield"]]]]
        } else if s.contains("/observations/") {
            object = ["properties": ["timestamp": iso.string(from: Synthetic.now.addingTimeInterval(-1_200)), "textDescription": "Partly Cloudy", "temperature": ["value": 24.4, "unitCode": "wmoUnit:degC"], "windSpeed": ["value": 11.2, "unitCode": "wmoUnit:km_h-1"], "windDirection": ["value": 225, "unitCode": "wmoUnit:degree_(angle)"]]]
        } else if s.contains("/alerts/") {
            object = ["features": [["properties": ["id": "demo", "event": "Demo Wind Advisory", "severity": "Moderate", "headline": "Invented alert for testing", "description": "This is not a real warning.", "senderName": "Demo", "status": "Actual", "messageType": "Alert", "ends": iso.string(from: Synthetic.now.addingTimeInterval(20_000))]]]]
        } else if s.contains("product=predictions") {
            object = ["predictions": [["t": "2026-06-15 10:12", "v": "0.4", "type": "L"], ["t": "2026-06-15 16:40", "v": "6.8", "type": "H"], ["t": "2026-06-15 22:51", "v": "0.9", "type": "L"], ["t": "2026-06-16 05:02", "v": "7.4", "type": "H"], ["t": "2026-06-16 11:03", "v": "0.2", "type": "L"]]]
        } else if s.contains("product=water_temperature") {
            object = ["data": [["t": "2026-06-15 15:48", "v": "25.1"]]]
        } else if s.contains("usgs") {
            func f(_ code: String, _ v: String, _ unit: String) -> [String: Any] { ["properties": ["parameter_code": code, "value": v, "unit_of_measure": unit, "time": "2026-06-15T15:30:00+00:00", "approval_status": "Provisional"]] }
            object = ["features": [f("00010", "22.8", "degC"), f("00060", "412", "ft^3/s"), f("00065", "3.21", "ft")]]
        } else { throw ProviderError.notCovered }
        return try JSONSerialization.data(withJSONObject: object)
    }
}
#endif
