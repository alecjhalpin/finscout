import Foundation
import Testing
@testable import FinScoutCore
import FinScoutFixtures

private typealias S = Synthetic

private func check(_ pack: RulePack? = S.pack(), _ change: (inout EvaluationRequest) -> Void = { _ in }) -> Evaluation {
    var r = S.request()
    change(&r)
    return RuleEvaluator(environment: .testing).evaluate(r, pack: pack)
}
private func outcome(_ e: Evaluation, _ id: String) -> ConstraintOutcome? { e.constraints.first { $0.id == id }?.outcome }

@Suite("Rule evaluator") struct RuleEvaluatorTests {
    @Test("REG-01 complete, reviewed, current and passing") func meets() {
        let e = check()
        #expect(e.verdict == .meetsChecked, "\(e.reasons)")
        #expect(e.missingInputs.isEmpty)
        #expect(e.sources.map(\.id) == ["src"])
        #expect(e.rulePackVersion == "synthetic-1")
        #expect(e.coverageStatus == .verified)
        #expect(e.constraints.first { $0.id == "length" }?.requirement == "12 in or more (total length)")
    }

    @Test("REG-02 failed and prohibited") func fails() {
        #expect(check { $0.length = S.length("11") }.verdict == .doesNotMeet)
        let prohibited = Rule(id: "no", type: .retentionProhibited, taxa: TaxonScope(taxonIDs: [S.bass]), value: .retentionProhibited(reason: "Protected"), sourceID: "src")
        let e = check(S.pack(rules: [prohibited]))
        #expect(e.verdict == .doesNotMeet)
        #expect(!e.sources.isEmpty)
    }

    @Test("REG-03 unresolved special water") func specialWater() {
        let rules = [S.season(), S.bag(), S.minimumLength(), S.minimumLength("special", inches: "16", water: WaterScope(waterbodyIDs: [S.specialLake]), overrides: ["length"])]
        let unresolved = check(S.pack(rules: rules)) { $0.place.waterbodyID = nil; $0.place.waterClass = .freshwater }
        #expect(unresolved.verdict == .cannotVerify)
        #expect(outcome(unresolved, "length") == .unknown)
        #expect(outcome(unresolved, "season") == .pass)
        // On the ordinary lake the special rule is irrelevant; on the special lake it replaces the statewide one.
        #expect(check(S.pack(rules: rules)).verdict == .meetsChecked)
        let special = check(S.pack(rules: rules)) { $0.place.waterbodyID = S.specialLake }
        #expect(special.verdict == .doesNotMeet)
        #expect(outcome(special, "length") == .notApplicable)
    }

    @Test("A described area is never assumed") func describedArea() {
        let area = S.minimumLength("area", inches: "12", water: WaterScope(areaDescription: "below the demo dam"))
        let e = check(S.pack(rules: [area])) { $0.length = S.length("5") }
        #expect(e.verdict == .cannotVerify)
        #expect(outcome(e, "area") == .unknown)
    }

    @Test("REG-04 stale, expired, unreviewed, draft or missing") func untrusted() {
        #expect(check(nil).verdict == .cannotVerify)
        var stale = S.source(); stale.refreshBy = S.day("2026-06-14")
        var expired = S.source(); expired.effectiveEnd = S.day("2026-06-14")
        for s in [stale, expired, S.source(status: .pendingReview), S.source(status: .rejected)] {
            let coverage = s.reviewStatus == .humanReviewed ? nil : [S.coverage(.pendingReview)]
            let short = check(S.pack(sources: [s], coverage: coverage)) { $0.length = S.length("5") }
            #expect(short.verdict == .cannotVerify, "an untrusted rule must not fail a fish either")
            #expect(short.constraints.allSatisfy { $0.referenceOnly && $0.outcome == .unknown })
            #expect(check(S.pack(sources: [s], coverage: coverage)).verdict == .cannotVerify)
        }
        // Due today is still current; the next local day is not.
        var due = S.source(); due.refreshBy = S.day("2026-06-15")
        #expect(check(S.pack(sources: [due])).verdict == .meetsChecked)
        #expect(check(S.pack(status: .draft)).verdict == .cannotVerify)
        #expect(check(S.pack(status: .suspended)).verdict == .cannotVerify)
        #expect(check { $0.caughtAt = S.date("2025-12-31T18:00:00Z") }.verdict == .cannotVerify)
    }

    @Test("REG-05 closures and closure freshness") func closures() {
        func notice(_ kind: Notice.Kind, _ state: Notice.State, water: WaterScope = WaterScope(), start: String? = nil) -> Notice {
            Notice(id: "n", title: "Demo closure", jurisdictionID: S.state, waterScope: water, taxa: TaxonScope(taxonIDs: [S.bass]), kind: kind, state: state, effectiveStart: start.map(S.day), sourceID: "src")
        }
        #expect(check(S.pack(notices: [notice(.closure, .active)])).verdict == .doesNotMeet)
        #expect(check(S.pack(notices: [notice(.closure, .unknown)])).verdict == .cannotVerify)
        #expect(check(S.pack(notices: [notice(.closure, .lifted)])).verdict == .meetsChecked)
        #expect(check(S.pack(notices: [notice(.closure, .active, start: "2026-06-16")])).verdict == .meetsChecked)
        #expect(check(S.pack(notices: [notice(.closure, .active, water: WaterScope(waterbodyIDs: [S.specialLake]))])).verdict == .meetsChecked)
        #expect(check(S.pack(notices: [notice(.closure, .active, water: WaterScope(areaDescription: "north arm"))])).verdict == .cannotVerify)
        // A pending rule change makes old rows unreliable in both directions.
        let changing = check(S.pack(notices: [notice(.ruleChange, .active)])) { $0.length = S.length("5") }
        #expect(changing.verdict == .cannotVerify)

        #expect(check(S.pack(closureCheck: nil)).verdict == .cannotVerify)
        #expect(check(S.pack(closureCheck: ClosureCheck(checkedAt: S.date("2026-06-12T15:59:00Z"), sourceIDs: ["src"], freshForDays: 3))).verdict == .cannotVerify)
        #expect(check(S.pack(closureCheck: ClosureCheck(checkedAt: S.date("2026-06-12T16:00:00Z"), sourceIDs: ["src"], freshForDays: 3))).verdict == .meetsChecked)
        // Offline too long does not hide a verified failure.
        #expect(check(S.pack(closureCheck: nil)) { $0.length = S.length("5") }.verdict == .doesNotMeet)
        // A device clock set back cannot make old data look fresh.
        #expect(check(S.pack(closureCheck: ClosureCheck(checkedAt: S.date("2026-06-16T16:00:00Z"), sourceIDs: ["src"], freshForDays: 3))).verdict == .cannotVerify)
    }

    @Test("REG-06 conflict without precedence") func conflict() {
        let rules = [S.minimumLength(), S.minimumLength("other", inches: "14")]
        for v in ["5", "13", "20"] {
            let e = check(S.pack(rules: rules)) { $0.length = S.length(v) }
            #expect(e.verdict == .cannotVerify, "\(v)")
            #expect(outcome(e, "length") == .unknown)
            #expect(outcome(e, "other") == .unknown)
        }
        #expect(check(S.pack(rules: [S.bag(), S.bag("bag2", max: 3)])) { $0.counts["bag2"] = $0.counts["bag"] }.verdict == .cannotVerify)
    }

    @Test("REG-07 and REG-09 boundaries and conversions", arguments: [
        ("12", LengthUnit.inches, true), ("11.99999", .inches, false), ("30.48", .centimeters, true), ("30.47", .centimeters, false),
        ("304.8", .millimeters, true), ("1", .feet, true),
    ]) func boundaries(value: String, unit: LengthUnit, ok: Bool) {
        #expect(check { $0.length = S.length(value, unit: unit) }.verdict == (ok ? .meetsChecked : .doesNotMeet))
    }

    @Test("Exclusive edge") func exclusive() {
        let over = Rule(id: "length", type: .length, taxa: TaxonScope(taxonIDs: [S.bass]), value: .length(unit: .inches, method: .total, permitted: [SizeRange(min: S.n("12"), minInclusive: false)]), sourceID: "src")
        #expect(check(S.pack(rules: [over])) { $0.length = S.length("12") }.verdict == .doesNotMeet)
        #expect(check(S.pack(rules: [over])) { $0.length = S.length("12.0001") }.verdict == .meetsChecked)
    }

    @Test("REG-08 protected and permitted slots") func slots() {
        func rule(_ ranges: [SizeRange]) -> RulePack {
            S.pack(rules: [Rule(id: "slot", type: .length, taxa: TaxonScope(taxonIDs: [S.bass]), value: .length(unit: .inches, method: .total, permitted: ranges), sourceID: "src")])
        }
        let protected = rule([SizeRange(max: S.n("12"), maxInclusive: false), SizeRange(min: S.n("15"), minInclusive: false)])
        for (v, ok) in [("11.9", true), ("12", false), ("13", false), ("15", false), ("15.1", true)] {
            #expect(check(protected) { $0.length = S.length(v) }.verdict == (ok ? .meetsChecked : .doesNotMeet), "\(v)")
        }
        let permitted = rule([SizeRange(min: S.n("12"), minInclusive: true, max: S.n("15"), maxInclusive: true)])
        for (v, ok) in [("11.9", false), ("12", true), ("15", true), ("15.1", false)] {
            #expect(check(permitted) { $0.length = S.length(v) }.verdict == (ok ? .meetsChecked : .doesNotMeet), "\(v)")
        }
    }

    @Test("REG-10, MEAS-02, MEAS-03 method and estimates") func measurement() {
        for reading in [nil, S.length("20", method: .fork), S.length("20", source: .cameraEstimate), S.length("5", source: .cameraEstimate), S.length("12.1", uncertainty: "0.25"), S.length("0")] {
            let e = check { $0.length = reading }
            #expect(e.verdict == .cannotVerify)
            #expect(outcome(e, "length") == .unknown)
            #expect(e.missingInputs.contains(.length(.total)))
        }
        #expect(check { $0.length = S.length("12.3", uncertainty: "0.25") }.verdict == .meetsChecked)
        let unspecified = Rule(id: "u", type: .length, taxa: TaxonScope(taxonIDs: [S.bass]), value: .length(unit: .inches, method: .unspecified, permitted: [SizeRange(min: S.n("12"), minInclusive: true)]), sourceID: "src")
        #expect(check(S.pack(rules: [unspecified])).verdict == .cannotVerify)

        let weight = S.pack(rules: [Rule(id: "w", type: .weight, taxa: TaxonScope(taxonIDs: [S.bass]), value: .weight(unit: .pounds, permitted: [SizeRange(min: S.n("2"), minInclusive: true)]), sourceID: "src")])
        #expect(check(weight).verdict == .cannotVerify)
        #expect(check(weight) { $0.weight = WeightReading(value: S.n("9"), unit: .pounds, source: .formula) }.verdict == .cannotVerify)
        #expect(check(weight) { $0.weight = WeightReading(value: S.n("32"), unit: .ounces, source: .physical) }.verdict == .meetsChecked)
        #expect(check(weight) { $0.weight = WeightReading(value: S.n("907.18474"), unit: .grams, source: .physical) }.verdict == .meetsChecked)
        #expect(check(weight) { $0.weight = WeightReading(value: S.n("907.18"), unit: .grams, source: .physical) }.verdict == .doesNotMeet)
    }

    @Test("REG-11 and REG-13 aggregate and possession counts") func counts() {
        let rules = [S.bag(), S.bag("species", max: 2, taxa: TaxonScope(taxonIDs: [S.bass])), S.bag("possession", max: 10, period: .possession)]
        func run(_ facts: [String: CountFact]) -> Evaluation { check(S.pack(rules: rules)) { $0.counts = facts } }
        let ok = CountFact(alreadyKept: 1, isComplete: true)
        #expect(run(["bag": ok, "species": ok, "possession": ok]).verdict == .meetsChecked)
        #expect(run(["bag": ok, "species": CountFact(alreadyKept: 2, isComplete: true), "possession": ok]).verdict == .doesNotMeet)
        let missing = run(["bag": ok, "species": ok])
        #expect(missing.verdict == .cannotVerify)
        #expect(missing.missingInputs.map(\.id) == ["count:possession"])
        #expect(run(["bag": CountFact(alreadyKept: 4, isComplete: false), "species": ok, "possession": ok]).verdict == .cannotVerify)
        #expect(run(["bag": CountFact(alreadyKept: 5, isComplete: false), "species": ok, "possession": ok]).verdict == .doesNotMeet)
        #expect(run(["bag": CountFact(alreadyKept: -1, isComplete: true), "species": ok, "possession": ok]).verdict == .cannotVerify)
    }

    @Test("A limit on large fish only counts large fish") func sizeLimitedCount() {
        let size = SizeCondition(unit: .inches, method: .total, range: SizeRange(min: S.n("22"), minInclusive: false))
        let pack = S.pack(rules: [S.bag(), S.bag("big", max: 1, size: size)])
        #expect(check(pack).verdict == .meetsChecked)
        #expect(outcome(check(pack), "big") == .notApplicable)
        #expect(check(pack) { $0.length = S.length("22") }.verdict == .meetsChecked)
        #expect(check(pack) { $0.length = S.length("23") }.verdict == .cannotVerify)
        #expect(check(pack) { $0.length = S.length("23"); $0.counts["big"] = CountFact(alreadyKept: 1, isComplete: true) }.verdict == .doesNotMeet)
        #expect(check(pack) { $0.length = nil }.verdict == .cannotVerify)
    }

    @Test("REG-14 local date, season edge and leap day") func seasons() {
        let pack = S.pack(rules: [S.season("season", "--06-15", "--09-30")])
        // 03:30 UTC on 15 June is still 14 June in the synthetic state.
        #expect(check(pack) { $0.caughtAt = S.date("2026-06-15T03:30:00Z") }.verdict == .doesNotMeet)
        #expect(check(pack) { $0.caughtAt = S.date("2026-06-15T04:00:00Z") }.verdict == .meetsChecked)
        #expect(check { $0.caughtAt = S.date("2026-06-16T14:00:00Z") }.verdict == .cannotVerify)
    }

    @Test("REG-15 permits, gear and conditions") func answers() {
        let permit = Rule(id: "permit", type: .requirement, taxa: TaxonScope(taxonIDs: [S.bass]), value: .requirement(kind: .permit, question: "Do you hold the demo permit?"), sourceID: "src")
        let pack = S.pack(rules: [permit])
        let key = RuleEvaluator.requirementKey("permit")
        #expect(check(pack).verdict == .cannotVerify)
        #expect(check(pack).missingInputs == [.answer(key: key, question: "Do you hold the demo permit?")])
        #expect(check(pack) { $0.answers[key] = true }.verdict == .meetsChecked)
        #expect(check(pack) { $0.answers[key] = false }.verdict == .doesNotMeet)

        var boat = S.minimumLength("boat", inches: "20")
        let condition = RuleCondition(kind: .mode, value: "boat", question: "Were you fishing from a boat?")
        boat.conditions = [condition]
        let conditional = S.pack(rules: [S.season(), boat])
        #expect(check(conditional).verdict == .cannotVerify)
        #expect(check(conditional) { $0.answers[condition.id] = false }.verdict == .meetsChecked)
        #expect(check(conditional) { $0.answers[condition.id] = true }.verdict == .doesNotMeet)
    }

    @Test("REG-16 synthetic data in production") func syntheticInProduction() {
        let e = RuleEvaluator(environment: .production).evaluate(S.request(), pack: S.pack())
        #expect(e.verdict == .cannotVerify)
        #expect(e.constraints.isEmpty)
    }

    @Test("REG-17 a malformed pack is not used") func malformed() {
        var pack = S.pack()
        pack.ruleSets[0].rules[0].sourceID = "nowhere"
        #expect(check(pack).verdict == .cannotVerify)
        #expect(check(pack).constraints.isEmpty)
    }

    @Test("SC-03 look-alikes and unknown species") func species() {
        #expect(check { $0.identity = .ambiguous([S.bass, S.lookAlike]) }.verdict == .cannotVerify)
        #expect(check { $0.identity = .unknown }.verdict == .cannotVerify)
        #expect(check { $0.identity = .confirmed(S.sturgeon) }.verdict == .cannotVerify)
        // Covered, but with no rows at all: nothing was checked, so nothing is affirmed.
        #expect(check { $0.identity = .confirmed(S.trout) }.verdict == .cannotVerify)
    }

    @Test("GEO-02 to GEO-04 unsettled places", arguments: PlaceAmbiguity.allCases) func places(a: PlaceAmbiguity) {
        for v in ["5", "14"] {
            #expect(check { $0.place.ambiguities = [a]; $0.length = S.length(v) }.verdict == .cannotVerify)
        }
    }

    @Test("Unconfirmed, shared, unknown and contradictory places") func placeInputs() {
        #expect(check { $0.place.confirmedByUser = false }.verdict == .cannotVerify)
        #expect(check { $0.place.waterbodyID = S.borderLake }.verdict == .cannotVerify)
        #expect(check { $0.place.jurisdictionID = nil }.verdict == .cannotVerify)
        #expect(check { $0.place.jurisdictionID = "us-zz" }.verdict == .cannotVerify)
        #expect(check { $0.place.waterbodyID = "not-listed" }.verdict == .cannotVerify)
        #expect(check { $0.place.waterClass = .saltwater }.verdict == .cannotVerify)
        #expect(check { $0.place.waterbodyID = nil; $0.place.waterClass = .freshwater }.verdict == .cannotVerify)
    }

    @Test("Partial coverage never rolls up to a pass") func coverage() {
        #expect(check(S.pack(coverage: [])).verdict == .cannotVerify)
        for s in CoverageStatus.allCases where s != .verified { #expect(check(S.pack(coverage: [S.coverage(s)])).verdict == .cannotVerify) }
        var second = S.coverage(.partial, gaps: ["Trout stream list not covered"]); second.id = "second"
        let e = check(S.pack(coverage: [S.coverage(), second]))
        #expect(e.verdict == .cannotVerify)
        #expect(e.reasons.contains("Trout stream list not covered"))
        #expect(check(S.pack(coverage: [S.coverage(.partial)])) { $0.length = S.length("5") }.verdict == .doesNotMeet)
    }

    @Test("A rule for every fish applies, but never affirms an uncovered species") func everyFish() {
        let release = Rule(id: "all", type: .retentionProhibited, taxa: TaxonScope(), waterScope: WaterScope(waterbodyIDs: [S.specialLake]), value: .retentionProhibited(reason: "Release all fish"), sourceID: "src")
        let pack = S.pack(rules: [S.season(), release])
        #expect(check(pack) { $0.place.waterbodyID = S.specialLake; $0.identity = .confirmed(S.sturgeon) }.verdict == .doesNotMeet)
        #expect(check(pack) { $0.identity = .confirmed(S.sturgeon) }.verdict == .cannotVerify)
    }

    @Test("Unparsed rules block a pass") func unparsed() {
        let r = Rule(id: "x", type: .unparsed, taxa: TaxonScope(taxonIDs: [S.bass]), value: .unparsed(summary: "Something odd"), sourceID: "src")
        #expect(check(S.pack(rules: [S.season(), r])).verdict == .cannotVerify)
    }

    /// Whatever single input is damaged, the answer must never become or stay a pass.
    @Test("No single defect survives as a pass") func singleDefects() {
        let defects: [(inout EvaluationRequest) -> Void] = [
            { $0.identity = .unknown }, { $0.place = CatchPlace() }, { $0.length = nil }, { $0.counts = [:] },
            { $0.asOf = S.date("2026-08-01T00:00:00Z") }, { $0.asOf = S.date("2026-05-01T00:00:00Z"); $0.caughtAt = $0.asOf },
        ]
        for d in defects { #expect(check(S.pack(), d).verdict != .meetsChecked) }
    }
}

@Suite("Rule pack validator") struct ValidatorTests {
    private func errors(_ change: (inout RulePack) -> Void) -> [PackProblem] {
        var p = S.pack(); change(&p)
        return RulePackValidator().validate(p).filter { $0.severity == .error }
    }
    @Test func acceptsGoodPack() { #expect(errors { _ in }.isEmpty) }
    @Test func rejectsBadPacks() {
        #expect(!errors { $0.schemaVersion = 2 }.isEmpty)
        #expect(!errors { $0.sources[0].reviewer = nil }.isEmpty)
        #expect(!errors { $0.sources[0].officialURL = "http://example.com" }.isEmpty)
        #expect(!errors { $0.coverage[0].gaps = ["gap"] }.isEmpty)
        #expect(!errors { $0.coverage[0].taxa = TaxonScope() }.isEmpty)
        #expect(!errors { $0.coverage[0].ruleTypes = [.length] }.isEmpty)
        #expect(!errors { $0.ruleSets[0].rules.append($0.ruleSets[0].rules[0]) }.isEmpty)
        #expect(!errors { $0.ruleSets[0].rules[1].overrides = ["bag"] }.isEmpty)
        #expect(!errors { $0.ruleSets[0].rules[1].value = .length(unit: .inches, method: .total, permitted: [SizeRange(min: S.n("12"))]) }.isEmpty)
        #expect(!errors { $0.ruleSets[0].rules[0].value = .season(open: [], closed: []) }.isEmpty)
        let noSource = ClosureCheck(checkedAt: S.now, sourceIDs: [], freshForDays: 1)
        #expect(!errors { $0.closureCheck = noSource }.isEmpty)
    }
    @Test func rejectsOverrideCycle() {
        #expect(errors {
            $0.ruleSets[0].rules = [S.minimumLength("a", overrides: ["b"]), S.minimumLength("b", overrides: ["a"])]
        }.contains { $0.message == "override cycle" })
    }
    @Test func roundTrips() throws {
        let size = SizeCondition(unit: .inches, method: .fork, range: SizeRange(min: S.n("22"), minInclusive: false))
        let extra = [S.bag("size", size: size),
                     Rule(id: "p", type: .retentionProhibited, taxa: TaxonScope(taxonIDs: [S.trout]), value: .retentionProhibited(reason: "x"), sourceID: "src"),
                     Rule(id: "q", type: .requirement, taxa: TaxonScope(taxonIDs: [S.trout]), value: .requirement(kind: .gear, question: "q?"), sourceID: "src"),
                     Rule(id: "u", type: .unparsed, taxa: TaxonScope(taxonIDs: [S.trout]), value: .unparsed(summary: "s"), sourceID: "src"),
                     Rule(id: "w", type: .weight, taxa: TaxonScope(taxonIDs: [S.trout]), value: .weight(unit: .pounds, permitted: [SizeRange(max: S.n("2.5"), maxInclusive: true)]), sourceID: "src")]
        let pack = S.pack(rules: [S.season(), S.minimumLength(), S.bag()] + extra)
        let data = try FinScoutJSON.encoder().encode(pack)
        #expect(try FinScoutJSON.decoder().decode(RulePack.self, from: data) == pack)
    }
}
