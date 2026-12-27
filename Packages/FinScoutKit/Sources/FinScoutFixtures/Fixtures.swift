import FinScoutCore
import Foundation

/// Invented data. No name, limit or date here describes a real species, place or regulation.
public enum Synthetic {
    public static let bass = "synthetic-demo-bass"
    public static let lookAlike = "synthetic-demo-bass-lookalike"
    public static let trout = "synthetic-demo-trout"
    public static let sturgeon = "synthetic-demo-sturgeon"

    public static let state = "synthetic-state"
    public static let lake = "synthetic-lake"
    public static let specialLake = "synthetic-special-lake"
    public static let borderLake = "synthetic-border-lake"

    public static func date(_ s: String) -> Date { ISO8601DateFormatter().date(from: s)! }
    public static func day(_ s: String) -> CalendarDate { CalendarDate(s)! }
    public static func n(_ s: String) -> ExactDecimal { ExactDecimal(s)! }

    /// Noon on 15 June 2026 in the synthetic state's time zone (America/New_York).
    public static let now = date("2026-06-15T16:00:00Z")

    public static func source(_ id: String = "src", status: Source.ReviewStatus = .humanReviewed) -> Source {
        Source(id: id, jurisdictionID: state, authority: "Synthetic Test Agency", officialURL: "https://example.com/rules", title: "Synthetic rules (not real)",
               section: "Test section", revision: "test", effectiveStart: day("2026-01-01"), effectiveEnd: day("2026-12-31"),
               retrievedAt: date("2026-06-01T00:00:00Z"), lastReviewedAt: status == .humanReviewed ? date("2026-06-01T00:00:00Z") : nil,
               reviewer: status == .humanReviewed ? "Synthetic reviewer" : nil, refreshBy: day("2026-07-01"), rights: "Invented", reviewStatus: status)
    }

    public static func minimumLength(_ id: String = "length", inches: String = "12", water: WaterScope = WaterScope(), overrides: [String] = []) -> Rule {
        Rule(id: id, type: .length, taxa: TaxonScope(taxonIDs: [bass]), waterScope: water,
             value: .length(unit: .inches, method: .total, permitted: [SizeRange(min: n(inches), minInclusive: true)]),
             overrides: overrides, overrideBasis: overrides.isEmpty ? nil : "Synthetic: special rules replace statewide rules", locator: "Test row", sourceID: "src")
    }

    public static func bag(_ id: String = "bag", max: Int = 5, period: RuleValue.CountPeriod = .daily, taxa: TaxonScope = TaxonScope(groupIDs: ["group"]), size: SizeCondition? = nil) -> Rule {
        Rule(id: id, type: .count, taxa: taxa, value: .count(max: max, period: period, per: .person, sizeRange: size), locator: "Test row", sourceID: "src")
    }

    public static func season(_ id: String = "season", _ start: String = "--01-01", _ end: String = "--12-31") -> Rule {
        Rule(id: id, type: .season, taxa: TaxonScope(taxonIDs: [bass]), value: .season(open: [SeasonPeriod(start: SeasonDay(start)!, end: SeasonDay(end)!)], closed: []), sourceID: "src")
    }

    public static func pack(rules: [Rule]? = nil, sources: [Source]? = nil, coverage: [Coverage]? = nil, notices: [Notice] = [],
                            closureCheck: ClosureCheck? = ClosureCheck(checkedAt: date("2026-06-15T12:00:00Z"), sourceIDs: ["src"], freshForDays: 3),
                            status: RuleSet.Status = .published, dataClass: DataClass = .synthetic) -> RulePack {
        RulePack(packID: "synthetic", version: "synthetic-1", dataClass: dataClass, publishedAt: date("2026-06-01T00:00:00Z"),
                 jurisdictions: [Jurisdiction(id: state, name: "Synthetic State", type: .state, authority: "Synthetic Test Agency", timeZone: "America/New_York", officialURL: "https://example.com"),
                                 Jurisdiction(id: "synthetic-neighbour", name: "Synthetic Neighbour", type: .state, authority: "Other Test Agency", timeZone: "America/New_York")],
                 waterbodies: [Waterbody(id: lake, name: "Demo Lake", jurisdictionIDs: [state], kind: .lake, waterClasses: [.freshwater]),
                               Waterbody(id: specialLake, name: "Demo Special Lake", jurisdictionIDs: [state], kind: .lake, waterClasses: [.freshwater]),
                               Waterbody(id: borderLake, name: "Demo Border Lake", jurisdictionIDs: [state, "synthetic-neighbour"], kind: .lake, waterClasses: [.freshwater], coManaged: true)],
                 taxonGroups: [TaxonGroup(id: "group", name: "Demo bass group", taxonIDs: [bass, lookAlike], sourceID: "src")],
                 sources: sources ?? [source()],
                 ruleSets: [RuleSet(id: "set", version: "1", name: "Synthetic statewide rules", jurisdictionID: state, status: status,
                                    effectiveStart: day("2026-01-01"), effectiveEnd: day("2026-12-31"), sourceIDs: ["src"],
                                    rules: rules ?? [season(), minimumLength(), bag()])],
                 coverage: coverage ?? [self.coverage()], notices: notices, closureCheck: closureCheck)
    }

    public static func coverage(_ status: CoverageStatus = .verified, gaps: [String] = [], water: WaterScope = WaterScope(waterClasses: [.freshwater]), types: [RuleType] = RuleType.allCases) -> Coverage {
        Coverage(id: "coverage", jurisdictionID: state, waterScope: water, taxa: TaxonScope(taxonIDs: [bass, trout]), ruleTypes: types, status: status,
                 effectiveStart: day("2026-01-01"), effectiveEnd: day("2026-12-31"), sourceIDs: ["src"], gaps: gaps)
    }

    public static func length(_ v: String, unit: LengthUnit = .inches, method: LengthMethod = .total, source: MeasurementSource = .physical, uncertainty: String? = nil) -> LengthReading {
        LengthReading(value: n(v), unit: unit, method: method, source: source, uncertainty: uncertainty.map(n))
    }

    /// Every input known and passing against `pack()`.
    public static func request() -> EvaluationRequest {
        EvaluationRequest(identity: .confirmed(bass), place: CatchPlace(jurisdictionID: state, waterbodyID: lake, confirmedByUser: true),
                          caughtAt: date("2026-06-15T14:00:00Z"), asOf: now, length: length("14"), counts: ["bag": CountFact(alreadyKept: 0, isComplete: true)])
    }
}
