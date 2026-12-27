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
        d.species = SpeciesIndex(taxa)
        // The real guide holds only sourced text and openly licensed photos, so pictures of it can be published.
        if ProcessInfo.processInfo.arguments.contains("-realSpecies") {
            let real = AppData.load(from: Bundle.main.resourceURL ?? Bundle.main.bundleURL)
            d.species = real.species; d.speciesSources = real.speciesSources
        }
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

    static let taxa: [Taxon] = [
        Taxon(id: Synthetic.bass, scientificName: "Exemplum primum", commonNames: ["Demo Bass"], aliases: ["Green Demo"], waterClasses: [.freshwater],
              idClues: ["Invented clue: a dark band along the side", "Invented clue: the jaw reaches past the eye"], lookAlikes: [.init(taxonID: Synthetic.lookAlike, distinguishing: "Invented difference: rows of small spots below the band.")]),
        Taxon(id: Synthetic.lookAlike, scientificName: "Exemplum simile", commonNames: ["Demo Spotted Bass"], waterClasses: [.freshwater],
              idClues: ["Invented clue: rows of small spots", "Invented clue: the jaw stops at the eye"], lookAlikes: [.init(taxonID: Synthetic.bass, distinguishing: "Invented difference: one solid band.")]),
        Taxon(id: Synthetic.trout, scientificName: "Exemplum rivi", commonNames: ["Demo Trout"], waterClasses: [.freshwater], idClues: ["Invented clue: pale spots on a dark back"]),
        Taxon(id: Synthetic.sturgeon, scientificName: "Exemplum magnum", commonNames: ["Demo Sturgeon"], waterClasses: [.freshwater, .tidal], idClues: ["Invented clue: bony plates"]),
    ]

    static let places: [AccessPoint] = {
        func p(_ n: Int, _ name: String, _ kinds: [AccessPoint.Kind], _ lat: Double, _ lon: Double, op: AccessPoint.Operation = .open, v: AccessPoint.Verification = .verified) -> AccessPoint {
            AccessPoint(id: "demo-\(n)", sourceID: "demo-access", name: name, kinds: kinds, waterClasses: [.freshwater], waterbodyName: "Demo Lake", latitude: lat, longitude: lon, coordinateQuality: .entrance,
                        access: .public, operation: op, managingAgency: "Synthetic Test Agency", county: "Demo", amenities: .init(parking: .yes, restrooms: .yes, wheelchairAccessible: n == 1 ? .yes : .unknown), fee: n == 2 ? .yes : .no, permitRequired: .no,
                        officialURL: "https://example.com", lastCheckedAt: Synthetic.date("2026-06-01T00:00:00Z"), refreshBy: Synthetic.day("2026-09-01"), verification: v)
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
        let trip = Trip(name: "Demo morning on the lake", startedAt: start.addingTimeInterval(-4 * 3_600), timeZoneID: "America/New_York", place: place, checklist: [.init(text: "Fishing licence", isDone: true), .init(text: "Ruler and scale", isDone: true), .init(text: "Check closures and weather")])
        let photo = try? model.photos.save(picture().jpegData(compressionQuality: 0.9) ?? Data())
        model.edit { j in
            j.start(trip)
            for i in 0..<14 {
                let t = taxa[[0, 0, 1, 2, 0, 1][i % 6]]
                var c = CatchRecord(createdAt: start, caughtAt: start.addingTimeInterval(i < 2 ? Double(-i - 1) * 3_600 : Double(-i) * 11 * 86_400), timeZoneID: "America/New_York", taxonID: t.id, speciesName: t.name, place: place,
                                    length: Synthetic.length("\(12 + i % 5).\([0, 5][i % 2])"), weight: WeightReading(value: Synthetic.n("\(1 + i % 3).4"), unit: .pounds, source: .physical), disposition: i % 3 == 0 ? .kept : .released, tripID: i < 2 ? trip.id : nil, bait: ["Spinner", "Worm", "Spinner"][i % 3], technique: "Casting", notes: i == 0 ? "Overcast, near the old dock." : nil)
                if i < 5, let photo { c.photoIDs = [photo] }
                if i % 4 == 0 { c.place.fix = LocationFix(coordinate: Coordinate(latitude: 33.4 + Double(i) * 0.01, longitude: -83.2), horizontalAccuracy: 10, takenAt: c.caughtAt) }
                j.add(c)
            }
            j.toggleSaved(places[0])
            j.gear = [GearItem(name: "Silver spinner", kind: .lure)]
            j.licences = [LicenceReminder(name: "Demo licence", expires: Synthetic.day("2026-12-31"))]
        }
    }

    /// A drawn fish beside a drawn ruler. No real photo is used.
    static func picture() -> UIImage {
        let size = CGSize(width: 1_200, height: 900)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { c in
            UIColor(red: 0.62, green: 0.5, blue: 0.36, alpha: 1).setFill(); c.fill(CGRect(origin: .zero, size: size))
            for y in stride(from: 0, to: 900, by: 90) { UIColor(white: 0, alpha: 0.13).setFill(); c.fill(CGRect(x: 0, y: y, width: 1_200, height: 5)) }
            let body = UIBezierPath()
            body.move(to: CGPoint(x: 150, y: 400))
            body.addCurve(to: CGPoint(x: 890, y: 390), controlPoint1: CGPoint(x: 330, y: 200), controlPoint2: CGPoint(x: 660, y: 230))
            body.addLine(to: CGPoint(x: 1_050, y: 270)); body.addLine(to: CGPoint(x: 1_010, y: 410)); body.addLine(to: CGPoint(x: 1_050, y: 550)); body.addLine(to: CGPoint(x: 890, y: 430))
            body.addCurve(to: CGPoint(x: 150, y: 400), controlPoint1: CGPoint(x: 660, y: 600), controlPoint2: CGPoint(x: 330, y: 610))
            UIColor(red: 0.36, green: 0.47, blue: 0.33, alpha: 1).setFill(); body.fill()
            UIColor(red: 0.12, green: 0.2, blue: 0.14, alpha: 0.8).setFill(); UIBezierPath(roundedRect: CGRect(x: 330, y: 385, width: 540, height: 34), cornerRadius: 17).fill()
            UIColor.white.setFill(); UIBezierPath(ovalIn: CGRect(x: 235, y: 345, width: 44, height: 44)).fill()
            UIColor.black.setFill(); UIBezierPath(ovalIn: CGRect(x: 246, y: 356, width: 22, height: 22)).fill()
            UIColor(red: 0.95, green: 0.85, blue: 0.4, alpha: 1).setFill(); c.fill(CGRect(x: 240, y: 660, width: 720, height: 70))
            UIColor.black.setFill()
            for i in 0...12 { c.fill(CGRect(x: 240 + i * 60 - (i == 12 ? 4 : 0), y: 660, width: 4, height: i % 6 == 0 ? 50 : 30)) }
        }
    }
}

private struct DemoIdentifier: FishIdentifying {
    var unavailableReason: String? { nil }
    var isDemo: Bool { true }
    func identify(imageData: Data) async throws -> IdentificationOutcome {
        .ambiguous(IdentificationRecord(modelID: "demo", modelVersion: "demo", inferredAt: Synthetic.now, candidates: [.init(taxonID: Synthetic.bass, label: "Demo Bass", score: 0.6), .init(taxonID: Synthetic.lookAlike, label: "Demo Spotted Bass", score: 0.3)], isDemo: true))
    }
}

/// Answers in the providers' own formats, so the real parsers run.
private struct DemoFetcher: HTTPFetching {
    var offline: Bool
    func get(_ url: URL) async throws -> Data {
        if offline { throw ProviderError.offline }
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
