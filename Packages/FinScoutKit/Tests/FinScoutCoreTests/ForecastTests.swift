import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic
private func sample(_ path: String) throws -> Data {
    try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("Samples/" + path))
}
private actor StubFetcher: HTTPFetching {
    var result: Result<Data, ProviderError>
    private(set) var calls = 0
    init(_ r: Result<Data, ProviderError>) { result = r }
    func set(_ r: Result<Data, ProviderError>) { result = r }
    func get(_ url: URL) async throws -> Data { calls += 1; return try result.get() }
}

@Suite("NWS parser, live samples") struct NWSTests {
    @Test func grid() throws {
        let g = try NWS.parseGrid(sample("nws/points-coast.json"))
        #expect(g.timeZone == "America/New_York")
        #expect(g.hourlyURL.absoluteString.hasSuffix("/forecast/hourly"))
        #expect(throws: (any Error).self) { try NWS.parseGrid(sample("nws/error-point-outside-us.json")) }
    }
    @Test func linksToOtherHostsAreIgnored() {
        let d = Data(#"{"properties":{"forecastHourly":"https://evil.example/x"}}"#.utf8)
        #expect(throws: ProviderError.notCovered) { try NWS.parseGrid(d) }
    }
    @Test(arguments: ["coast", "inland"]) func hourly(place: String) throws {
        let f = try NWS.parseHourly(sample("nws/forecast-hourly-\(place).json"))
        #expect(f.periods.count > 100)
        #expect(f.issuedAt != nil)
        #expect(f.periods.allSatisfy { $0.temperatureF != nil && $0.windMPH != nil && !$0.summary.isEmpty })
        #expect(zip(f.periods, f.periods.dropFirst()).allSatisfy { $0.end == $1.start })
    }
    @Test func observation() throws {
        let stations = try NWS.parseStations(sample("nws/stations-coast.json"))
        #expect(!stations.isEmpty)
        let o = try NWS.parseObservation(sample("nws/observation-latest-coast.json"), stationName: stations[0].name)
        #expect(o.observedAt > S.date("2026-12-26T00:00:00Z"))
        // A null or unexpected unit stays missing rather than becoming zero.
        let odd = Data(#"{"properties":{"timestamp":"2026-12-27T00:00:00+00:00","temperature":{"value":50,"unitCode":"wmoUnit:degF"},"windSpeed":{"value":null,"unitCode":"wmoUnit:km_h-1"}}}"#.utf8)
        let p = try NWS.parseObservation(odd, stationName: nil)
        #expect(p.temperatureC == nil && p.windKPH == nil)
    }
    @Test func alerts() throws {
        #expect(try NWS.parseAlerts(sample("nws/alerts-active-amz354.json")).isEmpty)
        let a = try NWS.parseAlerts(sample("nws/alerts-active-ga.json"))
        #expect(!a.isEmpty && a.allSatisfy { !$0.event.isEmpty })
        let ended = WeatherAlert(id: "x", event: "e", severity: "Minor", details: "", endsAt: S.now)
        #expect(!ended.isCurrent(at: S.now) && ended.isCurrent(at: S.now.addingTimeInterval(-1)))
        #expect(throws: (any Error).self) { try NWS.parseAlerts(Data("{}".utf8)) }
    }
    @Test func pointsAreRounded() {
        #expect(NWS.pointURL(latitude: 33.123456, longitude: -84.987654).absoluteString == "https://api.weather.gov/points/33.12,-84.99")
        #expect(NWS.pointURL(latitude: 33, longitude: -84.5).absoluteString == "https://api.weather.gov/points/33,-84.5")
        #expect(NWS.observationURL(station: "../x") == nil)
    }
}

@Suite("Water parsers, live samples") struct WaterTests {
    @Test func tides() throws {
        let t = try TidesAndCurrents.parsePredictions(sample("coops/predictions-hilo-8670870.json"))
        #expect(t.count >= 3)
        #expect(zip(t, t.dropFirst()).allSatisfy { $0.kind != $1.kind && $0.at < $1.at })
        do { _ = try TidesAndCurrents.parsePredictions(sample("coops/error-unknown-station.json")); Issue.record("no error") } catch let e as ProviderError {
            guard case .refused(let m) = e else { Issue.record("\(e)"); return }
            #expect(m.hasPrefix("The station is not"))
        }
    }
    @Test func levels() throws {
        let r = try TidesAndCurrents.parseLatest(sample("coops/water-level-latest-8670870.json"), quantity: .waterLevelFt)
        #expect(r.isProvisional)
    }
    @Test func temperatureIsRequestedInCelsius() {
        let s = Station(id: "noaa-8670870", provider: .noaaTides, name: "", latitude: 0, longitude: 0, waterClasses: [], parameters: [])
        #expect(TidesAndCurrents.latestURL(s, product: "water_temperature")!.query!.contains("units=metric"))
        #expect(TidesAndCurrents.predictionsURL(s, from: S.day("2026-01-02"), days: 2)!.query!.contains("begin_date=20260102&range=48"))
        var bad = s; bad.id = "noaa-1&x=2"
        #expect(TidesAndCurrents.latestURL(bad, product: "wind") == nil)
    }
    @Test func usgs() throws {
        let t = try USGSWater.parseLatest(sample("usgs/latest-continuous-ga-temperature.json"))
        #expect(t.map(\.quantity) == [.temperatureC])
        #expect(try USGSWater.parseLatest(sample("usgs/latest-continuous-ga-flow.json")).map(\.quantity) == [.flowCFS])
        #expect(throws: (any Error).self) { try USGSWater.parseLatest(sample("usgs/error-bad-parameter.json")) }
        #expect(try URLSessionFetcher.reason(in: sample("usgs/error-bad-parameter.json")) != nil)
    }
    @Test func tidalReverseFlowIsKept() throws {
        func parse(_ v: String) throws -> Double? {
            try USGSWater.parseLatest(Data("{\"features\":[{\"properties\":{\"parameter_code\":\"00060\",\"value\":\"\(v)\",\"time\":\"2026-12-27T00:00:00+00:00\",\"unit_of_measure\":\"ft^3/s\"}}]}".utf8)).first?.value
        }
        #expect(try parse("-209000") == -209_000)
        #expect(try parse("-999999") == nil)
    }
    @Test func oldReadingsAreNotCurrent() {
        func age(_ s: String) -> WaterReading.Age { WaterReading(quantity: .flowCFS, value: 1, observedAt: S.date(s), isProvisional: true).age(at: S.now) }
        #expect(age("2026-06-15T15:00:00Z") == .current)
        #expect(age("2026-06-15T10:00:00Z") == .old)
        #expect(age("2019-06-15T10:00:00Z") == .discontinued)
    }
}

@Suite("Cached loading") struct CacheTests {
    @Test("FC-01 fresh, offline and unreadable") func states() async throws {
        let cache = ResponseCache(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let url = URL(string: "https://example.com/a")!
        let fetcher = StubFetcher(.success(Data("1".utf8)))
        let parse: @Sendable (Data) throws -> Int = { guard let n = Int(String(decoding: $0, as: UTF8.self)) else { throw ProviderError.unreadable("x") }; return n }
        let policy = FreshnessPolicy(refreshAfter: 60, staleAfter: 600)
        func loader(_ t: TimeInterval) -> CachedLoader { CachedLoader(fetcher: fetcher, cache: cache, now: { S.now.addingTimeInterval(t) }) }

        guard case .loaded(let a, false) = try await loader(0).load(url, policy: policy, parse: parse) else { Issue.record("not loaded"); return }
        #expect(a.value == 1)
        _ = try await loader(30).load(url, policy: policy, parse: parse)
        #expect(await fetcher.calls == 1)
        await fetcher.set(.failure(.offline))
        guard case .failed(.offline, let last?) = try await loader(900).load(url, policy: policy, parse: parse) else { Issue.record("no fallback"); return }
        #expect(last.fetchedAt == S.now && loader(900).isStale(last, policy) && !loader(500).isStale(last, policy))
        // An error page never replaces good data.
        await fetcher.set(.success(Data("<html>".utf8)))
        guard case .failed(.unreadable, let kept?) = try await loader(1000).load(url, policy: policy, parse: parse) else { Issue.record("cached garbage"); return }
        #expect(kept.value == 1)
        // A clock set back does not make the cache look fresh forever.
        await fetcher.set(.success(Data("2".utf8)))
        #expect(try await loader(-9_000).load(url, policy: policy, parse: parse).value == 2)
    }
}

@Suite("Sun, moon and activity") struct AstronomyTests {
    /// Reference times computed with PyEphem 4 (independent implementation), upper limb with 34 arcminutes of refraction.
    @Test(arguments: [
        (33.75, -84.39, "2026-06-21", ["2026-06-21T09:58:20Z", "2026-06-21T10:27:28Z", "2026-06-22T00:51:23Z", "2026-06-22T01:20:30Z"]),
        (33.75, -84.39, "2026-12-21", ["2026-12-21T12:10:45Z", "2026-12-21T12:38:25Z", "2026-12-21T22:33:03Z", "2026-12-21T23:00:43Z"]),
        (32.08, -81.09, "2026-03-20", ["2026-03-20T11:03:37Z", "2026-03-20T11:28:00Z", "2026-03-20T23:35:56Z", "2026-03-21T00:00:22Z"]),
        (47.61, -122.33, "2026-06-21", ["2026-06-21T11:30:48Z", "2026-06-21T12:11:35Z", "2026-06-22T04:10:48Z", "2026-06-22T04:51:35Z"]),
    ]) func sun(lat: Double, lon: Double, day: String, expected: [String]) throws {
        let t = Astronomy.sunTimes(latitude: lat, longitude: lon, on: S.day(day), in: TimeZone(identifier: lon < -100 ? "America/Los_Angeles" : "America/New_York")!)
        for (got, want) in zip([t.civilDawn, t.sunrise, t.sunset, t.civilDusk], expected) {
            #expect(abs(try #require(got).timeIntervalSince(S.date(want))) < 60, "\(got!) vs \(want)")
        }
    }
    @Test func polarNight() {
        let t = Astronomy.sunTimes(latitude: 71.3, longitude: -156.8, on: S.day("2026-12-21"), in: TimeZone(identifier: "America/Anchorage")!)
        #expect(t.sunrise == nil && t.sunset == nil)
    }
    @Test func moon() {
        for (at, lit) in [("2026-01-03T10:03:00Z", 0.999), ("2026-06-15T02:54:00Z", 0.002), ("2026-12-27T12:00:00Z", 0.834), ("2026-08-20T00:00:00Z", 0.490)] {
            #expect(abs(Astronomy.moon(at: S.date(at)).illumination - lit) < 0.012, "\(at)")
        }
        #expect(Astronomy.moon(at: S.date("2026-01-03T10:03:00Z")).name == "Full moon")
        #expect(Astronomy.moon(at: S.date("2026-08-20T00:00:00Z")).name == "First quarter")
        #expect(Astronomy.moon(at: S.date("2026-12-27T12:00:00Z")).name == "Waning gibbous")
    }
    @Test("FC-02 storms are never rated") func activity() {
        let sun = SunTimes(civilDawn: nil, sunrise: S.date("2026-06-15T10:30:00Z"), sunset: S.date("2026-06-16T00:50:00Z"), civilDusk: nil)
        func hour(_ start: String, wind: String?, _ text: String) -> HourlyPeriod {
            HourlyPeriod(start: S.date(start), end: S.date(start).addingTimeInterval(3600), isDaytime: true, windText: wind, summary: text)
        }
        #expect(ActivityEstimate.estimate(for: hour("2026-06-15T10:00:00Z", wind: "5 to 10 mph", "Sunny"), sun: sun).level == .higher)
        #expect(ActivityEstimate.estimate(for: hour("2026-06-15T10:00:00Z", wind: "5 mph", "Chance Thunderstorms"), sun: sun).level == .notRated)
        #expect(ActivityEstimate.estimate(for: hour("2026-06-15T16:00:00Z", wind: "25 mph", "Sunny"), sun: sun).level == .lower)
        #expect(ActivityEstimate.estimate(for: hour("2026-06-15T16:00:00Z", wind: nil, "Sunny"), sun: sun).level == .notRated)
    }

    @Test func outlookNeverOversells() {
        #expect(ActivityEstimate.outlook([]) == .init(level: .notRated, higher: 0, rated: 0, total: 0))
        #expect(ActivityEstimate.outlook([.notRated, .notRated]).level == .notRated)
        #expect(ActivityEstimate.outlook([.higher, .typical, .notRated]) == .init(level: .typical, higher: 1, rated: 2, total: 3))
        #expect(ActivityEstimate.outlook([.higher, .higher, .lower]).level == .higher)
        #expect(ActivityEstimate.outlook([.lower, .higher]).level == .lower)
    }
}
