import Foundation

/// Fetches each part of the forecast on its own, so one provider failing never hides another.
public struct ConditionsService: Sendable {
    public let loader: CachedLoader
    public init(loader: CachedLoader) { self.loader = loader }

    private func fresh<T: Sendable>(_ s: LoadState<T>, _ policy: FreshnessPolicy) -> LoadState<T> {
        if case .loaded(let f, _) = s { return .loaded(f, isStale: loader.isStale(f, policy)) }
        return s
    }

    public func grid(at c: Coordinate) async throws -> LoadState<WeatherGrid> {
        try await loader.load(NWS.pointURL(latitude: c.latitude, longitude: c.longitude), policy: .grid, parse: NWS.parseGrid)
    }
    public func hourly(_ grid: WeatherGrid, force: Bool = false) async throws -> LoadState<HourlyForecast> {
        fresh(try await loader.load(grid.hourlyURL, policy: .hourly, force: force, parse: NWS.parseHourly), .hourly)
    }
    public func alerts(at c: Coordinate, force: Bool = false) async throws -> LoadState<[WeatherAlert]> {
        try await loader.load(NWS.alertsURL(latitude: c.latitude, longitude: c.longitude), policy: .alerts, force: force, parse: NWS.parseAlerts)
    }

    public func observation(_ grid: WeatherGrid, force: Bool = false) async throws -> LoadState<WeatherObservation> {
        struct StationRef: Sendable { var id: String; var name: String }
        guard let list = grid.stationsURL else { return .unavailable("No weather station is listed for this place.") }
        let stations = try await loader.load(list, policy: .grid) { try NWS.parseStations($0).map { StationRef(id: $0.id, name: $0.name) } }
        guard let s = stations.value?.first, let url = NWS.observationURL(station: s.id) else {
            if case .failed(let e, _) = stations { return .failed(e, last: nil) }
            return .unavailable("No weather station is listed for this place.")
        }
        let r = try await loader.load(url, policy: .observation, force: force) { try NWS.parseObservation($0, stationName: s.name) }
        // Judge age by when the station measured, not by when the phone asked.
        if case .loaded(let f, _) = r { return .loaded(f, isStale: loader.now().timeIntervalSince(f.value.observedAt) > FreshnessPolicy.observation.staleAfter) }
        return r
    }

    /// Nearest station that offers a parameter, within a distance where it still means something.
    public static func nearest(_ stations: [Station], to c: Coordinate, provider: Station.Provider, parameter: Set<String>, within meters: Double) -> (station: Station, meters: Double)? {
        stations.filter { $0.provider == provider && !parameter.isDisjoint(with: $0.parameters) }
            .map { ($0, c.meters(to: Coordinate(latitude: $0.latitude, longitude: $0.longitude))) }
            .filter { $0.1 <= meters }.min { ($0.1, $0.0.id) < ($1.1, $1.0.id) }.map { (station: $0.0, meters: $0.1) }
    }

    public func tides(_ s: Station, from day: CalendarDate) async throws -> LoadState<[TideEvent]> {
        guard let url = TidesAndCurrents.predictionsURL(s, from: day, days: 3) else { return .unavailable("This station has no usable identifier.") }
        return try await loader.load(url, policy: .tides, parse: TidesAndCurrents.parsePredictions)
    }

    public func coastalWater(_ s: Station, force: Bool = false) async throws -> LoadState<[WaterReading]> {
        var readings: [WaterReading] = []
        var fetchedAt = loader.now()
        var problem: ProviderError?
        let wanted: [(String, String, WaterReading.Quantity)] = [("waterTemperature", "water_temperature", .temperatureC), ("waterLevel", "water_level", .waterLevelFt)]
        for (parameter, product, quantity) in wanted where s.parameters.contains(parameter) {
            guard let url = TidesAndCurrents.latestURL(s, product: product) else { continue }
            let r = try await loader.load(url, policy: .water, force: force) { try TidesAndCurrents.parseLatest($0, quantity: quantity) }
            if case .failed(let e, _) = r { problem = e }
            switch r {
            case .loaded(let f, _), .failed(_, let f?): readings.append(f.value); fetchedAt = min(fetchedAt, f.fetchedAt)
            default: break
            }
        }
        return Self.usable(readings, fetchedAt: fetchedAt, problem: problem, now: loader.now())
    }

    public func river(_ s: Station, force: Bool = false) async throws -> LoadState<[WaterReading]> {
        guard let url = USGSWater.latestURL(s) else { return .unavailable("This gauge has no usable identifier.") }
        let r = try await loader.load(url, policy: .water, force: force, parse: USGSWater.parseLatest)
        switch r {
        case .loaded(let f, _): return Self.usable(f.value, fetchedAt: f.fetchedAt, problem: nil, now: loader.now())
        case .failed(let e, let last): return Self.usable(last?.value ?? [], fetchedAt: last?.fetchedAt ?? loader.now(), problem: e, now: loader.now())
        default: return r
        }
    }

    /// Drops gauges that stopped reporting, and says so instead of showing an old number as if it were today's.
    static func usable(_ all: [WaterReading], fetchedAt: Date, problem: ProviderError?, now: Date) -> LoadState<[WaterReading]> {
        let live = all.filter { $0.age(at: now) != .discontinued }
        if live.isEmpty { return problem.map { .failed($0, last: nil) } ?? .unavailable("This station has no recent reading.") }
        let f = Fetched(value: live, fetchedAt: fetchedAt)
        if let problem { return .failed(problem, last: f) }
        return .loaded(f, isStale: live.contains { $0.age(at: now) == .old })
    }
}
