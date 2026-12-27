import Foundation

public struct PackProblem: Hashable, Sendable, CustomStringConvertible {
    public enum Severity: String, Sendable { case error, warning }
    public var severity: Severity
    public var path: String
    public var message: String
    public var description: String { "\(severity.rawValue): \(path): \(message)" }
}

/// Structural checks a pack must pass before the app will use it. An error rejects the whole pack.
public struct RulePackValidator: Sendable {
    public static let supportedSchema = 1
    public init() {}

    public func validate(_ pack: RulePack, knownTaxa: Set<TaxonID>? = nil) -> [PackProblem] {
        var out: [PackProblem] = []
        func error(_ path: String, _ m: String) { out.append(.init(severity: .error, path: path, message: m)) }
        func warn(_ path: String, _ m: String) { out.append(.init(severity: .warning, path: path, message: m)) }

        if pack.schemaVersion != Self.supportedSchema { error("schemaVersion", "unsupported schema \(pack.schemaVersion)") }
        if pack.version.isEmpty { error("version", "missing") }

        func unique(_ ids: [String], _ path: String) {
            for (id, n) in Dictionary(grouping: ids, by: { $0 }).mapValues(\.count) where n > 1 { error("\(path)/\(id)", "duplicate id") }
        }
        let rules = pack.ruleSets.flatMap(\.rules)
        unique(pack.jurisdictions.map(\.id), "jurisdictions")
        unique(pack.waterbodies.map(\.id), "waterbodies")
        unique(pack.taxonGroups.map(\.id), "taxonGroups")
        unique(pack.sources.map(\.id), "sources")
        unique(pack.ruleSets.map(\.id), "ruleSets")
        unique(rules.map(\.id), "rules")
        unique(pack.coverage.map(\.id), "coverage")
        unique(pack.notices.map(\.id), "notices")

        let jurisdictions = Set(pack.jurisdictions.map(\.id))
        let waters = Set(pack.waterbodies.map(\.id))
        let groups = Set(pack.taxonGroups.map(\.id))
        let sources = Set(pack.sources.map(\.id))
        let ruleIDs = Set(rules.map(\.id))

        func checkSource(_ id: String, _ path: String) { if !sources.contains(id) { error(path, "unknown source \(id)") } }
        func checkJurisdiction(_ id: String, _ path: String) { if !jurisdictions.contains(id) { error(path, "unknown jurisdiction \(id)") } }
        func checkWater(_ s: WaterScope, _ path: String) {
            for id in s.waterbodyIDs + s.excludedWaterbodyIDs where !waters.contains(id) { error(path, "unknown waterbody \(id)") }
        }
        func checkTaxa(_ s: TaxonScope, _ path: String) {
            for id in s.groupIDs where !groups.contains(id) { error(path, "unknown taxon group \(id)") }
            if let known = knownTaxa { for id in s.taxonIDs where !known.contains(id) { warn(path, "taxon \(id) has no species record") } }
        }
        func checkDates(_ a: CalendarDate?, _ b: CalendarDate?, _ path: String) {
            if let a, let b, a > b { error(path, "effective range runs backwards") }
        }

        for j in pack.jurisdictions {
            if TimeZone(identifier: j.timeZone) == nil { error("jurisdictions/\(j.id)", "unknown time zone \(j.timeZone)") }
            for p in j.parentIDs { checkJurisdiction(p, "jurisdictions/\(j.id)") }
        }
        for w in pack.waterbodies {
            if w.jurisdictionIDs.isEmpty { error("waterbodies/\(w.id)", "no jurisdiction") }
            for j in w.jurisdictionIDs { checkJurisdiction(j, "waterbodies/\(w.id)") }
            if w.waterClasses.isEmpty { warn("waterbodies/\(w.id)", "no water class") }
            if let b = w.bounds, b.minLat > b.maxLat || b.minLon > b.maxLon { error("waterbodies/\(w.id)", "bounds run backwards") }
        }
        for g in pack.taxonGroups {
            if g.taxonIDs.isEmpty { error("taxonGroups/\(g.id)", "empty group") }
            if let s = g.sourceID { checkSource(s, "taxonGroups/\(g.id)") }
            if let known = knownTaxa { for id in g.taxonIDs where !known.contains(id) { warn("taxonGroups/\(g.id)", "taxon \(id) has no species record") } }
        }
        for s in pack.sources {
            let path = "sources/\(s.id)"
            guard let url = URL(string: s.officialURL), url.scheme == "https", url.host != nil else {
                error(path, "officialURL must be an https address"); continue
            }
            checkDates(s.effectiveStart, s.effectiveEnd, path)
            if s.reviewStatus == .humanReviewed && (s.lastReviewedAt == nil || (s.reviewer ?? "").isEmpty) {
                error(path, "marked humanReviewed without a reviewer and review date")
            }
            if s.reviewStatus == .humanReviewed && s.refreshBy == nil { error(path, "reviewed source has no refreshBy date") }
        }
        for set in pack.ruleSets {
            let path = "ruleSets/\(set.id)"
            checkJurisdiction(set.jurisdictionID, path)
            for s in set.sourceIDs { checkSource(s, path) }
            checkDates(set.effectiveStart, set.effectiveEnd, path)
            if set.status == .published && (set.effectiveStart == nil || set.effectiveEnd == nil) {
                error(path, "a published rule set needs an effective start and end")
            }
            for r in set.rules {
                check(r)
                if case .season(let open, let closed) = r.value, let a = set.effectiveStart, let b = set.effectiveEnd {
                    // Last year's dates left in a new rule set would read as "never open" or "never closed".
                    let fixed = (open + closed).compactMap { p -> (CalendarDate, CalendarDate)? in if case .fixed(let x) = p.start, case .fixed(let y) = p.end { (x, y) } else { nil } }
                    if !fixed.isEmpty && fixed.count == (open + closed).count && !fixed.contains(where: { $0.0 <= b && $0.1 >= a }) { error("rules/\(r.id)", "season dates lie outside the rule set's period") }
                }
            }
        }
        func check(_ r: Rule) {
            let path = "rules/\(r.id)"
            checkSource(r.sourceID, path)
            checkTaxa(r.taxa, path)
            checkWater(r.waterScope, path)
            checkDates(r.effectiveStart, r.effectiveEnd, path)
            for o in r.overrides {
                if !ruleIDs.contains(o) { error(path, "overrides unknown rule \(o)") }
                if o == r.id { error(path, "overrides itself") }
            }
            if !r.overrides.isEmpty && (r.overrideBasis ?? "").isEmpty { error(path, "overrides another rule without an overrideBasis") }
            for c in r.conditions where c.question.isEmpty { error(path, "condition has no question") }
            switch r.value {
            case .retentionProhibited: break
            case .season(let open, let closed):
                if open.isEmpty == closed.isEmpty { error(path, "a season needs either open or closed periods, not both or neither") }
                for p in open + closed where p.contains(CalendarDate(year: 2026, month: 1, day: 1)!) == nil {
                    error(path, "season period mixes yearly and fixed days or runs backwards")
                }
            case .length(_, _, let permitted), .weight(_, let permitted):
                if permitted.isEmpty { error(path, "no permitted range; use retentionProhibited if none may be kept") }
                for p in permitted { for m in p.problems { error(path, m) } }
            case .count(let max, _, _, let size):
                if max < 0 { error(path, "negative limit") }
                for m in size?.range.problems ?? [] { error(path, "sizeRange: \(m)") }
            case .requirement(_, let q): if q.isEmpty { error(path, "requirement has no question") }
            case .unparsed(let s): if s.isEmpty { error(path, "unparsed rule has no summary") }
            }
        }
        // One answer is shared by every condition with the same ID, so the question must be the same.
        for (id, list) in Dictionary(grouping: rules.flatMap(\.conditions), by: \.id) where Set(list.map(\.question)).count > 1 { error("conditions/\(id)", "asks different questions under one id") }
        // Override cycles would make both rules disappear.
        let graph = Dictionary(rules.map { ($0.id, $0.overrides) }, uniquingKeysWith: { a, _ in a })
        for start in graph.keys.sorted() {
            var stack = graph[start] ?? []
            var seen = Set<String>()
            while let next = stack.popLast() {
                if next == start { error("rules/\(start)", "override cycle"); break }
                if seen.insert(next).inserted { stack += graph[next] ?? [] }
            }
        }
        for c in pack.coverage {
            let path = "coverage/\(c.id)"
            checkJurisdiction(c.jurisdictionID, path)
            checkTaxa(c.taxa, path)
            checkWater(c.waterScope, path)
            checkDates(c.effectiveStart, c.effectiveEnd, path)
            for s in c.sourceIDs { checkSource(s, path) }
            if c.status == .verified {
                if !c.isComplete { error(path, "marked verified but has gaps or missing rule types") }
                // "Every fish, verified" would affirm species nobody looked at.
                if c.taxa.isEveryFish { error(path, "marked verified for every fish; name the species") }
                if c.sourceIDs.isEmpty { error(path, "marked verified without a source") }
                if c.effectiveStart == nil || c.effectiveEnd == nil { error(path, "marked verified without an effective range") }
                for s in c.sourceIDs where pack.source(s)?.reviewStatus != .humanReviewed {
                    error(path, "marked verified but source \(s) has no human review")
                }
            }
        }
        for n in pack.notices {
            let path = "notices/\(n.id)"
            checkJurisdiction(n.jurisdictionID, path)
            checkSource(n.sourceID, path)
            checkTaxa(n.taxa, path)
            checkWater(n.waterScope, path)
            checkDates(n.effectiveStart, n.effectiveEnd, path)
        }
        if let c = pack.closureCheck {
            for s in c.sourceIDs { checkSource(s, "closureCheck") }
            if c.freshForDays < 0 { error("closureCheck", "negative freshness") }
            if c.sourceIDs.isEmpty { error("closureCheck", "names no source") }
        }
        return out.sorted { ($0.severity == .error ? 0 : 1, $0.path, $0.message) < ($1.severity == .error ? 0 : 1, $1.path, $1.message) }
    }
}
