import Foundation
import Testing
@testable import FinScoutCore

/// The rows here are invented. A real agency response must never be added to this repository.
@Suite struct LiveAccessTests {
    static let fetched = ISO8601DateFormatter().date(from: "2026-12-27T03:00:00Z")!
    private func sample(_ f: String) throws -> Data { try Data(contentsOf: Bundle.module.resourceURL!.appendingPathComponent("Samples/" + f)) }
    private func rules(minimum: Int = 1) throws -> LiveAccessRules {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../data/live-access-us-ga.json").standardized
        var r = try FinScoutJSON.decoder().decode(LiveAccessRules.self, from: Data(contentsOf: root))
        r.minimumPlausibleRows = minimum
        r.closures.comparedAt = Self.fetched   // The real date moves with every closures check; these tests need a fixed one.
        return r
    }

    @Test func producesTheExpectedPoints() throws {
        struct Expected: Decodable { var points: [AccessPoint] }
        let expected = try FinScoutJSON.decoder().decode(Expected.self, from: sample("live-access-expected.synthetic.json")).points
        let page = try LiveAccessParser(rules()).parse(sample("live-access-response.synthetic.json"), now: Self.fetched.addingTimeInterval(3_600))
        let got = LiveAccessParser.dated(page.points, fetchedAt: Self.fetched)
        #expect(got.map(\.id) == expected.map(\.id))
        for (g, e) in zip(got, expected) {
            let a = String(decoding: try FinScoutJSON.encoder().encode(g), as: UTF8.self).split(separator: "\n"), b = String(decoding: try FinScoutJSON.encoder().encode(e), as: UTF8.self).split(separator: "\n")
            #expect(a == b, "\(g.id): \(a.filter { !b.contains($0) }) expected \(b.filter { !a.contains($0) })")
        }
        #expect(!page.hasMore)
    }
    @Test func openExpiresWithTheClosureComparison() throws {
        let later = Self.fetched.addingTimeInterval(9 * 86_400)
        let p = try LiveAccessParser(rules()).parse(sample("live-access-response.synthetic.json"), now: later).points
        #expect(!p.contains { $0.operation == .open })
        #expect(p.contains { $0.operation == .closed })
    }
    @Test func errorsWithStatus200AreErrors() throws {
        let body = Data(#"{"error":{"code":500,"message":"no"}}"#.utf8)
        #expect(throws: ProviderError.server(500)) { try LiveAccessParser(rules()).parse(body, now: Self.fetched) }
    }
    @Test func shortOrChangedResponsesAreRejected() throws {
        #expect(throws: ProviderError.self) { try LiveAccessParser(rules(minimum: 600)).parse(sample("live-access-response.synthetic.json"), now: Self.fetched) }
        var o = try JSONSerialization.jsonObject(with: sample("live-access-response.synthetic.json")) as! [String: Any]
        o["features"] = (o["features"] as! [[String: Any]]).map { f in var f = f; var a = f["attributes"] as! [String: Any]; a["Status"] = nil; f["attributes"] = a; return f }
        let changed = try JSONSerialization.data(withJSONObject: o)
        #expect(throws: ProviderError.self) { try LiveAccessParser(rules()).parse(changed, now: Self.fetched) }
    }
    @Test func requestHoldsNoPosition() throws {
        let u = try #require(try LiveAccessParser(rules()).url(offset: 1_000)?.absoluteString)
        #expect(u.contains("resultOffset=1000"))
        #expect(!u.lowercased().contains("geometry=") && !u.contains("distance"))
    }
    @Test func joinKeepsOnePinAndTheWorseNews() {
        func p(_ id: String, _ name: String, lat: Double, op: AccessPoint.Operation = .unknown, v: AccessPoint.Verification = .verified, a: AccessPoint.Access = .public) -> AccessPoint {
            AccessPoint(id: id, sourceID: id.hasPrefix("l") ? "live" : "fed", name: name, kinds: [.boatRamp], latitude: lat, longitude: -84, access: a, operation: op, lastCheckedAt: Self.fetched, verification: v)
        }
        let out = LiveAccessParser.join(bundled: [p("b1", "Test Creek Ramp", lat: 34)], live: [p("l1", "Test Creek", lat: 34.0005, op: .closed, v: .pendingReview, a: .unknown), p("l2", "Other Place", lat: 34.0005), p("l3", "Far", lat: 35)])
        #expect(out.map(\.id) == ["b1", "l2", "l3"])
        #expect(out[0].operation == .closed && out[0].verification == .verified)
        #expect(out[0].mergedFrom.map(\.sourceID) == ["live"])
    }

    private actor Router: HTTPFetching {
        var answers: [String: Data]
        private(set) var asked: [URL] = []
        init(_ a: [String: Data]) { answers = a }
        func get(_ url: URL) async throws -> Data {
            asked.append(url)
            guard let d = answers.first(where: { url.absoluteString.contains($0.key) })?.value else { throw ProviderError.offline }
            return d
        }
    }
    private func service(_ update: [String: Any]?, now: Date) throws -> (LiveAccessService, Router) {
        var a = ["arcgis": try sample("live-access-response.synthetic.json")]
        if let update { a["githubusercontent"] = try JSONSerialization.data(withJSONObject: update) }
        let r = Router(a)
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return (LiveAccessService(loader: CachedLoader(fetcher: r, cache: ResponseCache(directory: dir), now: { now }), rules: try rules()), r)
    }
    private func update(_ comparedAt: String, enabled: Bool = true, url: String = "https://georgiawildlife.com/closures", match: String = "Jones Bridge") -> [String: Any] {
        ["schemaVersion": 1, "sourceEnabled": enabled, "closures": ["url": url, "comparedAt": comparedAt, "openValidDays": 90, "items": [["match": match, "operation": "closed", "note": "Test."]]]]
    }
    @Test func refreshedClosuresRestoreOpenAndCloseNewPlaces() async throws {
        let now = Self.fetched.addingTimeInterval(10 * 86_400)
        let (old, _) = try service(nil, now: now)
        #expect(try await old.load().value?.contains { $0.operation == .open } == false)
        let (s, r) = try service(update("2027-01-05T00:00:00Z"), now: now)
        let points = try #require(try await s.load().value)
        #expect(points.contains { $0.operation == .open })
        #expect(points.first { $0.name == "Jones Bridge" }?.operation == .closed)
        #expect(await r.asked.allSatisfy { !$0.absoluteString.contains("33.0") })
    }
    @Test func badUpdatesAreIgnored() async throws {
        let now = Self.fetched.addingTimeInterval(10 * 86_400)
        for bad in [update("2027-03-01T00:00:00Z"), update("2027-01-05T00:00:00Z", url: "https://other.example"), update("2027-01-05T00:00:00Z", match: "("), update("2026-12-01T00:00:00Z")] {
            let (s, _) = try service(bad, now: now)
            #expect(try await s.currentRules()?.closures.comparedAt == rules().closures.comparedAt)
        }
        let (s, _) = try service(update("2027-01-05T00:00:00Z"), now: now)
        #expect(try await s.currentRules()?.closures.openValidDays == 8)
    }
    @Test func sourceCanBeSwitchedOff() async throws {
        let (s, _) = try service(update("2027-01-05T00:00:00Z", enabled: false), now: Self.fetched.addingTimeInterval(10 * 86_400))
        guard case .unavailable = try await s.load() else { Issue.record("still on"); return }
    }
    /// Keeps the published file valid: CI fails if a weekly edit breaks it.
    @Test func publishedUpdateIsValid() throws {
        let u = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../remote/access-updates-us-ga.json").standardized
        let parsed = try LiveAccessUpdate.parse(Data(contentsOf: u), replacing: rules().closures, now: Date())
        #expect(!parsed.closures.items.isEmpty)
    }
    /// The app refuses a bundled file that does not match the manifest. If this fails, run scripts/build_data.py.
    @Test func bundledFilesMatchTheManifest() throws {
        let dir = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../FinScout/Data").standardized
        let store = PackStore(directory: dir)
        let manifest = try #require(store.manifest)
        for entry in manifest.files {
            #expect(entry.sha256 == SHA256Digest.hex(try Data(contentsOf: dir.appendingPathComponent(entry.file))), "\(entry.file) does not match")
        }
        _ = try store.load(LiveAccessRules.self, "live-access-us-ga.json")
    }
}
