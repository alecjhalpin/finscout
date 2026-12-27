import Foundation

/// Proposes how many fish a count rule already covers, from what the angler recorded.
/// The proposal is never marked complete: only the angler knows about fish the app was not told of.
public enum BagCounter {
    public struct Proposal: Hashable, Sendable {
        public var count: Int
        /// Kept fish that might count but lack the detail to tell, such as one without a measured length.
        public var undecided: Int
    }

    public static func proposal(for rule: Rule, pack: RulePack, journal: Journal, catchID: UUID?, caughtAt: Date, tripID: UUID?, jurisdictionID: String) -> Proposal? {
        guard case .count(_, let period, _, let size) = rule.value,
              let zone = pack.jurisdiction(jurisdictionID).flatMap({ TimeZone(identifier: $0.timeZone) }) else { return nil }
        let taxa = pack.taxa(in: rule.taxa)
        let day = CalendarDate(caughtAt, in: zone)
        var count = 0
        var undecided = 0
        for c in journal.catches where c.id != catchID && c.disposition == .kept && c.caughtAt <= caughtAt {
            switch period {
            case .daily: guard CalendarDate(c.caughtAt, in: zone) == day else { continue }
            case .trip: guard let tripID, c.tripID == tripID else { continue }
            // FinScout does not know which earlier fish have been eaten or given away. Same-day fish are the safe minimum.
            case .possession: guard CalendarDate(c.caughtAt, in: zone) == day else { continue }
            }
            if let j = c.place.jurisdictionID, j != jurisdictionID, period != .possession { continue }
            let water = c.place.waterbodyID.flatMap(pack.waterbody)
            var unsure = false
            if !rule.waterScope.waterbodyIDs.isEmpty || !rule.waterScope.excludedWaterbodyIDs.isEmpty {
                if let id = c.place.waterbodyID {
                    if rule.waterScope.excludedWaterbodyIDs.contains(id) || (!rule.waterScope.waterbodyIDs.isEmpty && !rule.waterScope.waterbodyIDs.contains(id)) { continue }
                } else { unsure = true }
            }
            if !rule.waterScope.waterClasses.isEmpty {
                let classes = c.place.waterClass.map { [$0] } ?? water?.waterClasses ?? []
                let inside = Set(classes).intersection(rule.waterScope.waterClasses)
                if classes == [.freshwater] && inside.isEmpty { continue }
                if inside.count != Set(classes).count || classes.isEmpty { unsure = true }
            }
            if rule.waterScope.areaDescription?.isEmpty == false { unsure = true }
            if !rule.taxa.isEveryFish {
                guard let t = c.taxonID else { undecided += 1; continue }
                guard taxa.contains(t) else { continue }
            }
            if let size {
                guard let l = c.length, l.source == .physical, l.method == size.method else { undecided += 1; continue }
                switch [size.range].contains(l.millimeters, plusMinus: l.uncertaintyMillimeters, factor: size.unit.millimeters) {
                case .some(true): break
                case .some(false): continue
                case .none: undecided += 1; continue
                }
            }
            if unsure { undecided += 1 } else { count += 1 }
        }
        if let trip = journal.trips.first(where: { $0.id == tripID }) {
            let sameDay = CalendarDate(trip.startedAt, in: zone) == day
            for p in trip.priorKept where rule.taxa.isEveryFish || taxa.contains(p.taxonID) {
                let counts = period == .possession || (p.keptToday && (period == .trip || sameDay))
                guard counts else { continue }
                if size != nil { undecided += p.count } else { count += p.count }
            }
        }
        return Proposal(count: count, undecided: undecided)
    }
}
