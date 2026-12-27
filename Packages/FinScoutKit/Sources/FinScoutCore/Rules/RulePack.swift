import Foundation

public typealias TaxonID = String

public struct Jurisdiction: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case state, federal, tribal, refuge, park, interstate }
    public var id: String
    public var name: String
    public var type: Kind
    public var authority: String
    public var parentIDs: [String]
    public var timeZone: String
    public var officialURL: String?

    public init(id: String, name: String, type: Kind, authority: String, parentIDs: [String] = [], timeZone: String, officialURL: String? = nil) {
        self.id = id; self.name = name; self.type = type; self.authority = authority
        self.parentIDs = parentIDs; self.timeZone = timeZone; self.officialURL = officialURL
    }
    enum CodingKeys: String, CodingKey { case id, name, type, authority, parentIDs, timeZone, officialURL }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        type = try c.decode(Kind.self, forKey: .type)
        authority = try c.decode(String.self, forKey: .authority)
        parentIDs = try c.list(.parentIDs)
        timeZone = try c.decode(String.self, forKey: .timeZone)
        officialURL = try c.decodeIfPresent(String.self, forKey: .officialURL)
    }
}

public enum WaterClass: String, Codable, Sendable, CaseIterable {
    case freshwater, saltwater, tidal
    public var title: String {
        switch self {
        case .freshwater: return "Freshwater"
        case .saltwater: return "Saltwater"
        case .tidal: return "Tidal"
        }
    }
}

public struct GeoBounds: Codable, Hashable, Sendable {
    public var minLat: Double
    public var minLon: Double
    public var maxLat: Double
    public var maxLon: Double
    public init(minLat: Double, minLon: Double, maxLat: Double, maxLon: Double) {
        self.minLat = minLat; self.minLon = minLon; self.maxLat = maxLat; self.maxLon = maxLon
    }
}

public struct Waterbody: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case lake, river, stream, estuary, coastal, offshore, pond, other }
    public var id: String
    public var name: String
    public var aliases: [String]
    public var jurisdictionIDs: [String]
    public var kind: Kind
    public var waterClasses: [WaterClass]
    /// Shared between states or authorities. The app cannot settle which authority's rules govern.
    public var coManaged: Bool
    public var boundaryNotes: String?
    public var bounds: GeoBounds?

    public init(id: String, name: String, aliases: [String] = [], jurisdictionIDs: [String], kind: Kind, waterClasses: [WaterClass], coManaged: Bool = false, boundaryNotes: String? = nil, bounds: GeoBounds? = nil) {
        self.id = id; self.name = name; self.aliases = aliases; self.jurisdictionIDs = jurisdictionIDs
        self.kind = kind; self.waterClasses = waterClasses; self.coManaged = coManaged
        self.boundaryNotes = boundaryNotes; self.bounds = bounds
    }
    enum CodingKeys: String, CodingKey { case id, name, aliases, jurisdictionIDs, kind, waterClasses, coManaged, boundaryNotes, bounds }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        aliases = try c.list(.aliases)
        jurisdictionIDs = try c.list(.jurisdictionIDs)
        kind = try c.decode(Kind.self, forKey: .kind)
        waterClasses = try c.list(.waterClasses)
        // Required on purpose: silence about shared waters must not read as "not shared".
        coManaged = try c.decode(Bool.self, forKey: .coManaged)
        boundaryNotes = try c.decodeIfPresent(String.self, forKey: .boundaryNotes)
        bounds = try c.decodeIfPresent(GeoBounds.self, forKey: .bounds)
    }
}

public struct TaxonGroup: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var taxonIDs: [TaxonID]
    public var sourceID: String?
    public var notes: String?
    public init(id: String, name: String, taxonIDs: [TaxonID], sourceID: String? = nil, notes: String? = nil) {
        self.id = id; self.name = name; self.taxonIDs = taxonIDs; self.sourceID = sourceID; self.notes = notes
    }
}

public struct Source: Codable, Hashable, Sendable, Identifiable {
    public enum ReviewStatus: String, Codable, Sendable { case unreviewed, pendingReview, humanReviewed, rejected }
    public var id: String
    public var jurisdictionID: String?
    public var authority: String
    public var officialURL: String
    public var title: String
    public var section: String?
    public var revision: String?
    public var effectiveStart: CalendarDate?
    public var effectiveEnd: CalendarDate?
    public var publishedDate: CalendarDate?
    public var retrievedAt: Date?
    public var lastReviewedAt: Date?
    public var reviewer: String?
    public var refreshBy: CalendarDate?
    public var updateIntervalDays: Int?
    public var ingestionMethod: String?
    public var rights: String?
    public var contentHash: String?
    public var reviewStatus: ReviewStatus
    public var notes: String?

    public init(id: String, jurisdictionID: String? = nil, authority: String, officialURL: String, title: String, section: String? = nil, revision: String? = nil, effectiveStart: CalendarDate? = nil, effectiveEnd: CalendarDate? = nil, retrievedAt: Date? = nil, lastReviewedAt: Date? = nil, reviewer: String? = nil, refreshBy: CalendarDate? = nil, rights: String? = nil, reviewStatus: ReviewStatus, notes: String? = nil) {
        self.id = id; self.jurisdictionID = jurisdictionID; self.authority = authority
        self.officialURL = officialURL; self.title = title; self.section = section; self.revision = revision
        self.effectiveStart = effectiveStart; self.effectiveEnd = effectiveEnd; self.retrievedAt = retrievedAt
        self.lastReviewedAt = lastReviewedAt; self.reviewer = reviewer; self.refreshBy = refreshBy
        self.rights = rights; self.reviewStatus = reviewStatus; self.notes = notes
    }
}

public struct WaterScope: Codable, Hashable, Sendable {
    /// Empty means every water in the jurisdiction, narrowed by `waterClasses`.
    public var waterbodyIDs: [String]
    public var excludedWaterbodyIDs: [String]
    public var waterClasses: [WaterClass]
    /// Words for an area that no waterbody ID expresses. Its presence makes applicability unknown.
    public var areaDescription: String?

    public init(waterbodyIDs: [String] = [], excludedWaterbodyIDs: [String] = [], waterClasses: [WaterClass] = [], areaDescription: String? = nil) {
        self.waterbodyIDs = waterbodyIDs; self.excludedWaterbodyIDs = excludedWaterbodyIDs
        self.waterClasses = waterClasses; self.areaDescription = areaDescription
    }
    enum CodingKeys: String, CodingKey { case waterbodyIDs, excludedWaterbodyIDs, waterClasses, areaDescription }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        waterbodyIDs = try c.list(.waterbodyIDs)
        excludedWaterbodyIDs = try c.list(.excludedWaterbodyIDs)
        waterClasses = try c.list(.waterClasses)
        areaDescription = try c.decodeIfPresent(String.self, forKey: .areaDescription)
    }
}

/// Empty means every fish.
public struct TaxonScope: Codable, Hashable, Sendable {
    public var taxonIDs: [TaxonID]
    public var groupIDs: [String]
    public init(taxonIDs: [TaxonID] = [], groupIDs: [String] = []) { self.taxonIDs = taxonIDs; self.groupIDs = groupIDs }
    public var isEveryFish: Bool { taxonIDs.isEmpty && groupIDs.isEmpty }
    enum CodingKeys: String, CodingKey { case taxonIDs, groupIDs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        taxonIDs = try c.list(.taxonIDs)
        groupIDs = try c.list(.groupIDs)
    }
}

public struct RuleCondition: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable { case mode, gear, residency, permit, age, other }
    public var kind: Kind
    public var value: String
    /// A yes/no question. The rule applies only when every condition is answered yes.
    public var question: String
    public init(kind: Kind, value: String, question: String) { self.kind = kind; self.value = value; self.question = question }
    /// The same condition on two rules shares one answer.
    public var id: String { "condition:\(kind.rawValue):\(value)" }
}

public struct SizeCondition: Codable, Hashable, Sendable {
    public var unit: LengthUnit
    public var method: LengthMethod
    public var range: SizeRange
    public init(unit: LengthUnit, method: LengthMethod, range: SizeRange) { self.unit = unit; self.method = method; self.range = range }
}

public enum RuleType: String, Codable, Sendable, CaseIterable {
    case retentionProhibited, season, length, weight, count, requirement, unparsed
    public var title: String {
        switch self {
        case .retentionProhibited: return "Retention"
        case .season: return "Season"
        case .length: return "Length"
        case .weight: return "Weight"
        case .count: return "Bag and possession"
        case .requirement: return "Requirement"
        case .unparsed: return "Other rule"
        }
    }
}

public enum RuleValue: Hashable, Sendable {
    case retentionProhibited(reason: String?)
    case season(open: [SeasonPeriod], closed: [SeasonPeriod])
    case length(unit: LengthUnit, method: LengthMethod, permitted: [SizeRange])
    case weight(unit: WeightUnit, permitted: [SizeRange])
    case count(max: Int, period: CountPeriod, per: CountParty, sizeRange: SizeCondition?)
    case requirement(kind: RequirementKind, question: String)
    case unparsed(summary: String)

    public enum CountPeriod: String, Codable, Sendable {
        case daily, possession, trip
        public var title: String {
            switch self { case .daily: return "Daily"; case .possession: return "Possession"; case .trip: return "Trip" }
        }
    }
    public enum CountParty: String, Codable, Sendable { case person, vessel, party }
    public enum RequirementKind: String, Codable, Sendable { case permit, licence, gear, reporting, other }
}

public struct Rule: Hashable, Sendable, Identifiable {
    public var id: String
    public var type: RuleType
    public var taxa: TaxonScope
    public var waterScope: WaterScope
    public var effectiveStart: CalendarDate?
    public var effectiveEnd: CalendarDate?
    public var conditions: [RuleCondition]
    public var value: RuleValue
    public var overrides: [String]
    public var overrideBasis: String?
    public var originalText: String?
    public var locator: String?
    public var sourceID: String
    public var notes: String?

    public init(id: String, type: RuleType, taxa: TaxonScope, waterScope: WaterScope = WaterScope(), effectiveStart: CalendarDate? = nil, effectiveEnd: CalendarDate? = nil, conditions: [RuleCondition] = [], value: RuleValue, overrides: [String] = [], overrideBasis: String? = nil, originalText: String? = nil, locator: String? = nil, sourceID: String, notes: String? = nil) {
        self.id = id; self.type = type; self.taxa = taxa; self.waterScope = waterScope
        self.effectiveStart = effectiveStart; self.effectiveEnd = effectiveEnd; self.conditions = conditions
        self.value = value; self.overrides = overrides; self.overrideBasis = overrideBasis
        self.originalText = originalText; self.locator = locator; self.sourceID = sourceID; self.notes = notes
    }
}

extension Rule: Codable {
    enum CodingKeys: String, CodingKey {
        case id, type, taxa, waterScope, effectiveStart, effectiveEnd, conditions, value, overrides, overrideBasis, originalText, locator, sourceID, notes
    }
    private struct Reason: Codable { var reason: String? }
    private struct Season: Codable { var open: [SeasonPeriod]?; var closed: [SeasonPeriod]? }
    private struct Length: Codable { var unit: LengthUnit; var method: LengthMethod; var permitted: [SizeRange] }
    private struct Weight: Codable { var unit: WeightUnit; var permitted: [SizeRange] }
    private struct Count: Codable { var max: Int; var period: RuleValue.CountPeriod; var per: RuleValue.CountParty; var sizeRange: SizeCondition? }
    private struct Requirement: Codable { var kind: RuleValue.RequirementKind; var question: String }
    private struct Unparsed: Codable { var summary: String }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        type = try c.decode(RuleType.self, forKey: .type)
        taxa = try c.decode(TaxonScope.self, forKey: .taxa)
        waterScope = try c.decode(WaterScope.self, forKey: .waterScope)
        effectiveStart = try c.decodeIfPresent(CalendarDate.self, forKey: .effectiveStart)
        effectiveEnd = try c.decodeIfPresent(CalendarDate.self, forKey: .effectiveEnd)
        conditions = try c.list(.conditions)
        overrides = try c.list(.overrides)
        overrideBasis = try c.decodeIfPresent(String.self, forKey: .overrideBasis)
        originalText = try c.decodeIfPresent(String.self, forKey: .originalText)
        locator = try c.decodeIfPresent(String.self, forKey: .locator)
        sourceID = try c.decode(String.self, forKey: .sourceID)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        switch type {
        case .retentionProhibited:
            value = .retentionProhibited(reason: try c.decodeIfPresent(Reason.self, forKey: .value)?.reason)
        case .season:
            let s = try c.decode(Season.self, forKey: .value)
            value = .season(open: s.open ?? [], closed: s.closed ?? [])
        case .length:
            let l = try c.decode(Length.self, forKey: .value)
            value = .length(unit: l.unit, method: l.method, permitted: l.permitted)
        case .weight:
            let w = try c.decode(Weight.self, forKey: .value)
            value = .weight(unit: w.unit, permitted: w.permitted)
        case .count:
            let n = try c.decode(Count.self, forKey: .value)
            value = .count(max: n.max, period: n.period, per: n.per, sizeRange: n.sizeRange)
        case .requirement:
            let r = try c.decode(Requirement.self, forKey: .value)
            value = .requirement(kind: r.kind, question: r.question)
        case .unparsed:
            value = .unparsed(summary: try c.decode(Unparsed.self, forKey: .value).summary)
        }
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(type, forKey: .type)
        try c.encode(taxa, forKey: .taxa)
        try c.encode(waterScope, forKey: .waterScope)
        try c.encodeIfPresent(effectiveStart, forKey: .effectiveStart)
        try c.encodeIfPresent(effectiveEnd, forKey: .effectiveEnd)
        try c.encode(conditions, forKey: .conditions)
        try c.encode(overrides, forKey: .overrides)
        try c.encodeIfPresent(overrideBasis, forKey: .overrideBasis)
        try c.encodeIfPresent(originalText, forKey: .originalText)
        try c.encodeIfPresent(locator, forKey: .locator)
        try c.encode(sourceID, forKey: .sourceID)
        try c.encodeIfPresent(notes, forKey: .notes)
        switch value {
        case .retentionProhibited(let reason): try c.encode(Reason(reason: reason), forKey: .value)
        case .season(let open, let closed):
            try c.encode(Season(open: open.isEmpty ? nil : open, closed: closed.isEmpty ? nil : closed), forKey: .value)
        case .length(let u, let m, let p): try c.encode(Length(unit: u, method: m, permitted: p), forKey: .value)
        case .weight(let u, let p): try c.encode(Weight(unit: u, permitted: p), forKey: .value)
        case .count(let m, let p, let per, let s): try c.encode(Count(max: m, period: p, per: per, sizeRange: s), forKey: .value)
        case .requirement(let k, let q): try c.encode(Requirement(kind: k, question: q), forKey: .value)
        case .unparsed(let s): try c.encode(Unparsed(summary: s), forKey: .value)
        }
    }
}

public struct RuleSet: Codable, Hashable, Sendable, Identifiable {
    public enum Status: String, Codable, Sendable { case draft, published, suspended }
    public var id: String
    public var version: String
    public var name: String
    public var jurisdictionID: String
    public var status: Status
    public var effectiveStart: CalendarDate?
    public var effectiveEnd: CalendarDate?
    public var sourceIDs: [String]
    public var rules: [Rule]
    public init(id: String, version: String, name: String, jurisdictionID: String, status: Status, effectiveStart: CalendarDate?, effectiveEnd: CalendarDate?, sourceIDs: [String], rules: [Rule]) {
        self.id = id; self.version = version; self.name = name; self.jurisdictionID = jurisdictionID; self.status = status
        self.effectiveStart = effectiveStart; self.effectiveEnd = effectiveEnd; self.sourceIDs = sourceIDs; self.rules = rules
    }
}

public enum CoverageStatus: String, Codable, Sendable, CaseIterable {
    case directoryOnly, pendingReview, partial, verified, stale, suspended
    public var title: String {
        switch self {
        case .directoryOnly: return "Official links only"
        case .pendingReview: return "Awaiting review"
        case .partial: return "Partly covered"
        case .verified: return "Reviewed"
        case .stale: return "Out of date"
        case .suspended: return "Suspended"
        }
    }
}

public struct Coverage: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var jurisdictionID: String
    public var waterScope: WaterScope
    public var taxa: TaxonScope
    public var ruleTypes: [RuleType]
    public var status: CoverageStatus
    public var effectiveStart: CalendarDate?
    public var effectiveEnd: CalendarDate?
    public var sourceIDs: [String]
    public var gaps: [String]
    public var notes: String?

    public init(id: String, jurisdictionID: String, waterScope: WaterScope, taxa: TaxonScope, ruleTypes: [RuleType], status: CoverageStatus, effectiveStart: CalendarDate?, effectiveEnd: CalendarDate?, sourceIDs: [String], gaps: [String] = [], notes: String? = nil) {
        self.id = id; self.jurisdictionID = jurisdictionID; self.waterScope = waterScope; self.taxa = taxa
        self.ruleTypes = ruleTypes; self.status = status; self.effectiveStart = effectiveStart
        self.effectiveEnd = effectiveEnd; self.sourceIDs = sourceIDs; self.gaps = gaps; self.notes = notes
    }
    /// The rule types that must all have been looked for before coverage counts as complete.
    public static let requiredTypes: Set<RuleType> = [.retentionProhibited, .season, .length, .weight, .count, .requirement]
    public var isComplete: Bool { status == .verified && gaps.isEmpty && Coverage.requiredTypes.isSubset(of: Set(ruleTypes)) }
}

public struct Notice: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable { case closure, ruleChange, advisory }
    public enum State: String, Codable, Sendable { case active, lifted, unknown }
    public var id: String
    public var title: String
    public var jurisdictionID: String
    public var waterScope: WaterScope
    public var taxa: TaxonScope
    public var kind: Kind
    public var state: State
    public var effectiveStart: CalendarDate?
    public var effectiveEnd: CalendarDate?
    public var sourceID: String
    public var checkedAt: Date?
    public init(id: String, title: String, jurisdictionID: String, waterScope: WaterScope, taxa: TaxonScope, kind: Kind, state: State, effectiveStart: CalendarDate? = nil, effectiveEnd: CalendarDate? = nil, sourceID: String, checkedAt: Date? = nil) {
        self.id = id; self.title = title; self.jurisdictionID = jurisdictionID; self.waterScope = waterScope; self.taxa = taxa
        self.kind = kind; self.state = state; self.effectiveStart = effectiveStart; self.effectiveEnd = effectiveEnd
        self.sourceID = sourceID; self.checkedAt = checkedAt
    }
}

public struct ClosureCheck: Codable, Hashable, Sendable {
    public var checkedAt: Date
    public var sourceIDs: [String]
    public var freshForDays: Int
    public init(checkedAt: Date, sourceIDs: [String], freshForDays: Int) {
        self.checkedAt = checkedAt; self.sourceIDs = sourceIDs; self.freshForDays = freshForDays
    }
}

public struct RulePack: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var packID: String?
    public var version: String
    public var dataClass: DataClass
    public var publishedAt: Date?
    public var changeNotes: String?
    public var jurisdictions: [Jurisdiction]
    public var waterbodies: [Waterbody]
    public var taxonGroups: [TaxonGroup]
    public var sources: [Source]
    public var ruleSets: [RuleSet]
    public var coverage: [Coverage]
    public var notices: [Notice]
    public var closureCheck: ClosureCheck?

    public init(schemaVersion: Int = 1, packID: String? = nil, version: String, dataClass: DataClass, publishedAt: Date? = nil, changeNotes: String? = nil, jurisdictions: [Jurisdiction], waterbodies: [Waterbody], taxonGroups: [TaxonGroup], sources: [Source], ruleSets: [RuleSet], coverage: [Coverage], notices: [Notice] = [], closureCheck: ClosureCheck? = nil) {
        self.schemaVersion = schemaVersion; self.packID = packID; self.version = version; self.dataClass = dataClass
        self.publishedAt = publishedAt; self.changeNotes = changeNotes; self.jurisdictions = jurisdictions
        self.waterbodies = waterbodies; self.taxonGroups = taxonGroups; self.sources = sources
        self.ruleSets = ruleSets; self.coverage = coverage; self.notices = notices; self.closureCheck = closureCheck
    }
    enum CodingKeys: String, CodingKey {
        case schemaVersion, packID, version, dataClass, publishedAt, changeNotes, jurisdictions, waterbodies, taxonGroups, sources, ruleSets, coverage, notices, closureCheck
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        packID = try c.decodeIfPresent(String.self, forKey: .packID)
        version = try c.decode(String.self, forKey: .version)
        dataClass = try c.decode(DataClass.self, forKey: .dataClass)
        publishedAt = try c.decodeIfPresent(Date.self, forKey: .publishedAt)
        changeNotes = try c.decodeIfPresent(String.self, forKey: .changeNotes)
        jurisdictions = try c.list(.jurisdictions)
        waterbodies = try c.list(.waterbodies)
        taxonGroups = try c.list(.taxonGroups)
        sources = try c.list(.sources)
        ruleSets = try c.list(.ruleSets)
        coverage = try c.list(.coverage)
        notices = try c.list(.notices)
        closureCheck = try c.decodeIfPresent(ClosureCheck.self, forKey: .closureCheck)
    }

    public func source(_ id: String) -> Source? { sources.first { $0.id == id } }
    public func jurisdiction(_ id: String) -> Jurisdiction? { jurisdictions.first { $0.id == id } }
    public func waterbody(_ id: String) -> Waterbody? { waterbodies.first { $0.id == id } }

    public func matches(_ scope: TaxonScope, taxon: TaxonID) -> Bool {
        scope.isEveryFish || scope.taxonIDs.contains(taxon) || scope.groupIDs.contains { g in
            taxonGroups.first { $0.id == g }?.taxonIDs.contains(taxon) ?? false
        }
    }
    /// Every species a scope covers, with groups expanded.
    public func taxa(in scope: TaxonScope) -> Set<TaxonID> {
        var out = Set(scope.taxonIDs)
        for g in taxonGroups where scope.groupIDs.contains(g.id) { out.formUnion(g.taxonIDs) }
        return out
    }
}
