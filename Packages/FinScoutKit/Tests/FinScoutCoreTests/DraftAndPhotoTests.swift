import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic

@Suite("Catch draft") struct DraftTests {
    let resolver = LocationResolver(boundaries: StateBoundaries(outlines: []))
    var draft: CatchDraft {
        var d = CatchDraft(caughtAt: S.date("2026-06-15T14:00:00Z"), timeZoneID: "America/New_York")
        d.confirmSpecies(Taxon(id: S.bass, scientificName: "x", commonNames: ["Demo bass"]))
        d.setPlace(RecordedPlace(jurisdictionID: S.state, waterbodyID: S.lake))
        d.length = S.length("14")
        d.counts["bag"] = CountFact(alreadyKept: 0, isComplete: true)
        return d
    }
    func verdict(_ d: CatchDraft) -> Verdict { RuleEvaluator(environment: .testing).evaluate(d.request(resolver: resolver, pack: S.pack(), asOf: S.now), pack: S.pack()).verdict }

    @Test func feedsTheEvaluator() {
        #expect(verdict(draft) == .meetsChecked)
        var d = draft; d.placeConfirmed = false
        #expect(verdict(d) == .cannotVerify)
        d = draft; d.place.waterbodyID = "gone"
        #expect(verdict(d) == .cannotVerify)
    }
    @Test("Counts and answers do not survive a change of facts") func resets() {
        var d = draft; d.answers["a"] = true
        d.confirmSpecies(Taxon(id: S.trout, scientificName: "y", commonNames: []))
        #expect(d.counts.isEmpty && d.answers.isEmpty)
        d = draft; d.setPlace(RecordedPlace(jurisdictionID: S.state, waterbodyID: S.specialLake)); #expect(d.counts.isEmpty)
        d = draft; d.setCaughtAt(S.now); #expect(d.counts.isEmpty)
    }
    @Test func recordRoundTrip() {
        var d = draft; d.notes = "  "; d.bait = " Worm "
        let r = d.record(now: S.now, evaluation: nil)
        #expect(r.notes == nil && r.bait == "Worm" && r.disposition == .notRecorded && r.taxonID == S.bass)
        #expect(CatchDraft(r).record(now: S.now, evaluation: nil) == r)
    }
}

@Suite("Photo estimates") struct PhotoTests {
    typealias P = PhotoMeasure.Point
    @Test("MEAS-02 an estimate is never usable in a check") func estimate() throws {
        let e = try #require(PhotoMeasure.estimate(reference: (P(x: 0, y: 0), P(x: 600, y: 0)), referenceInches: 6, fish: (P(x: 0, y: 100), P(x: 1200, y: 100)), touchError: 5))
        #expect(abs(e.inches - 12) < 1e-9 && e.plusMinusInches > 0.6 && e.plusMinusInches < 0.7)
        let r = e.reading(method: .total)
        #expect(r.source == .cameraEstimate && r.value.description == "12" && r.uncertainty?.description == "0.7")
        #expect(PhotoMeasure.estimate(reference: (P(x: 0, y: 0), P(x: 20, y: 0)), referenceInches: 6, fish: (P(x: 0, y: 0), P(x: 900, y: 0)), touchError: 5) == nil)
    }
    @Test("SC-02 poor photos") func quality() {
        let n = 128
        func image(_ f: (Int, Int) -> Int) -> [UInt8] { (0..<n * n).map { UInt8(clamping: f($0 % n, $0 / n)) } }
        #expect(PhotoQuality.problems(pixels: image { x, y in (x / 4 + y / 4) % 2 == 0 ? 60 : 180 }, width: n, height: n).isEmpty)
        #expect(PhotoQuality.problems(pixels: image { x, _ in 60 + x }, width: n, height: n) == [.blurry])
        #expect(PhotoQuality.problems(pixels: image { x, y in (x ^ y) & 15 }, width: n, height: n) == [.tooDark])
        #expect(PhotoQuality.problems(pixels: image { x, _ in x % 2 == 0 ? 255 : 100 }, width: n, height: n) == [.tooBright])
        #expect(PhotoQuality.problems(pixels: [], width: 10, height: 10) == [.tooSmall])
    }
}

@Suite("Conditions") struct ConditionsTests {
    @Test func discontinuedGaugesAreNotShown() {
        let old = WaterReading(quantity: .flowCFS, value: 5, observedAt: S.date("2020-01-01T00:00:00Z"), isProvisional: false)
        let new = WaterReading(quantity: .temperatureC, value: 5, observedAt: S.now, isProvisional: false)
        guard case .unavailable = ConditionsService.usable([old], fetchedAt: S.now, problem: nil, now: S.now) else { Issue.record("old shown"); return }
        #expect(ConditionsService.usable([old, new], fetchedAt: S.now, problem: nil, now: S.now).value?.count == 1)
        guard case .failed(.offline, nil) = ConditionsService.usable([old], fetchedAt: S.now, problem: .offline, now: S.now) else { Issue.record("offline hidden"); return }
    }
}
