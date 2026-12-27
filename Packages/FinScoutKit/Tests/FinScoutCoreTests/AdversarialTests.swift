import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures
private typealias S = Synthetic
private func ev(_ pack: RulePack, _ f: (inout EvaluationRequest) -> Void = { _ in }) -> Evaluation {
    var r = S.request(); f(&r); return RuleEvaluator(environment: .testing).evaluate(r, pack: pack)
}
private func show(_ e: Evaluation) -> Comment { "\(e.verdict) \(e.constraints.map { "\($0.id)=\($0.outcome)" }) \(e.reasons)" }
private func clean(_ p: RulePack) -> Bool { RulePackValidator().validate(p).filter { $0.severity == .error }.isEmpty }
private let full = CountFact(alreadyKept: 5, isComplete: true)
private let zero = CountFact(alreadyKept: 0, isComplete: true)

/// From an independent attempt to break the evaluator. Each case once gave a wrong answer or marks a deliberate choice.
@Suite("Adversarial rule checks") struct AdversarialTests {
    @Test func a01_sizeLimitedOverriderDropsGeneralBag() {
        var big = S.bag("big", max: 1, size: SizeCondition(unit: .inches, method: .total, range: SizeRange(min: S.n("22"), minInclusive: true)))
        big.overrides = ["bag"]; big.overrideBasis = "x"
        let p = S.pack(rules: [S.season(), S.minimumLength(), S.bag(), big]); #expect(clean(p))
        let e = ev(p) { $0.counts["bag"] = full }          // 14 in fish, 5 of 5 kept
        #expect(e.verdict == .doesNotMeet, show(e))
    }
    @Test func a02_chainCrossType() {
        // season-a replaces len-b; len-b (itself replaced) replaced len-c.
        var a = S.season("a"); a.overrides = ["b"]; a.overrideBasis = "x"
        let b = S.minimumLength("b", inches: "10", overrides: ["c"])
        let c = S.minimumLength("c", inches: "16")
        let p = S.pack(rules: [a, b, c]); #expect(clean(p))
        let e = ev(p)
        #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a03_backwardsNotice() {
        let n = Notice(id: "n", title: "t", jurisdictionID: S.state, waterScope: WaterScope(), taxa: TaxonScope(), kind: .closure, state: .active, effectiveStart: S.day("2026-06-20"), effectiveEnd: S.day("2026-06-10"), sourceID: "src")
        let p = S.pack(notices: [n]); let e = ev(p)
        #expect(e.verdict != .meetsChecked, show(e)); #expect(!clean(p))
    }
    @Test func a04_closureCheckOfAnotherJurisdiction() {
        var o = S.source("other"); o.jurisdictionID = "synthetic-neighbour"
        let p = S.pack(sources: [S.source(), o], closureCheck: ClosureCheck(checkedAt: S.now, sourceIDs: ["other"], freshForDays: 3))
        let e = ev(p); #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a04b_closureCheckRejectedSource() {
        let p = S.pack(sources: [S.source(), S.source("rej", status: .rejected)], closureCheck: ClosureCheck(checkedAt: S.now, sourceIDs: ["rej"], freshForDays: 3))
        let e = ev(p); #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a05_sameConditionIDDifferentQuestion() {
        var x = S.minimumLength("x", inches: "10"); x.conditions = [RuleCondition(kind: .mode, value: "boat", question: "Were you fishing from a boat?")]
        var y = S.bag("y", max: 1); y.conditions = [RuleCondition(kind: .mode, value: "boat", question: "Did anyone in your party use a boat?")]
        let p = S.pack(rules: [S.season(), x, y]); #expect(!clean(p))
        let e = ev(p) { $0.answers["condition:mode:boat"] = false }
        #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a06_parentWithoutCoverage() {
        var p = S.pack(); p.jurisdictions.append(Jurisdiction(id: "fed", name: "Fed", type: .federal, authority: "F", timeZone: "America/New_York")); p.jurisdictions[0].parentIDs = ["fed"]
        #expect(clean(p)); let e = ev(p); #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a07_childJurisdictionNamesThisWater() {
        for kind in 0...1 {
            var p = S.pack(); p.jurisdictions.append(Jurisdiction(id: "refuge", name: "R", type: .refuge, authority: "F", parentIDs: [S.state], timeZone: "America/New_York"))
            if kind == 0 { p.notices = [Notice(id: "n", title: "Refuge closure", jurisdictionID: "refuge", waterScope: WaterScope(waterbodyIDs: [S.lake]), taxa: TaxonScope(), kind: .closure, state: .active, sourceID: "src")] }
            else { p.ruleSets.append(RuleSet(id: "r", version: "1", name: "r", jurisdictionID: "refuge", status: .published, effectiveStart: S.day("2026-01-01"), effectiveEnd: S.day("2026-12-31"), sourceIDs: ["src"], rules: [Rule(id: "no", type: .retentionProhibited, taxa: TaxonScope(), waterScope: WaterScope(waterbodyIDs: [S.lake]), value: .retentionProhibited(reason: "x"), sourceID: "src")])) }
            #expect(clean(p)); let e = ev(p); #expect(e.verdict != .meetsChecked, show(e))
        }
    }
    @Test func a08_unreviewedGroupMembership() {
        for st in [Source.ReviewStatus.pendingReview, .rejected] {
            var p = S.pack(sources: [S.source(), S.source("g", status: st)]); p.taxonGroups[0].sourceID = "g"
            #expect(clean(p))
            let e = ev(p); #expect(e.verdict == .cannotVerify, show(e))
            let f = ev(p) { $0.counts["bag"] = full }; #expect(f.verdict == .cannotVerify, show(f))
        }
    }
    @Test func a09_activeClosureNeverRechecked() {
        let n = Notice(id: "n", title: "t", jurisdictionID: S.state, waterScope: WaterScope(), taxa: TaxonScope(), kind: .closure, state: .active, sourceID: "src")
        let e = ev(S.pack(notices: [n], closureCheck: ClosureCheck(checkedAt: S.date("2026-06-02T00:00:00Z"), sourceIDs: ["src"], freshForDays: 3)))
        #expect(e.verdict == .cannotVerify, show(e))
    }
    @Test func a10_fixFarFromChosenWater() {
        var p = S.pack(); p.waterbodies[0].bounds = GeoBounds(minLat: 34, minLon: -84, maxLat: 34.1, maxLon: -83.9)
        let sq = StateBoundaries.Outline(state: "XX", name: "XX", rings: [[-85, 31, -82, 31, -82, 35, -85, 35]])
        p.jurisdictions[0].id = "us-xx"; let js = "us-xx"
        for i in p.waterbodies.indices { p.waterbodies[i].jurisdictionIDs = p.waterbodies[i].jurisdictionIDs.map { $0 == S.state ? js : $0 } }
        p.ruleSets[0].jurisdictionID = js; p.coverage[0].jurisdictionID = js
        var d = CatchDraft(caughtAt: S.request().caughtAt, timeZoneID: "America/New_York")
        d.identity = .confirmed(S.bass); d.length = S.length("14")
        d.setPlace(RecordedPlace(jurisdictionID: js, waterbodyID: S.lake, fix: LocationFix(coordinate: Coordinate(latitude: 32, longitude: -83), horizontalAccuracy: 10, takenAt: d.caughtAt)))
        d.counts["bag"] = zero
        let e = RuleEvaluator(environment: .testing).evaluate(d.request(resolver: LocationResolver(boundaries: StateBoundaries(outlines: [sq])), pack: p, asOf: S.now), pack: p)
        #expect(clean(p)); #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a11_tripChangeKeepsTripCount() {
        let p = S.pack(rules: [S.season(), S.minimumLength(), S.bag("bag", max: 5, period: .trip)])
        var d = CatchDraft(caughtAt: S.request().caughtAt, timeZoneID: "America/New_York")
        d.identity = .confirmed(S.bass); d.length = S.length("14"); d.setPlace(RecordedPlace(jurisdictionID: S.state, waterbodyID: S.lake))
        d.tripID = UUID(); d.counts["bag"] = zero
        d.tripID = UUID()
        let e = RuleEvaluator(environment: .testing).evaluate(d.request(resolver: LocationResolver(boundaries: StateBoundaries(outlines: [])), pack: p, asOf: S.now), pack: p)
        #expect(e.verdict != .meetsChecked, show(e))
    }
    @Test func a12_bagCounterIgnoresWaterScope() {
        var r = S.bag("bag", max: 1); r.waterScope = WaterScope(waterbodyIDs: [S.specialLake])
        let p = S.pack(rules: [S.season(), r]); var j = Journal()
        j.add(CatchRecord(createdAt: S.now, caughtAt: S.date("2026-06-15T13:00:00Z"), timeZoneID: "America/New_York", taxonID: S.bass, place: RecordedPlace(jurisdictionID: S.state, waterbodyID: S.lake), disposition: .kept))
        let n = BagCounter.proposal(for: r, pack: p, journal: j, catchID: nil, caughtAt: S.request().caughtAt, tripID: nil, jurisdictionID: S.state)!
        #expect(n.count == 0, "\(n)")
        let e = ev(p) { $0.place.waterbodyID = S.specialLake; $0.counts["bag"] = CountFact(alreadyKept: n.count, isComplete: true) }
        #expect(e.verdict != .doesNotMeet, show(e))
    }
    @Test func a13_bagCounterUncertainLength() {
        let r = S.bag("big", max: 1, size: SizeCondition(unit: .inches, method: .total, range: SizeRange(min: S.n("22"), minInclusive: true)))
        var j = Journal()
        j.add(CatchRecord(createdAt: S.now, caughtAt: S.date("2026-06-15T13:00:00Z"), timeZoneID: "America/New_York", taxonID: S.bass, place: RecordedPlace(jurisdictionID: S.state), length: S.length("21.9", uncertainty: "0.5"), disposition: .kept))
        let n = BagCounter.proposal(for: r, pack: S.pack(), journal: j, catchID: nil, caughtAt: S.now, tripID: nil, jurisdictionID: S.state)!
        #expect(n.undecided == 1, "\(n)")
    }
    @Test func a14_prohibitedVsLocalBag() {
        // Statewide: may not be kept. This lake: 2 per day. No precedence stated.
        var local = S.bag("local", max: 2); local.waterScope = WaterScope(waterbodyIDs: [S.lake])
        let p = S.pack(rules: [Rule(id: "no", type: .retentionProhibited, taxa: TaxonScope(taxonIDs: [S.bass]), value: .retentionProhibited(reason: nil), sourceID: "src"), local])
        let e = ev(p) { $0.counts["local"] = zero }; #expect(e.verdict == .cannotVerify, show(e))
    }
    @Test func a15_signedDates() { #expect(CalendarDate("2026-+6-15") == nil); #expect(SeasonDay("--+6-15") == nil) }
    @Test func a16_lastYearsFixedSeason() {
        func season(open: Bool) -> RulePack {
            let d = [SeasonPeriod(start: SeasonDay("2025-06-01")!, end: SeasonDay("2025-06-30")!)]
            return S.pack(rules: [S.minimumLength(), Rule(id: "s", type: .season, taxa: TaxonScope(taxonIDs: [S.bass]), value: .season(open: open ? d : [], closed: open ? [] : d), sourceID: "src")])
        }
        let c = ev(season(open: false)); #expect(c.verdict != .meetsChecked, show(c))
        let o = ev(season(open: true)); #expect(o.verdict != .doesNotMeet, show(o))
    }
    @Test func a17_twoClassWater() {
        // River holds both; rule only for salt; class not chosen, then tidal chosen.
        var p = S.pack(rules: [S.season(), S.minimumLength("salt", inches: "20", water: WaterScope(waterClasses: [.saltwater]))], coverage: [S.coverage(water: WaterScope())])
        p.waterbodies[0].waterClasses = [.freshwater, .saltwater]
        #expect(ev(p).verdict == .cannotVerify)
        p.waterbodies[0].waterClasses = [.freshwater, .saltwater, .tidal]
        let e = ev(p) { $0.place.waterClass = .tidal }; #expect(e.verdict == .cannotVerify, show(e))
    }
    /// Kept on purpose: a statewide limit already fails this fish, whichever water it came from.
    @Test func a18_statewideFailureNeedsNoWater() {
        let e = ev(S.pack()) { $0.place.waterbodyID = nil; $0.length = S.length("5") }
        #expect(e.verdict == .doesNotMeet, show(e))
    }
    @Test func a19_wrapAndDST() {
        let p = S.pack(rules: [S.season("season", "--11-01", "--02-29")])
        for (d, ok) in [("2026-03-01T05:00:00Z", false), ("2026-03-01T04:59:00Z", true), ("2026-01-01T05:00:00Z", true), ("2026-11-01T04:00:00Z", true), ("2026-11-01T03:59:00Z", false)] {
            var s = S.source(); s.lastReviewedAt = S.date("2026-01-01T00:00:00Z"); s.refreshBy = S.day("2026-12-31")
            var q = p; q.sources = [s]; q.closureCheck = ClosureCheck(checkedAt: S.date(d), sourceIDs: ["src"], freshForDays: 3)
            let e = ev(q) { $0.caughtAt = S.date(d); $0.asOf = S.date(d) }
            #expect(e.verdict == (ok ? .meetsChecked : .doesNotMeet), "\(d) \(e.verdict) \(e.reasons)")
        }
    }
}
