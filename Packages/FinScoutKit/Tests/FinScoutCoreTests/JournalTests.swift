import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic
private let zone = "America/New_York"
private func fish(_ taxon: String? = S.bass, _ at: String = "2026-06-15T14:00:00Z", _ d: Disposition = .kept, length: LengthReading? = nil, trip: UUID? = nil, bait: String? = nil) -> CatchRecord {
    CatchRecord(createdAt: S.now, caughtAt: S.date(at), timeZoneID: zone, taxonID: taxon, speciesName: taxon == nil ? nil : "Demo bass", place: RecordedPlace(jurisdictionID: S.state, name: "Demo Lake"), length: length, disposition: d, tripID: trip, bait: bait)
}
private func temporaryFile() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString).appendingPathComponent("journal.json") }

@Suite("Journal") struct JournalTests {
    @Test("JR-01 add, edit, correct, delete") func editing() {
        var j = Journal()
        var c = fish()
        c.identification = IdentificationRecord(modelID: "m", modelVersion: "1", inferredAt: S.now, candidates: [.init(taxonID: S.lookAlike, label: "x", score: 0.6)], isDemo: true)
        c.lastVerdict = .meetsChecked
        j.add(c)
        var edited = c
        edited.disposition = .released
        edited.identification = nil
        j.update(edited, at: S.now)
        #expect(j.catches[0].disposition == .released)
        #expect(j.catches[0].corrections.map(\.summary) == ["Changed Kept to Released"])
        // SC-06: the model's original answer survives an edit, and the old verdict does not.
        #expect(j.catches[0].identification?.candidates.first?.taxonID == S.lookAlike)
        #expect(j.catches[0].lastVerdict == nil)
        #expect(j.deleteCatch(c.id)?.id == c.id)
        #expect(j.catches.isEmpty)
    }

    @Test("Nothing is kept unless the angler says so") func defaultDisposition() {
        #expect(CatchRecord(createdAt: S.now, caughtAt: S.now, timeZoneID: zone).disposition == .notRecorded)
    }

    @Test func trips() {
        var j = Journal()
        let a = Trip(name: "A", startedAt: S.date("2026-06-14T12:00:00Z"), timeZoneID: zone)
        let b = Trip(name: "B", startedAt: S.date("2026-06-15T12:00:00Z"), timeZoneID: zone)
        j.start(a); j.add(fish(trip: a.id)); j.start(b)
        #expect(j.activeTrip?.id == b.id)
        #expect(j.trips[0].endedAt == b.startedAt)
        j.endActiveTrip(at: S.now)
        #expect(j.activeTrip == nil)
        j.deleteTrip(a.id)
        #expect(j.catches.count == 1 && j.catches[0].tripID == nil)
    }

    @Test("JR-02 relaunch, damage, newer version") func files() throws {
        let file = JournalFile(url: temporaryFile())
        #expect(try file.load().journal == Journal())
        var j = Journal(); j.add(fish(length: S.length("14.25")))
        try file.save(j)
        #expect(try file.load().journal == j)
        var j2 = j; j2.add(fish()); try file.save(j2)
        try Data("{ damaged".utf8).write(to: file.url)
        let r = try file.load()
        #expect(r.recoveredFromBackup && r.journal == j)
        #expect(FileManager.default.fileExists(atPath: file.url.appendingPathExtension("damaged").path))
        try Data(#"{"schemaVersion":99}"#.utf8).write(to: file.url)
        #expect(throws: JournalFileError.newerVersion(99)) { try file.load() }
        try file.deleteAll()
        #expect(try file.load().journal == Journal())
    }

    @Test("A damaged file never replaces the good backup") func backupIsProtected() throws {
        let file = JournalFile(url: temporaryFile())
        var j = Journal(); j.add(fish())
        try file.save(j); try file.save(j)
        try Data("x".utf8).write(to: file.url)
        try file.save(Journal())
        try Data("x".utf8).write(to: file.url)
        #expect(try file.load().journal == j)
    }

    @Test("Migration runs each step in order") func migration() throws {
        let u = temporaryFile()
        try FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try FinScoutJSON.encoder().encode(Journal())
        var o = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        o["schemaVersion"] = 0; o["bags"] = o.removeValue(forKey: "gear")
        try JSONSerialization.data(withJSONObject: o).write(to: u)
        let file = JournalFile(url: u, migrations: [0: { $0["gear"] = $0.removeValue(forKey: "bags") }], targetSchema: 1)
        #expect(try file.load().journal == Journal())
        #expect(throws: JournalFileError.unreadable) { try JournalFile(url: u).load() }
    }

    @Test("REG-12 bag proposal follows corrections") func bag() {
        let pack = S.pack()
        let rule = pack.ruleSets[0].rules.first { $0.id == "bag" }!
        var j = Journal()
        func n(_ caught: Date = S.now, trip: UUID? = nil, rule r: Rule? = nil) -> BagCounter.Proposal? {
            BagCounter.proposal(for: r ?? rule, pack: pack, journal: j, catchID: nil, caughtAt: caught, tripID: trip, jurisdictionID: S.state)
        }
        let kept = fish()
        j.add(kept); j.add(fish(S.lookAlike)); j.add(fish(S.trout)); j.add(fish(S.bass, "2026-06-15T14:00:00Z", .released))
        j.add(fish(S.bass, "2026-06-15T03:30:00Z")) // Still 14 June locally.
        #expect(n()?.count == 2)
        var c = kept; c.disposition = .released; j.update(c, at: S.now)
        #expect(n()?.count == 1)
        j.add(fish(nil))
        #expect(n()?.undecided == 1)
        let trip = Trip(name: "T", startedAt: S.date("2026-06-15T10:00:00Z"), timeZoneID: zone, priorKept: [.init(taxonID: S.bass, speciesName: "Demo bass", count: 2, keptToday: true), .init(taxonID: S.bass, speciesName: "Demo bass", count: 3, keptToday: false)])
        j.start(trip)
        #expect(n(trip: trip.id)?.count == 3)
        #expect(n(trip: trip.id, rule: S.bag("possession", max: 10, period: .possession))?.count == 6)
        let big = S.bag("big", max: 1, size: SizeCondition(unit: .inches, method: .total, range: SizeRange(min: S.n("20"), minInclusive: true)))
        j.add(fish(length: S.length("20"))); j.add(fish(length: S.length("19")))
        #expect(n(rule: big)?.count == 1)
        #expect(n(rule: big)!.undecided >= 1)
    }

    @Test("Collection, records and trip bag follow every edit and deletion") func countsFollowEdits() {
        func taxon(_ id: String) -> Taxon { Taxon(id: id, scientificName: id, commonNames: [id]) }
        let guide = SpeciesIndex([taxon(S.bass), taxon(S.trout)])
        var j = Journal()
        let trip = Trip(name: "T", startedAt: S.date("2026-06-15T10:00:00Z"), timeZoneID: zone)
        j.start(trip)
        let bass = fish(length: S.length("20"), trip: trip.id), second = fish(length: S.length("14"), trip: trip.id)
        j.add(bass); j.add(second); j.add(fish(nil)); j.add(fish("not-in-the-guide"))
        func kept() -> Int { j.catches(in: j.trips[0]).filter { $0.disposition == .kept }.count }
        // Two bass are one species. A fish without a confirmed species, or outside the guide, adds nothing.
        #expect(guide.collected(in: j.catches) == [S.bass])
        #expect(kept() == 2 && JournalStatistics(j.catches).bests.first { $0.taxonID == S.bass }?.longest?.id == bass.id)

        var corrected = bass
        corrected.taxonID = S.trout; corrected.speciesName = "Demo trout"; corrected.disposition = .released
        j.update(corrected, at: S.now)
        #expect(guide.collected(in: j.catches) == [S.bass, S.trout])
        #expect(kept() == 1 && JournalStatistics(j.catches).bests.first { $0.taxonID == S.bass }?.longest?.id == second.id)

        let gone = j.deleteCatch(second.id)!
        #expect(guide.collected(in: j.catches) == [S.trout] && kept() == 0)
        j.add(gone)
        #expect(guide.collected(in: j.catches) == [S.bass, S.trout] && kept() == 1)
    }

    @Test("A new catch keeps no exact position unless the angler asks") func privateByDefault() {
        var d = CatchDraft(caughtAt: S.now, timeZoneID: zone)
        #expect(!d.keepsPosition)
        d.setPlace(RecordedPlace(jurisdictionID: S.state, fix: LocationFix(coordinate: Coordinate(latitude: 33, longitude: -84), horizontalAccuracy: 5, takenAt: S.now)))
        #expect(d.record(now: S.now, evaluation: nil).place.fix == nil)
    }

    @Test func statistics() {
        var estimate = fish(length: S.length("30", source: .cameraEstimate)); estimate.disposition = .released
        let list = [fish(length: S.length("14"), bait: "Worm"), fish(length: S.length("38", unit: .centimeters), bait: "worm "), estimate, fish(S.trout, bait: "Fly"), fish(nil)]
        let s = JournalStatistics(list)
        #expect(s.total == 5 && s.species == 2 && s.kept == 4 && s.released == 1 && s.unidentified == 1 && s.estimatedOnly == 1)
        #expect(s.bests.first { $0.taxonID == S.bass }?.longest?.length?.unit == .centimeters)
        #expect(s.byBait.first?.count == 2)
        #expect(s.favouriteBait == nil, "three baits recorded is too few for a favourite")
        #expect(JournalStatistics(list + [fish(bait: "Worm"), fish(bait: "Worm")]).favouriteBait?.count == 4)
    }

    @Test("JR-03 export leaves the location out unless asked") func export() {
        var c = fish(); c.notes = "=HYPERLINK(\"x\"), big \"one\""
        c.place.fix = LocationFix(coordinate: Coordinate(latitude: 33.12345, longitude: -84.5), horizontalAccuracy: 5, takenAt: S.now)
        let plain = CSVExport().csv([c])
        #expect(!plain.contains("33.12345") && !plain.contains("Demo Lake") && !plain.contains(S.state))
        // A note can name a secret spot, so it needs its own yes.
        #expect(!plain.contains("HYPERLINK") && !plain.contains("Notes"))
        #expect(!CSVExport(includesLocation: true).csv([c]).contains("HYPERLINK"))
        let noted = CSVExport(includesNotes: true).csv([c])
        #expect(noted.contains("Technique,Notes\r\n") && !noted.contains("Demo Lake"))
        #expect(noted.contains("\"'=HYPERLINK(\"\"x\"\"), big \"\"one\"\"\""))
        #expect(plain.contains("2026-06-15T10:00:00-04:00"))
        #expect(CSVExport(includesLocation: true).csv([c]).contains("33.12345,-84.5"))
    }

    @Test func query() {
        var q = CatchQuery()
        let list = [fish(bait: "Worm"), fish(S.trout, "2026-06-10T14:00:00Z", .released)]
        q.text = "wor"; #expect(q.apply(to: list).count == 1)
        q = CatchQuery(); q.to = S.day("2026-06-10"); #expect(q.apply(to: list).map(\.taxonID) == [S.trout])
        q = CatchQuery(); q.disposition = .kept; #expect(q.apply(to: list).count == 1)
    }
}
