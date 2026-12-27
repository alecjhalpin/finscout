import FinScoutCore
import Foundation

// Calls the real US government services through the app's own code, for two fixed public places.
// Usage: livecheck <stations.json>. Exits with 1 if any service that should answer does not.
let file = URL(filePath: CommandLine.arguments[1])
let stations = try PackStore(directory: file.deletingLastPathComponent()).load(StationPack.self, file.lastPathComponent).stations
let folder = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
let service = ConditionsService(loader: CachedLoader(fetcher: URLSessionFetcher(), cache: ResponseCache(directory: folder)))
var failures = 0

@MainActor func report<T: Sendable>(_ name: String, _ describe: (T) -> String?, _ load: () async throws -> LoadState<T>) async -> T? {
    do {
        let state = try await load()
        if case .loaded(let f, _) = state, let text = describe(f.value) { print("ok    \(name): \(text)"); return f.value }
        print("FAIL  \(name): \(state)".prefix(300))
    } catch { print("FAIL  \(name): \(error)") }
    failures += 1
    return nil
}

for (place, c) in [("Lake Lanier", Coordinate(latitude: 34.24, longitude: -83.95)), ("Savannah coast", Coordinate(latitude: 32.03, longitude: -80.90))] {
    print("== \(place)")
    if let grid = await report("weather grid", { $0.timeZone }, { try await service.grid(at: c) }) {
        _ = await report("hourly forecast", { $0.periods.isEmpty ? nil : "\($0.periods.count) hours" }, { try await service.hourly(grid) })
        _ = await report("observation", { "\($0)".prefix(160).description }, { try await service.observation(grid) })
    }
    _ = await report("warnings", { "\($0.count) in force" }, { try await service.alerts(at: c) })
    if let s = ConditionsService.nearest(stations, to: c, provider: .noaaTides, parameter: ["tidePrediction"], within: 40_000)?.station {
        _ = await report("tides at \(s.name)", { $0.isEmpty ? nil : "\($0.count) tides" }, { try await service.tides(s, from: CalendarDate(Date(), in: TimeZone(identifier: "America/New_York")!)) })
    }
    if let s = ConditionsService.nearest(stations, to: c, provider: .noaaTides, parameter: ["waterTemperature", "waterLevel"], within: 40_000)?.station {
        _ = await report("coastal water at \(s.name)", { $0.isEmpty ? nil : "\($0.count) readings" }, { try await service.coastalWater(s) })
    }
    if let s = ConditionsService.nearest(stations, to: c, provider: .usgs, parameter: ["waterTemperature", "flow", "gageHeight"], within: 40_000)?.station {
        _ = await report("river gauge at \(s.name)", { $0.isEmpty ? nil : "\($0.count) readings" }, { try await service.river(s) })
    }
}
print(failures == 0 ? "All live services answered." : "\(failures) live checks failed.")
exit(failures == 0 ? 0 : 1)
