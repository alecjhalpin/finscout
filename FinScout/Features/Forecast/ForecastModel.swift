import FinScoutCore
import Foundation
import Observation

/// Loads each provider separately so one failure leaves the rest on screen.
@MainActor @Observable
final class ForecastModel {
    struct Nearby<T: Sendable> { var station: Station; var meters: Double; var state: LoadState<T> }

    private(set) var grid: LoadState<WeatherGrid> = .idle
    private(set) var hourly: LoadState<HourlyForecast> = .idle
    private(set) var observation: LoadState<WeatherObservation> = .idle
    private(set) var alerts: LoadState<[WeatherAlert]> = .idle
    private(set) var tides: Nearby<[TideEvent]>?
    private(set) var coast: Nearby<[WaterReading]>?
    private(set) var river: Nearby<[WaterReading]>?
    private(set) var isLoading = false

    var timeZone: TimeZone { grid.value.flatMap { TimeZone(identifier: $0.timeZone) } ?? .current }

    func load(_ place: SavedPlace, stations: [Station], service: ConditionsService, today: CalendarDate, force: Bool = false) async {
        isLoading = true
        defer { isLoading = false }
        let c = place.coordinate
        // A refresh keeps the last answers on screen until the new ones arrive.
        if !force { (grid, hourly, observation, alerts) = (.loading, .loading, .loading, .loading) }
        // A tide station speaks for the water near it; a river gauge for its own reach.
        tides = ConditionsService.nearest(stations, to: c, provider: .noaaTides, parameter: ["tidePrediction"], within: 40_000).map { .init(station: $0.station, meters: $0.meters, state: .loading) }
        coast = ConditionsService.nearest(stations, to: c, provider: .noaaTides, parameter: ["waterTemperature", "waterLevel"], within: 40_000).map { .init(station: $0.station, meters: $0.meters, state: .loading) }
        river = ConditionsService.nearest(stations, to: c, provider: .usgs, parameter: ["waterTemperature", "flow", "gageHeight"], within: 40_000).map { .init(station: $0.station, meters: $0.meters, state: .loading) }

        async let a = try? service.alerts(at: c, force: force)
        async let t = tideState(service, today)
        async let w = coastState(service, force)
        async let r = riverState(service, force)
        let g = try? await service.grid(at: c)
        guard !Task.isCancelled else { return }
        grid = g ?? .idle
        if let value = grid.value {
            async let h = try? service.hourly(value, force: force)
            async let o = try? service.observation(value, force: force)
            hourly = await h ?? .idle
            observation = await o ?? .idle
        } else if case .failed(let e, _) = grid {
            hourly = .failed(e, last: nil)
            observation = .failed(e, last: nil)
        }
        alerts = await a ?? .idle
        if let s = await t { tides?.state = s }
        if let s = await w { coast?.state = s }
        if let s = await r { river?.state = s }
    }

    private func tideState(_ s: ConditionsService, _ day: CalendarDate) async -> LoadState<[TideEvent]>? {
        guard let st = tides?.station else { return nil }
        return try? await s.tides(st, from: day)
    }
    private func coastState(_ s: ConditionsService, _ force: Bool) async -> LoadState<[WaterReading]>? {
        guard let st = coast?.station else { return nil }
        return try? await s.coastalWater(st, force: force)
    }
    private func riverState(_ s: ConditionsService, _ force: Bool) async -> LoadState<[WaterReading]>? {
        guard let st = river?.station else { return nil }
        return try? await s.river(st, force: force)
    }
}
