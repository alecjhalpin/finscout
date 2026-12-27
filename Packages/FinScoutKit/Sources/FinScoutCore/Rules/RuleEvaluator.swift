import Foundation

/// Decides whether keeping one fish would satisfy the reviewed rules. Pure and deterministic: everything it uses is an argument.
///
/// Safety properties, each covered by tests:
/// - "Meets" needs complete, reviewed, current coverage and every applicable constraint known and satisfied.
/// - A constraint can fail only on a reviewed, current rule that certainly applies.
/// - Anything missing, ambiguous, conflicting, stale or synthetic ends in "Cannot verify".
public struct RuleEvaluator: Sendable {
    public enum Environment: Sendable {
        case production
        /// Lets synthetic packs reach a verdict. For tests only; the app always passes `.production`.
        case testing
    }

    public let environment: Environment
    public init(environment: Environment) { self.environment = environment }

    public static func requirementKey(_ ruleID: String) -> String { "requirement:\(ruleID)" }

    enum Match { case yes, no, unknown }

    public func evaluate(_ request: EvaluationRequest, pack: RulePack?) -> Evaluation {
        guard let pack else {
            return cannotVerify(request, reason: "FinScout has no rule data for this place.", coverage: .directoryOnly)
        }
        if pack.dataClass == .synthetic && environment == .production {
            return cannotVerify(request, reason: "This is demonstration data. It is not a real regulation.", coverage: .directoryOnly)
        }
        if RulePackValidator().validate(pack).contains(where: { $0.severity == .error }) {
            return cannotVerify(request, reason: "The rule data failed its integrity checks and was not used.", coverage: .suspended)
        }

        var reasons: [String] = []
        var missing: [MissingInput] = []
        // While any of these is open, no single rule can be said to apply for certain.
        var scopeIsCertain = true

        // Species
        let taxon: TaxonID
        switch request.identity {
        case .confirmed(let t): taxon = t
        case .ambiguous:
            return cannotVerify(request, reason: "The species is not settled. Look-alikes can have different rules.", missing: [.species], pack: pack, coverage: coverageForPlace(request.place, pack))
        case .unknown:
            return cannotVerify(request, reason: "Confirm the species first.", missing: [.species], pack: pack, coverage: coverageForPlace(request.place, pack))
        }

        // Place
        guard let jurisdictionID = request.place.jurisdictionID else {
            return cannotVerify(request, reason: "Choose where the fish was caught.", missing: [.place], pack: pack, coverage: .directoryOnly)
        }
        guard let jurisdiction = pack.jurisdiction(jurisdictionID), let zone = TimeZone(identifier: jurisdiction.timeZone) else {
            return cannotVerify(request, reason: PlaceAmbiguity.unsupportedJurisdiction.message, pack: pack, coverage: .directoryOnly)
        }
        var ambiguities = request.place.ambiguities
        if !request.place.confirmedByUser { ambiguities.insert(.notConfirmed) }
        let waterbody = request.place.waterbodyID.flatMap(pack.waterbody)
        if let waterbody {
            if waterbody.coManaged || waterbody.jurisdictionIDs.count > 1 { ambiguities.insert(.coManaged) }
            if !waterbody.jurisdictionIDs.contains(jurisdictionID) { ambiguities.insert(.conflictsWithFix) }
            if waterbody.kind == .offshore { ambiguities.insert(.offshore) }
            if let chosen = request.place.waterClass, !waterbody.waterClasses.isEmpty, !waterbody.waterClasses.contains(chosen) {
                ambiguities.insert(.conflictsWithFix)
            }
        } else if request.place.waterbodyID != nil {
            ambiguities.insert(.notConfirmed)
        } else {
            // A statewide limit can still fail a fish, but without the water a special rule could always be missed.
            reasons.append("Choose the waterbody. Some waters have their own rules.")
            missing.append(.place)
        }
        if !ambiguities.isEmpty {
            scopeIsCertain = false
            missing.append(.place)
            reasons += ambiguities.map(\.message).sorted()
        }

        // Time
        let harvestDay = CalendarDate(request.caughtAt, in: zone)
        let today = CalendarDate(request.asOf, in: zone)
        if request.caughtAt > request.asOf.addingTimeInterval(300) {
            scopeIsCertain = false
            reasons.append("The catch time is in the future.")
        }

        // A higher authority's rules can stack on a state's. Consider the chosen jurisdiction and its ancestors.
        let jurisdictionIDs = lineage(of: jurisdictionID, in: pack)
        let context = Context(pack: pack, taxon: taxon, jurisdictionIDs: jurisdictionIDs, place: request.place, waterbody: waterbody, harvestDay: harvestDay, today: today, asOf: request.asOf)

        // Rule sets
        let sets = pack.ruleSets.filter { jurisdictionIDs.contains($0.jurisdictionID) }
        var candidates: [Candidate] = []
        var setReasons = Set<String>()
        for set in sets {
            let matching = set.rules.filter { pack.matches($0.taxa, taxon: taxon) }
            guard !matching.isEmpty else { continue }
            var setIsUsable = set.status == .published
            if set.status == .suspended { setReasons.insert("These rules are suspended while a change is reviewed.") }
            if set.status == .draft { setReasons.insert("These rules are waiting for review.") }
            if let a = set.effectiveStart, let b = set.effectiveEnd {
                if harvestDay < a || harvestDay > b {
                    setIsUsable = false
                    setReasons.insert("The catch date is outside the period these rules cover (\(a) to \(b)).")
                }
            } else {
                setIsUsable = false
                setReasons.insert("These rules do not state the period they cover.")
            }
            for s in set.sourceIDs {
                if let problem = sourceProblem(s, context) { setIsUsable = false; setReasons.insert(problem) }
            }
            for rule in matching {
                if let a = rule.effectiveStart, harvestDay < a { continue }
                if let b = rule.effectiveEnd, harvestDay > b { continue }
                let applies = applicability(of: rule, request: request, context: context)
                if applies.match == .no { continue }
                let problem = sourceProblem(rule.sourceID, context) ?? groupProblem(rule.taxa, context)
                if let problem { setReasons.insert(problem) }
                candidates.append(Candidate(rule: rule, applies: applies.match, why: applies.why, missing: applies.missing, trusted: setIsUsable && problem == nil))
            }
        }
        reasons += setReasons.sorted()

        // Stated precedence. Only a trusted, certainly applicable rule can set another aside.
        // A size-limited count that is not about this fish replaces nothing.
        var overriders: [(rule: Rule, isCertain: Bool)] = []
        for c in candidates where !c.rule.overrides.isEmpty {
            var certain = c.applies == .yes && c.trusted && scopeIsCertain
            if case .count(_, _, _, let size?) = c.rule.value {
                switch lengthTest(request.length, unit: size.unit, method: size.method, ranges: [size.range]) {
                case .outside: continue
                case .unknown: certain = false
                case .inside: break
                }
            }
            overriders.append((c.rule, certain))
        }
        // A rule that is itself replaced no longer replaces others. The validator rejects cycles, so this settles.
        var superseded: [String: String] = [:]
        for _ in 0...overriders.count {
            var next: [String: String] = [:]
            for o in overriders where o.isCertain && superseded[o.rule.id] == nil { for t in o.rule.overrides { next[t] = o.rule.id } }
            if next == superseded { break }
            superseded = next
        }
        var maybeSuperseded: [String: String] = [:]
        for o in overriders where !o.isCertain || superseded[o.rule.id] != nil { for t in o.rule.overrides { maybeSuperseded[t] = o.rule.id } }

        // Two rules of the same kind that disagree, with no stated precedence, cannot be settled here.
        var conflicted = Set<String>()
        let active = candidates.filter { superseded[$0.rule.id] == nil }
        for (i, a) in active.enumerated() {
            for b in active[(i + 1)...] where conflict(a.rule, b.rule, pack: pack) {
                conflicted.formUnion([a.rule.id, b.rule.id])
            }
        }
        if !conflicted.isEmpty { reasons.append("Official rules for this catch disagree and no precedence is stated.") }

        // An official change that is known but not yet reviewed makes the older rows unreliable in both directions.
        let notices = pack.notices.compactMap { n -> (Notice, Match)? in
            guard n.state != .lifted, n.kind != .advisory, jurisdictionIDs.contains(n.jurisdictionID), pack.matches(n.taxa, taxon: taxon) else { return nil }
            if let a = n.effectiveStart, harvestDay < a { return nil }
            if let b = n.effectiveEnd, harvestDay > b { return nil }
            let water = waterMatch(n.waterScope, context)
            return water == .no ? nil : (n, water)
        }
        let rulesAreChanging = notices.contains { $0.0.kind == .ruleChange }

        // Constraints
        var results: [ConstraintResult] = []
        for c in candidates.sorted(by: { ($0.rule.type.order, $0.rule.id) < ($1.rule.type.order, $1.rule.id) }) {
            var outcome: ConstraintOutcome
            var explanation: String
            if superseded[c.rule.id] != nil {
                outcome = .notApplicable
                explanation = "Replaced here by a more specific rule."
            } else if !c.trusted {
                outcome = .unknown
                explanation = "Shown for reference only. This rule has not been verified as current."
            } else if !scopeIsCertain {
                outcome = .unknown
                explanation = "Whether this applies depends on the open questions about the catch."
            } else if rulesAreChanging {
                outcome = .unknown
                explanation = "An official notice says the rules changed. FinScout has not reviewed the change yet."
            } else if conflicted.contains(c.rule.id) {
                outcome = .unknown
                explanation = "Another official rule disagrees and no precedence is stated."
            } else if maybeSuperseded[c.rule.id] != nil {
                outcome = .unknown
                explanation = "Another rule may replace this one here."
            } else {
                let r = test(c.rule, request: request, context: context)
                outcome = r.outcome
                explanation = r.explanation
                if c.applies == .unknown && outcome != .notApplicable {
                    outcome = .unknown
                    explanation = c.why ?? "FinScout cannot tell whether this rule applies."
                    missing += c.missing
                    // A size-limited count that does not involve this fish stays irrelevant, so its inputs are not requested.
                } else {
                    missing += r.missing
                }
            }
            results.append(ConstraintResult(id: c.rule.id, type: c.rule.type, outcome: outcome, requirement: describe(c.rule), explanation: explanation, referenceOnly: !c.trusted, sourceID: c.rule.sourceID, locator: c.rule.locator, originalText: c.rule.originalText))
        }

        // Closure freshness. The check must have covered every authority over this water, using reviewed sources.
        var closuresAreFresh = false
        if let check = pack.closureCheck {
            let age = request.asOf.timeIntervalSince(check.checkedAt)
            let used = check.sourceIDs.compactMap(pack.source).filter { $0.jurisdictionID.map(jurisdictionIDs.contains) ?? true }
            let covered = used.contains { $0.jurisdictionID == nil } || jurisdictionIDs.allSatisfy { j in used.contains { $0.jurisdictionID == j } }
            if age < -300 {
                reasons.append("The device clock is earlier than the last closure check, so freshness cannot be judged.")
            } else if age > Double(check.freshForDays) * 86_400 {
                reasons.append("Emergency closures were last checked on \(CalendarDate(check.checkedAt, in: zone)). That is too long ago to rely on.")
            } else if !covered || used.contains(where: { sourceProblem($0.id, context) != nil }) {
                reasons.append("Emergency closures here have not been checked against a reviewed source.")
            } else {
                closuresAreFresh = true
            }
        } else {
            reasons.append("Emergency closures have not been checked.")
        }

        // Closures and other notices
        var noticeBlocks = false
        for (n, water) in notices {
            let trusted = sourceProblem(n.sourceID, context) == nil
            // Without an end date, only a recent check shows that the closure still stands.
            let certain = trusted && water == .yes && scopeIsCertain && n.state == .active && (closuresAreFresh || n.effectiveEnd != nil)
            if n.kind == .closure && certain {
                results.insert(ConstraintResult(id: n.id, type: .season, outcome: .fail, requirement: n.title, explanation: "An official closure covers this catch.", referenceOnly: false, sourceID: n.sourceID, locator: nil, originalText: nil), at: 0)
            } else {
                noticeBlocks = true
                reasons.append("An official notice may affect this catch: \(n.title)")
            }
        }

        // Coverage. Every entry that touches this catch must be complete; one good entry does not hide a bad one.
        let touching = pack.coverage.filter { c in
            jurisdictionIDs.contains(c.jurisdictionID) && pack.matches(c.taxa, taxon: taxon) && waterMatch(c.waterScope, context) != .no
        }
        let coverageIsComplete = !touching.isEmpty
            && jurisdictionIDs.allSatisfy { j in touching.contains { $0.jurisdictionID == j } }
            && touching.allSatisfy { c in
                guard c.isComplete, waterMatch(c.waterScope, context) == .yes, let a = c.effectiveStart, let b = c.effectiveEnd else { return false }
                return a <= harvestDay && harvestDay <= b && c.sourceIDs.allSatisfy { sourceProblem($0, context) == nil }
            }
        let coverage = displayStatus(touching, complete: coverageIsComplete, context: context)
        if !coverageIsComplete {
            reasons.append(touching.isEmpty ? "FinScout has not covered this species here." : "FinScout's coverage of this species here is not complete.")
            for gap in Set(touching.flatMap(\.gaps)).sorted() { reasons.append(gap) }
        }

        // An authority outside the chosen one, such as a refuge, may have its own rules for this very water.
        if let id = waterbody?.id {
            let others = pack.ruleSets.filter { !jurisdictionIDs.contains($0.jurisdictionID) }.contains { $0.rules.contains { $0.waterScope.waterbodyIDs.contains(id) && pack.matches($0.taxa, taxon: taxon) } }
                || pack.notices.contains { !jurisdictionIDs.contains($0.jurisdictionID) && $0.state != .lifted && $0.kind != .advisory && $0.waterScope.waterbodyIDs.contains(id) && pack.matches($0.taxa, taxon: taxon) }
            if others { reasons.append("Another authority also has rules or closures for this water.") }
        }

        // Verdict
        let hasFailure = results.contains { $0.outcome == .fail }
        let applicable = results.filter { $0.outcome != .notApplicable }
        let verdict: Verdict
        if hasFailure && scopeIsCertain {
            verdict = .doesNotMeet
        } else if scopeIsCertain && coverageIsComplete && closuresAreFresh && !noticeBlocks && reasons.isEmpty
                    && !applicable.isEmpty && applicable.allSatisfy({ $0.outcome == .pass && !$0.referenceOnly }) {
            verdict = .meetsChecked
        } else {
            verdict = .cannotVerify
            if reasons.isEmpty {
                reasons.append(applicable.isEmpty ? "No reviewed rule row covers this catch, so there is nothing to check." : "Some requirements still need an answer.")
            }
        }

        var seen = Set<MissingInput>()
        let used = Set(results.map(\.sourceID) + touching.flatMap(\.sourceIDs))
        return Evaluation(verdict: verdict, evaluatedAt: request.asOf, constraints: results,
                          missingInputs: missing.filter { seen.insert($0).inserted },
                          reasons: reasons, sources: pack.sources.filter { used.contains($0.id) },
                          rulePackVersion: pack.version, coverageStatus: coverage)
    }

    // MARK: - Pieces

    private struct Context {
        var pack: RulePack
        var taxon: TaxonID
        var jurisdictionIDs: Set<String>
        var place: CatchPlace
        var waterbody: Waterbody?
        var harvestDay: CalendarDate
        var today: CalendarDate
        var asOf: Date
    }

    private struct Candidate {
        var rule: Rule
        var applies: Match
        var why: String?
        var missing: [MissingInput]
        var trusted: Bool
    }

    private struct TestResult {
        var outcome: ConstraintOutcome
        var explanation: String
        var missing: [MissingInput] = []
    }

    private func cannotVerify(_ r: EvaluationRequest, reason: String, missing: [MissingInput] = [], pack: RulePack? = nil, coverage: CoverageStatus) -> Evaluation {
        Evaluation(verdict: .cannotVerify, evaluatedAt: r.asOf, constraints: [], missingInputs: missing, reasons: [reason], sources: [], rulePackVersion: pack?.version, coverageStatus: coverage)
    }

    private func coverageForPlace(_ place: CatchPlace, _ pack: RulePack) -> CoverageStatus {
        let statuses = pack.coverage.filter { $0.jurisdictionID == place.jurisdictionID }.map(\.status)
        return statuses.isEmpty ? .directoryOnly : (Set(statuses).count == 1 && statuses[0] != .verified ? statuses[0] : .partial)
    }

    private func lineage(of id: String, in pack: RulePack) -> Set<String> {
        var out: Set<String> = [id]
        var queue = pack.jurisdiction(id)?.parentIDs ?? []
        while let next = queue.popLast() {
            if out.insert(next).inserted { queue += pack.jurisdiction(next)?.parentIDs ?? [] }
        }
        return out
    }

    /// nil when the source is reviewed and current.
    private func sourceProblem(_ id: String, _ c: Context) -> String? {
        guard let s = c.pack.source(id) else { return "A rule has no source." }
        switch s.reviewStatus {
        case .humanReviewed: break
        case .rejected: return "A source for these rules was rejected in review."
        case .unreviewed, .pendingReview: return "These rules have not been reviewed by a person against the official source."
        }
        guard let reviewed = s.lastReviewedAt, let refresh = s.refreshBy else { return "A source has no review or refresh date." }
        if reviewed > c.asOf.addingTimeInterval(300) { return "The device clock is earlier than the last rule review, so freshness cannot be judged." }
        if c.today > refresh { return "The rules were due for a fresh check by \(refresh)." }
        if let a = s.effectiveStart, c.harvestDay < a { return "The official source does not cover the catch date." }
        if let b = s.effectiveEnd, c.harvestDay > b { return "The official source does not cover the catch date." }
        return nil
    }

    /// Which species a group holds is a claim of its own, and needs a reviewed source too.
    private func groupProblem(_ scope: TaxonScope, _ c: Context) -> String? {
        guard !scope.isEveryFish, !scope.taxonIDs.contains(c.taxon) else { return nil }
        for g in c.pack.taxonGroups where scope.groupIDs.contains(g.id) && g.taxonIDs.contains(c.taxon) {
            guard let s = g.sourceID else { return "A species group has no source." }
            if let p = sourceProblem(s, c) { return p }
        }
        return nil
    }

    private func waterMatch(_ scope: WaterScope, _ c: Context) -> Match {
        var result: Match = .yes
        if !scope.waterClasses.isEmpty {
            if let chosen = c.place.waterClass {
                if !scope.waterClasses.contains(chosen) {
                    // Tidal water can fall under saltwater rules, and the other way round. Agencies draw that line differently.
                    let marine: Set<WaterClass> = [.saltwater, .tidal]
                    guard marine.contains(chosen), !marine.isDisjoint(with: scope.waterClasses) else { return .no }
                    result = .unknown
                }
            } else if let classes = c.waterbody?.waterClasses, !classes.isEmpty {
                let overlap = Set(classes).intersection(scope.waterClasses)
                if overlap.isEmpty { return .no }
                if overlap.count < classes.count { result = .unknown }
            } else {
                result = .unknown
            }
        }
        if let id = c.waterbody?.id {
            if scope.excludedWaterbodyIDs.contains(id) { return .no }
            if !scope.waterbodyIDs.isEmpty && !scope.waterbodyIDs.contains(id) { return .no }
        } else if !scope.waterbodyIDs.isEmpty || !scope.excludedWaterbodyIDs.isEmpty {
            result = .unknown
        }
        if let area = scope.areaDescription, !area.isEmpty { result = .unknown }
        return result
    }

    private func applicability(of rule: Rule, request: EvaluationRequest, context: Context) -> (match: Match, why: String?, missing: [MissingInput]) {
        let water = waterMatch(rule.waterScope, context)
        if water == .no { return (.no, nil, []) }
        var missing: [MissingInput] = []
        var why: String?
        var match = water
        if water == .unknown {
            if let area = rule.waterScope.areaDescription, !area.isEmpty {
                why = "This rule covers a described area: \(area). FinScout cannot place the catch inside or outside it."
            } else {
                why = "This rule depends on the waterbody. Choose it to check."
                missing.append(.place)
            }
        }
        for c in rule.conditions {
            switch request.answers[c.id] {
            case .some(false): return (.no, nil, [])
            case .some(true): continue
            case .none:
                match = .unknown
                if why == nil { why = "This rule depends on an answer: \(c.question)" }
                missing.append(.answer(key: c.id, question: c.question))
            }
        }
        return (match, why, missing)
    }

    private func conflict(_ a: Rule, _ b: Rule, pack: RulePack) -> Bool {
        // A ban for all waters beside a limit for this water: the limit suggests an exception that nobody has stated.
        func exception(_ ban: Rule, _ limit: Rule) -> Bool {
            guard case .retentionProhibited = ban.value, case .count(let max, _, _, _) = limit.value, max > 0 else { return false }
            return ban.waterScope.waterbodyIDs.isEmpty && !limit.waterScope.waterbodyIDs.isEmpty && !limit.taxa.isEveryFish
        }
        if exception(a, b) || exception(b, a) { return true }
        guard a.type == b.type else { return false }
        switch (a.value, b.value) {
        case (.season, .season), (.length, .length), (.weight, .weight):
            return a.value != b.value
        case (.count(let max1, let period1, let per1, let size1), .count(let max2, let period2, let per2, let size2)):
            // Limits on different species groups or periods add up; they do not conflict.
            return period1 == period2 && per1 == per2 && size1 == size2 && max1 != max2 && a.taxa.isEveryFish == b.taxa.isEveryFish && pack.taxa(in: a.taxa) == pack.taxa(in: b.taxa)
        default:
            return false
        }
    }

    private func test(_ rule: Rule, request: EvaluationRequest, context: Context) -> TestResult {
        switch rule.value {
        case .retentionProhibited(let reason):
            return .init(outcome: .fail, explanation: reason ?? "This species may not be kept here.")

        case .season(let open, let closed):
            let periods = open.isEmpty ? closed : open
            let hits = periods.map { $0.contains(context.harvestDay) }
            if hits.contains(nil) { return .init(outcome: .unknown, explanation: "The season dates could not be read.") }
            let inside = hits.contains(true)
            let ok = open.isEmpty ? !inside : inside
            return .init(outcome: ok ? .pass : .fail, explanation: ok ? "Keeping is allowed on \(context.harvestDay)." : "Keeping is not allowed on \(context.harvestDay).")

        case .length(let unit, let method, let permitted):
            switch lengthTest(request.length, unit: unit, method: method, ranges: permitted) {
            case .inside: return .init(outcome: .pass, explanation: "Your measurement is within the permitted size.")
            case .outside: return .init(outcome: .fail, explanation: "Your measurement is outside the permitted size.")
            case .unknown(let why, let missing): return .init(outcome: .unknown, explanation: why, missing: missing)
            }

        case .weight(let unit, let permitted):
            guard let w = request.weight else {
                return .init(outcome: .unknown, explanation: "Enter a weight from a scale.", missing: [.weight])
            }
            guard w.source == .physical else {
                return .init(outcome: .unknown, explanation: "An estimated weight cannot be used. Weigh the fish on a scale.", missing: [.weight])
            }
            guard w.value.value > 0, w.uncertaintyGrams >= 0 else {
                return .init(outcome: .unknown, explanation: "The weight is not valid.", missing: [.weight])
            }
            switch permitted.contains(w.grams, plusMinus: w.uncertaintyGrams, factor: unit.grams) {
            case .some(true): return .init(outcome: .pass, explanation: "Your weight is within the permitted range.")
            case .some(false): return .init(outcome: .fail, explanation: "Your weight is outside the permitted range.")
            case .none: return .init(outcome: .unknown, explanation: "The reading is too close to the limit for its stated accuracy.", missing: [.weight])
            }

        case .count(let max, let period, _, let size):
            if max == 0 && size == nil { return .init(outcome: .fail, explanation: "The limit is zero.") }
            if let size {
                switch lengthTest(request.length, unit: size.unit, method: size.method, ranges: [size.range]) {
                case .outside: return .init(outcome: .notApplicable, explanation: "This limit only counts fish of another size.")
                case .unknown(let why, let missing): return .init(outcome: .unknown, explanation: why, missing: missing)
                case .inside: break
                }
            }
            let ask = MissingInput.count(ruleID: rule.id, label: countLabel(rule, pack: context.pack))
            guard let fact = request.counts[rule.id], fact.alreadyKept >= 0 else {
                if max == 0 { return .init(outcome: .fail, explanation: "The limit is zero.") }
                return .init(outcome: .unknown, explanation: "Enter how many are already kept.", missing: [ask])
            }
            // Even an incomplete count is a lower bound, so it can prove that a limit is exceeded.
            if fact.alreadyKept >= max {
                return .init(outcome: .fail, explanation: "\(fact.alreadyKept) already kept. One more would exceed the \(period.title.lowercased()) limit of \(max).")
            }
            guard fact.isComplete else {
                return .init(outcome: .unknown, explanation: "Confirm that \(fact.alreadyKept) is everything already kept.", missing: [ask])
            }
            return .init(outcome: .pass, explanation: "This would be number \(fact.alreadyKept + 1) of \(max).")

        case .requirement(_, let question):
            let key = Self.requirementKey(rule.id)
            switch request.answers[key] {
            case .some(true): return .init(outcome: .pass, explanation: "You confirmed this.")
            case .some(false): return .init(outcome: .fail, explanation: "You answered no.")
            case .none: return .init(outcome: .unknown, explanation: "Needs your answer.", missing: [.answer(key: key, question: question)])
            }

        case .unparsed:
            return .init(outcome: .unknown, explanation: "FinScout cannot check this rule. Read it at the official source.")
        }
    }

    private enum LengthOutcome { case inside, outside, unknown(String, [MissingInput]) }

    private func lengthTest(_ reading: LengthReading?, unit: LengthUnit, method: LengthMethod, ranges: [SizeRange]) -> LengthOutcome {
        guard method != .unspecified else {
            return .unknown("The official source does not say how to measure, so a reading cannot be compared.", [])
        }
        guard let reading else { return .unknown("Enter a measurement (\(method.title.lowercased())).", [.length(method)]) }
        guard reading.source == .physical else {
            return .unknown("A camera estimate cannot be used. Measure with a ruler or board.", [.length(method)])
        }
        guard reading.method == method else {
            return .unknown("The rule uses \(method.title.lowercased()). Your reading is \(reading.method.title.lowercased()).", [.length(method)])
        }
        guard reading.value.value > 0, reading.uncertaintyMillimeters >= 0 else { return .unknown("The measurement is not valid.", [.length(method)]) }
        switch ranges.contains(reading.millimeters, plusMinus: reading.uncertaintyMillimeters, factor: unit.millimeters) {
        case .some(true): return .inside
        case .some(false): return .outside
        case .none: return .unknown("The reading is too close to the limit for its stated accuracy. Measure again.", [.length(method)])
        }
    }

    private func displayStatus(_ touching: [Coverage], complete: Bool, context: Context) -> CoverageStatus {
        if complete { return .verified }
        if touching.isEmpty { return .directoryOnly }
        for s in [CoverageStatus.suspended, .stale, .pendingReview, .partial, .directoryOnly] where touching.contains(where: { $0.status == s }) { return s }
        // Marked verified in the pack, but the dates or sources no longer hold up.
        return touching.contains { c in c.sourceIDs.contains { sourceProblem($0, context) != nil } } ? .stale : .partial
    }

    // MARK: - Wording

    public func countLabel(_ rule: Rule, pack: RulePack) -> String {
        guard case .count(_, let period, let per, _) = rule.value else { return "" }
        let who = per == .person ? "by you" : (per == .vessel ? "on the vessel" : "by your party")
        let when = period == .daily ? "today" : (period == .possession ? "in possession" : "this trip")
        return "Already kept \(who) \(when)"
    }

    public func describe(_ rule: Rule) -> String {
        switch rule.value {
        case .retentionProhibited: return "May not be kept"
        case .season(let open, let closed):
            let text = (open.isEmpty ? closed : open).map { "\(Self.day($0.start)) to \(Self.day($0.end))" }.joined(separator: ", ")
            return (open.isEmpty ? "May not be kept " : "May be kept ") + text
        case .length(let unit, let method, let ranges):
            return ranges.map { Self.range($0, unit.rawValue) }.joined(separator: ", or ") + " (\(method.title.lowercased()))"
        case .weight(let unit, let ranges):
            return ranges.map { Self.range($0, unit.rawValue) }.joined(separator: ", or ")
        case .count(let max, let period, let per, let size):
            let base = "\(max) \(period == .daily ? "per day" : period == .possession ? "in possession" : "per trip"), per \(per.rawValue)"
            return size.map { base + ", for fish " + Self.range($0.range, $0.unit.rawValue).lowercasedFirst } ?? base
        case .requirement(_, let q): return q
        case .unparsed(let s): return s
        }
    }

    static func day(_ d: SeasonDay) -> String {
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        switch d {
        case .yearly(let m, let day): return "\(months[m - 1]) \(day)"
        case .fixed(let c): return "\(months[c.month - 1]) \(c.day), \(c.year)"
        }
    }

    static func range(_ r: SizeRange, _ unit: String) -> String {
        let low = r.min.map { (r.minInclusive ?? false) ? "\($0) \(unit) or more" : "Over \($0) \(unit)" }
        let high = r.max.map { (r.maxInclusive ?? false) ? "\($0) \(unit) or less" : "Under \($0) \(unit)" }
        switch (low, high) {
        case (let l?, let h?): return "\(l) and \(h.lowercasedFirst)"
        case (let l?, nil): return l
        case (nil, let h?): return h
        default: return "Any size"
        }
    }
}

extension RuleType {
    var order: Int { RuleType.allCases.firstIndex(of: self) ?? 0 }
}

extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
