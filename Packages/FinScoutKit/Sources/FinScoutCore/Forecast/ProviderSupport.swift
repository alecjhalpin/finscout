import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public protocol HTTPFetching: Sendable {
    func get(_ url: URL) async throws -> Data
}

public enum ProviderError: Error, Hashable, Sendable {
    case offline
    case rateLimited
    case notCovered
    case server(Int)
    case unreadable(String)
    /// The provider answered, and said why it has no data.
    case refused(String)

    public var message: String {
        switch self {
        case .offline: return "No connection."
        case .rateLimited: return "The provider is limiting requests. Try again in a few minutes."
        case .notCovered: return "The provider does not cover this location."
        case .server: return "The provider is not responding properly."
        case .unreadable: return "The provider sent data FinScout could not read."
        case .refused(let m): return m
        }
    }
}

public struct URLSessionFetcher: HTTPFetching {
    private let session: URLSession
    public init() {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 20
        c.httpAdditionalHeaders = ["User-Agent": "FinScout-iOS", "Accept": "application/geo+json, application/json"]
        session = URLSession(configuration: c)
    }
    public func get(_ url: URL) async throws -> Data {
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(from: url)
        } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch is URLError {
            throw ProviderError.offline
        }
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        switch code {
        case 200..<300: return data
        case 400: throw ProviderError.refused(Self.reason(in: data) ?? "The provider did not accept the request.")
        case 404: throw ProviderError.notCovered
        case 429: throw ProviderError.rateLimited
        default: throw ProviderError.server(code)
        }
    }
}

extension URLSessionFetcher {
    /// NOAA CO-OPS puts its reason in error.message, USGS in description.
    static func reason(in data: Data) -> String? {
        struct Body: Decodable { struct E: Decodable { var message: String? }; var error: E?; var description: String? }
        let b = try? JSONDecoder().decode(Body.self, from: data)
        return (b?.error?.message ?? b?.description)?.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// How long a kind of data stays useful. Proposed app settings, not provider rules.
public struct FreshnessPolicy: Sendable, Hashable {
    public var refreshAfter: TimeInterval
    public var staleAfter: TimeInterval
    public init(refreshAfter: TimeInterval, staleAfter: TimeInterval) { self.refreshAfter = refreshAfter; self.staleAfter = staleAfter }
    public static let alerts = FreshnessPolicy(refreshAfter: 300, staleAfter: 900)
    public static let observation = FreshnessPolicy(refreshAfter: 900, staleAfter: 7_200)
    public static let hourly = FreshnessPolicy(refreshAfter: 3_600, staleAfter: 21_600)
    public static let grid = FreshnessPolicy(refreshAfter: 604_800, staleAfter: 2_592_000)
    public static let tides = FreshnessPolicy(refreshAfter: 2_592_000, staleAfter: 31_536_000)
    public static let water = FreshnessPolicy(refreshAfter: 900, staleAfter: 10_800)
}

public struct Fetched<Value: Sendable>: Sendable {
    public var value: Value
    public var fetchedAt: Date
    public init(value: Value, fetchedAt: Date) { self.value = value; self.fetchedAt = fetchedAt }
}

/// Keeps "nothing there", "old", "not available" and "failed" apart, so the screen never blurs them.
public enum LoadState<Value: Sendable>: Sendable {
    case idle
    case loading
    case loaded(Fetched<Value>, isStale: Bool)
    case failed(ProviderError, last: Fetched<Value>?)
    case unavailable(String)

    public var value: Value? {
        switch self {
        case .loaded(let f, _): return f.value
        case .failed(_, let last): return last?.value
        default: return nil
        }
    }
}

/// Raw provider responses kept on disk, one file per address.
public actor ResponseCache {
    private struct Entry: Codable { var fetchedAt: Date; var body: Data }
    private let directory: URL
    public init(directory: URL) { self.directory = directory }

    private func file(_ url: URL) -> URL {
        directory.appendingPathComponent(SHA256Digest.hex(Data(url.absoluteString.utf8)) + ".json")
    }
    public func read(_ url: URL) -> Fetched<Data>? {
        guard let d = try? Data(contentsOf: file(url)), let e = try? FinScoutJSON.decoder().decode(Entry.self, from: d) else { return nil }
        return Fetched(value: e.body, fetchedAt: e.fetchedAt)
    }
    public func write(_ url: URL, _ body: Data, at date: Date) {
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        if let d = try? FinScoutJSON.encoder(pretty: false).encode(Entry(fetchedAt: date, body: body)) { try? d.write(to: file(url), options: .atomic) }
    }
    public func clear() { try? FileManager.default.removeItem(at: directory) }
    public func size() -> Int {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
    }
}

public struct CachedLoader: Sendable {
    public let fetcher: any HTTPFetching
    public let cache: ResponseCache
    public let now: @Sendable () -> Date
    public init(fetcher: any HTTPFetching, cache: ResponseCache, now: @escaping @Sendable () -> Date = { Date() }) {
        self.fetcher = fetcher; self.cache = cache; self.now = now
    }

    /// Only a response that parses is cached, so an error page can never masquerade as data later.
    public func load<T: Sendable>(_ url: URL, policy: FreshnessPolicy, force: Bool = false, parse: @Sendable (Data) throws -> T) async throws -> LoadState<T> {
        let saved = await cache.read(url).flatMap { f in (try? parse(f.value)).map { Fetched(value: $0, fetchedAt: f.fetchedAt) } }
        if let saved, !force {
            let age = now().timeIntervalSince(saved.fetchedAt)
            if age >= 0 && age < policy.refreshAfter { return .loaded(saved, isStale: false) }
        }
        do {
            let data = try await fetcher.get(url)
            let value = try parse(data)
            await cache.write(url, data, at: now())
            return .loaded(Fetched(value: value, fetchedAt: now()), isStale: false)
        } catch let e as CancellationError {
            throw e
        } catch {
            let problem = error as? ProviderError ?? .unreadable(String(describing: type(of: error)))
            return .failed(problem, last: saved)
        }
    }

    public func isStale<T>(_ f: Fetched<T>, _ policy: FreshnessPolicy) -> Bool {
        let age = now().timeIntervalSince(f.fetchedAt)
        return age < -300 || age > policy.staleAfter
    }
}
