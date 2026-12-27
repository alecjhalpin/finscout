import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic

@Suite("Places") struct PlaceTests {
    // Two square "states" side by side, sharing the edge at longitude -84.
    let resolver = LocationResolver(boundaries: StateBoundaries(outlines: [
        .init(state: "AA", name: "A", rings: [[-85, 33, -84, 33, -84, 34, -85, 34, -85, 33]]),
        .init(state: "BB", name: "B", rings: [[-84, 33, -83, 33, -83, 34, -84, 34, -84, 33]]),
    ]))
    func fix(_ lon: Double, _ lat: Double = 33.5, accuracy: Double = 10) -> LocationFix { LocationFix(coordinate: Coordinate(latitude: lat, longitude: lon), horizontalAccuracy: accuracy, takenAt: S.now) }

    @Test("GEO-02 and GEO-03 suggestions") func suggest() {
        let middle = resolver.suggest(fix: fix(-84.5), caughtAt: S.now, waterbodies: [])
        #expect(middle.jurisdictionID == "us-aa" && middle.ambiguities == [.notConfirmed])
        #expect(resolver.suggest(fix: fix(-84.01), caughtAt: S.now, waterbodies: []).ambiguities.contains(.nearBoundary))
        #expect(resolver.suggest(fix: fix(-84.5, accuracy: 5_000), caughtAt: S.now, waterbodies: []).ambiguities.contains(.approximateFix))
        #expect(resolver.suggest(fix: fix(-84.5, accuracy: -1), caughtAt: S.now, waterbodies: []).ambiguities.contains(.approximateFix))
        #expect(resolver.suggest(fix: fix(-84.5), caughtAt: S.now.addingTimeInterval(-86_400), waterbodies: []).ambiguities.contains(.staleFix))
        let sea = resolver.suggest(fix: fix(-80), caughtAt: S.now, waterbodies: [])
        #expect(sea.stateCode == nil && sea.ambiguities.contains(.offshore))
        let b = GeoBounds(minLat: 33.4, minLon: -84.6, maxLat: 33.6, maxLon: -84.4)
        let waters = ["1", "2"].map { Waterbody(id: $0, name: $0, jurisdictionIDs: ["us-aa"], kind: .lake, waterClasses: [], bounds: b) }
        #expect(resolver.suggest(fix: fix(-84.5), caughtAt: S.now, waterbodies: waters).ambiguities.contains(.multipleWaterbodies))
    }

    @Test("GEO-01 the chosen place wins, and contradictions are flagged") func confirm() {
        let lake = Waterbody(id: "l", name: "L", jurisdictionIDs: ["us-aa"], kind: .lake, waterClasses: [.freshwater])
        #expect(resolver.confirm(jurisdictionID: "us-aa", waterbody: lake, waterClass: nil, fix: fix(-84.5), caughtAt: S.now).ambiguities.isEmpty)
        #expect(resolver.confirm(jurisdictionID: "us-bb", waterbody: nil, waterClass: nil, fix: fix(-84.5), caughtAt: S.now).ambiguities == [.conflictsWithFix])
        // Yesterday's catch: where the phone is now does not matter.
        #expect(resolver.confirm(jurisdictionID: "us-bb", waterbody: nil, waterClass: nil, fix: fix(-84.5), caughtAt: S.now.addingTimeInterval(-86_400)).ambiguities.isEmpty)
        #expect(resolver.confirm(jurisdictionID: "us-aa", waterbody: lake, waterClass: nil, fix: fix(-84.01), caughtAt: S.now).ambiguities.isEmpty)
        #expect(resolver.confirm(jurisdictionID: "us-aa", waterbody: nil, waterClass: nil, fix: fix(-84.01), caughtAt: S.now).ambiguities == [.nearBoundary])
        var shared = lake; shared.coManaged = true
        #expect(resolver.confirm(jurisdictionID: "us-aa", waterbody: shared, waterClass: nil, fix: nil, caughtAt: S.now).ambiguities == [.coManaged])
    }
}

@Suite("Access") struct AccessTests {
    let today = S.day("2026-06-15")
    func point(_ id: String, _ change: (inout AccessPoint) -> Void = { _ in }) -> AccessPoint {
        var p = AccessPoint(id: id, sourceID: "s", name: "Demo \(id)", kinds: [.boatRamp], waterClasses: [.freshwater], latitude: 33, longitude: -84, lastCheckedAt: S.now, refreshBy: S.day("2026-07-01"), verification: .verified)
        change(&p); return p
    }

    @Test("MAP-01 and MAP-02 standing") func standing() {
        #expect(point("a").standing(on: today) == .verifiedPublic)
        #expect(point("a") { $0.access = .unknown }.standing(on: today) == .unverified)
        #expect(point("a") { $0.verification = .pendingReview }.standing(on: today) == .unverified)
        #expect(point("a") { $0.lastCheckedAt = nil }.standing(on: today) == .unverified)
        #expect(point("a") { $0.access = .restricted }.standing(on: today) == .restricted)
        #expect(point("a") { $0.operation = .closed }.standing(on: today) == .closed)
        #expect(point("a") { $0.refreshBy = S.day("2026-06-14") }.standing(on: today) == .checkOverdue)
    }

    @Test("MAP-01 and MAP-03 filters") func filters() {
        let points = [point("a"), point("private") { $0.access = .restricted }, point("closed") { $0.operation = .closed }, point("pier") { $0.kinds = [.pier]; $0.latitude = 34; $0.amenities.wheelchairAccessible = .yes }]
        func ids(_ change: (inout AccessFilter) -> Void = { _ in }, saved: Set<String> = []) -> [String] {
            var f = AccessFilter(); change(&f)
            return f.apply(to: points, from: Coordinate(latitude: 33, longitude: -84), saved: saved, today: today).map(\.point.id)
        }
        #expect(ids() == ["a", "pier"])
        #expect(ids { $0.includeUnverified = true }.count == 4)
        #expect(ids { $0.kinds = [.pier] } == ["pier"])
        #expect(ids { $0.wheelchairAccessible = true } == ["pier"])
        #expect(ids { $0.noFee = true }.isEmpty, "an unknown fee is not a free place")
        #expect(ids { $0.withinMeters = 50_000 } == ["a"])
        #expect(ids { $0.text = "demo pi" } == ["pier"])
        #expect(ids({ $0.savedOnly = true }, saved: ["closed"]) == ["closed"])
    }

    @Test func missingFactsDecodeAsUnknown() throws {
        let p = try FinScoutJSON.decoder().decode(AccessPoint.self, from: Data(#"{"id":"x","sourceID":"s","name":"X","latitude":33,"longitude":-84}"#.utf8))
        #expect(p.access == .unknown && p.fee == .unknown && p.verification == .unverified && p.amenities.parking == nil)
        #expect(throws: (any Error).self) { try FinScoutJSON.decoder().decode(AccessPoint.self, from: Data(#"{"id":"x","sourceID":"s","name":"X","latitude":133,"longitude":-84}"#.utf8)) }
    }

    @Test func distance() {
        // Atlanta to Savannah, about 357 km.
        let d = Coordinate(latitude: 33.749, longitude: -84.388).meters(to: Coordinate(latitude: 32.0809, longitude: -81.0912))
        #expect(abs(d - 357_000) < 5_000)
    }
}

@Suite("Species and identification") struct SpeciesTests {
    let index = SpeciesIndex([
        Taxon(id: "1", scientificName: "Demo primus", commonNames: ["Demo bass", "Green demo"], aliases: ["bucket mouth"], synonyms: ["Oldus primus"], waterClasses: [.freshwater]),
        Taxon(id: "2", scientificName: "Demo secundus", commonNames: ["Bass demo"], waterClasses: [.saltwater]),
    ])
    @Test func search() {
        #expect(index.search("BUCKET").map(\.id) == ["1"])
        #expect(index.search("oldus").map(\.id) == ["1"])
        #expect(index.search("bass").map(\.id) == ["2", "1"])
        #expect(index.search("dem bas", water: .freshwater).map(\.id) == ["1"])
        #expect(index.search("zebra").isEmpty)
        #expect(index.search("").count == 2)
    }

    let manifest = ClassifierManifest(modelID: "m", version: "1", file: "f", labels: [.init(index: 0, name: "Bass", taxonID: "1"), .init(index: 1, name: "Other", taxonID: "2"), .init(index: 2, name: "Not a fish", taxonID: nil, isReject: true)],
        calibration: .init(status: .uncalibrated), thresholds: .init(accept: 0.8, minimumMargin: 0.3, reject: 0.1), approvedForProduction: false)
    func run(_ s: [Double], similar: [TaxonID] = []) -> IdentificationOutcome { IdentificationPolicy(manifest).outcome(scores: s, at: S.now, lookAlikes: { $0 == "1" ? similar : [] }) }

    @Test("SC-02 and SC-03 rejection and look-alikes") func policy() {
        guard case .likely(let r) = run([0.9, 0.05, 0.05]) else { Issue.record("not likely"); return }
        #expect(r.candidates.first?.taxonID == "1" && r.modelVersion == "1")
        if case .ambiguous = run([0.6, 0.3, 0.1]) {} else { Issue.record("should be ambiguous") }
        if case .ambiguous = run([0.86, 0.12, 0.02], similar: ["2"]) {} else { Issue.record("a plausible look-alike must keep it open") }
        if case .notRecognised = run([0.2, 0.1, 0.7]) {} else { Issue.record("reject class ignored") }
        if case .notRecognised = run([0.05, 0.05, 0.02]) {} else { Issue.record("weak scores accepted") }
        if case .notRecognised = run([.nan, .nan, .nan]) {} else { Issue.record("NaN accepted") }
        if case .notRecognised = run([]) {} else { Issue.record("empty accepted") }
    }
    @Test func percentagesNeedCalibration() {
        #expect(IdentificationPolicy(manifest).confidenceText(0.94) == "Strong match")
        var m = manifest; m.calibration = .init(status: .calibrated, reportURL: "https://example.com")
        #expect(IdentificationPolicy(m).confidenceText(0.94) == "94% likely")
    }
    @Test("SC-04 no model") func unavailable() async {
        await #expect(throws: IdentificationError.self) { try await UnavailableIdentifier().identify(imageData: Data()) }
    }
}

@Suite("Data packs") struct PackTests {
    @Test func sha256() {
        #expect(SHA256Digest.hex(Data()) == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
        #expect(SHA256Digest.hex(Data("abc".utf8)) == "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
        #expect(SHA256Digest.hex(Data("abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq".utf8)) == "248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1")
    }
    @Test("REG-17 integrity") func integrity() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let data = try FinScoutJSON.encoder().encode(S.pack())
        try data.write(to: dir.appendingPathComponent("rules.json"))
        #expect(throws: PackError.notListed("rules.json")) { try PackStore(directory: dir).loadRules("rules.json") }
        let m = PackManifest(version: "1", files: [.init(file: "rules.json", sha256: SHA256Digest.hex(data), bytes: data.count)])
        try FinScoutJSON.encoder().encode(m).write(to: dir.appendingPathComponent("data-manifest.json"))
        #expect(try PackStore(directory: dir).loadRules("rules.json") == S.pack())
        var text = String(decoding: data, as: UTF8.self); text = text.replacingOccurrences(of: "\"12\"", with: "\"10\"")
        try Data(text.utf8).write(to: dir.appendingPathComponent("rules.json"))
        #expect(throws: PackError.hashMismatch("rules.json")) { try PackStore(directory: dir).loadRules("rules.json") }
        #expect(throws: PackError.missing("none.json")) { try PackStore(directory: dir).loadRules("none.json") }
    }
}

@Suite struct TaxonNoteTests {
    @Test func noteIsReadFromTheCatalogue() throws {
        let json = #"{"id":"t","scientificName":"Exemplum notum","commonNames":["Demo Fish"],"taxonNote":"Listing proposed, not in force."}"#
        #expect(try JSONDecoder().decode(Taxon.self, from: Data(json.utf8)).taxonNote == "Listing proposed, not in force.")
    }
}
