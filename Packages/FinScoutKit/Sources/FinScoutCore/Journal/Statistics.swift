import Foundation

public struct JournalStatistics: Hashable, Sendable {
    public struct Best: Hashable, Sendable, Identifiable {
        public var taxonID: TaxonID
        public var speciesName: String
        public var longest: CatchRecord?
        public var heaviest: CatchRecord?
        public var id: TaxonID { taxonID }
    }
    public struct Tally: Hashable, Sendable, Identifiable {
        public var name: String
        public var count: Int
        public var id: String { name }
    }
    public struct Month: Hashable, Sendable, Identifiable {
        public var year: Int
        public var month: Int
        public var count: Int
        public var id: Int { year * 100 + month }
    }
    /// Below this many catches a "favourite" would be noise.
    public static let minimumSample = 5

    public var total = 0
    public var species = 0
    public var kept = 0
    public var released = 0
    public var unidentified = 0
    public var bests: [Best] = []
    public var bySpecies: [Tally] = []
    public var byBait: [Tally] = []
    public var byPlace: [Tally] = []
    public var months: [Month] = []
    /// Catches whose length is only a camera estimate. They never count as a personal best.
    public var estimatedOnly = 0

    public init(_ catches: [CatchRecord]) {
        total = catches.count
        kept = catches.filter { $0.disposition == .kept }.count
        released = catches.filter { $0.disposition == .released }.count
        unidentified = catches.filter { $0.taxonID == nil }.count
        estimatedOnly = catches.filter { $0.length.map { $0.source != .physical } ?? false }.count
        let groups = Dictionary(grouping: catches.filter { $0.taxonID != nil }, by: { $0.taxonID! })
        species = groups.count
        bests = groups.map { id, list in
            let name = list.max { $0.caughtAt < $1.caughtAt }?.speciesName ?? id
            // Different length methods are not comparable, so a record uses total length only.
            let longest = list.filter { $0.length?.source == .physical && $0.length?.method == .total }.max { ($0.length!.millimeters, $1.caughtAt) < ($1.length!.millimeters, $0.caughtAt) }
            let heaviest = list.filter { $0.weight?.source == .physical }.max { ($0.weight!.grams, $1.caughtAt) < ($1.weight!.grams, $0.caughtAt) }
            return Best(taxonID: id, speciesName: name, longest: longest, heaviest: heaviest)
        }.sorted { ($0.speciesName, $0.taxonID) < ($1.speciesName, $1.taxonID) }
        func tally(_ values: [String?]) -> [Tally] {
            var spelling: [String: String] = [:]
            var counts: [String: Int] = [:]
            for v in values.compactMap({ $0?.trimmingCharacters(in: .whitespacesAndNewlines) }) where !v.isEmpty {
                let key = SpeciesIndex.fold(v)
                spelling[key] = spelling[key] ?? v
                counts[key, default: 0] += 1
            }
            return counts.map { Tally(name: spelling[$0.key]!, count: $0.value) }.sorted { ($1.count, $0.name) < ($0.count, $1.name) }
        }
        bySpecies = tally(catches.map(\.speciesName))
        byBait = tally(catches.map(\.bait))
        byPlace = tally(catches.map { $0.place.name })
        months = Dictionary(grouping: catches, by: { $0.localDay.year * 100 + $0.localDay.month })
            .map { Month(year: $0.key / 100, month: $0.key % 100, count: $0.value.count) }.sorted { $0.id < $1.id }
    }

    public var favouriteBait: Tally? { Self.favourite(byBait) }
    public var favouritePlace: Tally? { Self.favourite(byPlace) }
    private static func favourite(_ t: [Tally]) -> Tally? {
        guard t.reduce(0, { $0 + $1.count }) >= minimumSample, let first = t.first, first.count > (t.dropFirst().first?.count ?? 0) else { return nil }
        return first
    }
}

extension SpeciesIndex {
    /// Guide species with at least one confirmed catch in the journal. Each counts once, however many were caught.
    public func collected(in catches: [CatchRecord]) -> Set<TaxonID> { Set(catches.compactMap(\.taxonID).filter { taxon($0) != nil }) }
}
