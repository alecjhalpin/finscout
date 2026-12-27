import Foundation

public enum SpeciesIdentity: Hashable, Codable, Sendable {
    case confirmed(TaxonID)
    /// The angler or the classifier could not separate these.
    case ambiguous([TaxonID])
    case unknown
}

/// Why the app cannot settle which rules govern the place.
public enum PlaceAmbiguity: String, Hashable, Codable, Sendable, CaseIterable {
    case notConfirmed, nearBoundary, approximateFix, staleFix, multipleWaterbodies, coManaged, conflictsWithFix, offshore, unsupportedJurisdiction

    public var message: String {
        switch self {
        case .notConfirmed: return "Confirm the state and waterbody where the fish was caught."
        case .nearBoundary: return "The location is close to a boundary between jurisdictions."
        case .approximateFix: return "The location is only approximate."
        case .staleFix: return "The location reading is not from when the fish was caught."
        case .multipleWaterbodies: return "More than one waterbody matches this location."
        case .coManaged: return "This water is shared by more than one authority. FinScout cannot tell whose rules govern."
        case .conflictsWithFix: return "The place you chose does not match the location reading."
        case .offshore: return "Offshore waters may be under federal rules that FinScout has not reviewed."
        case .unsupportedJurisdiction: return "FinScout has no reviewed rules for this jurisdiction."
        }
    }
}

public struct CatchPlace: Hashable, Codable, Sendable {
    public var jurisdictionID: String?
    public var waterbodyID: String?
    /// True when the angler says the water is not in FinScout's list. Rules that name particular waters stay unresolved.
    public var waterClass: WaterClass?
    public var confirmedByUser: Bool
    public var ambiguities: Set<PlaceAmbiguity>

    public init(jurisdictionID: String? = nil, waterbodyID: String? = nil, waterClass: WaterClass? = nil, confirmedByUser: Bool = false, ambiguities: Set<PlaceAmbiguity> = []) {
        self.jurisdictionID = jurisdictionID; self.waterbodyID = waterbodyID; self.waterClass = waterClass
        self.confirmedByUser = confirmedByUser; self.ambiguities = ambiguities
    }
}

/// How many fish were already kept in a count rule's scope, before this one.
public struct CountFact: Hashable, Codable, Sendable {
    public var alreadyKept: Int
    /// The angler confirmed that this is everything the rule counts, including fish kept outside the app.
    public var isComplete: Bool
    public init(alreadyKept: Int, isComplete: Bool) { self.alreadyKept = alreadyKept; self.isComplete = isComplete }
}

public struct EvaluationRequest: Hashable, Sendable {
    public var identity: SpeciesIdentity
    public var place: CatchPlace
    public var caughtAt: Date
    /// The moment of the check. Freshness is judged against this.
    public var asOf: Date
    public var length: LengthReading?
    public var weight: WeightReading?
    /// Keyed by rule ID.
    public var counts: [String: CountFact]
    /// Keyed by `RuleCondition.id` or `RuleEvaluator.requirementKey(ruleID)`.
    public var answers: [String: Bool]

    public init(identity: SpeciesIdentity, place: CatchPlace, caughtAt: Date, asOf: Date, length: LengthReading? = nil, weight: WeightReading? = nil, counts: [String: CountFact] = [:], answers: [String: Bool] = [:]) {
        self.identity = identity; self.place = place; self.caughtAt = caughtAt; self.asOf = asOf
        self.length = length; self.weight = weight; self.counts = counts; self.answers = answers
    }
}

public enum ConstraintOutcome: String, Hashable, Codable, Sendable { case pass, fail, unknown, notApplicable }

public struct ConstraintResult: Hashable, Sendable, Identifiable {
    public var id: String
    public var type: RuleType
    public var outcome: ConstraintOutcome
    /// The rule in its original legal units.
    public var requirement: String
    public var explanation: String
    /// The rule comes from a source that is not reviewed or not current. Shown for reference only.
    public var referenceOnly: Bool
    public var sourceID: String
    public var locator: String?
    public var originalText: String?
}

public enum MissingInput: Hashable, Sendable, Identifiable {
    case species
    case place
    case length(LengthMethod)
    case weight
    case count(ruleID: String, label: String)
    case answer(key: String, question: String)

    public var id: String {
        switch self {
        case .species: return "species"
        case .place: return "place"
        case .length(let m): return "length:\(m.rawValue)"
        case .weight: return "weight"
        case .count(let r, _): return "count:\(r)"
        case .answer(let k, _): return k
        }
    }
}

public enum Verdict: String, Hashable, Codable, Sendable {
    case doesNotMeet, meetsChecked, cannotVerify

    public var title: String {
        switch self {
        case .doesNotMeet: return "Does not meet verified requirement"
        case .meetsChecked: return "Meets checked requirements"
        case .cannotVerify: return "Cannot verify"
        }
    }
}

public struct Evaluation: Hashable, Sendable {
    public var verdict: Verdict
    public var evaluatedAt: Date
    public var constraints: [ConstraintResult]
    public var missingInputs: [MissingInput]
    /// Plain-language reasons the check could not be completed.
    public var reasons: [String]
    public var sources: [Source]
    public var rulePackVersion: String?
    public var coverageStatus: CoverageStatus
}
