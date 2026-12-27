import Foundation

/// Nearby places drawn as one pin with a count, so a crowded map stays readable.
public struct PlaceCluster: Hashable, Sendable, Identifiable {
    public var points: [AccessPoint]
    public var center: Coordinate
    public init(points: [AccessPoint]) { self.points = points; center = Self.middle(points) }
    public var id: String { points.count == 1 ? points[0].id : "cluster-\(points.count)-\(points[0].id)" }

    /// Groups by a grid fixed to the ground, so pins do not regroup while the map pans. The grid halves as the map zooms in.
    /// A selected place always keeps its own pin.
    public static func group(_ points: [AccessPoint], latitudeSpan: Double, selected: String? = nil) -> [PlaceCluster] {
        guard latitudeSpan > 0.004 else { return points.map(single) }
        let cell = pow(2, floor(log2(latitudeSpan / 6)))
        struct Key: Hashable { var row: Int; var column: Int }
        var groups: [Key: [AccessPoint]] = [:]
        var alone: [PlaceCluster] = []
        for p in points {
            if p.id == selected { alone.append(single(p)); continue }
            // Longitude degrees shrink toward the poles. Rounding the row's latitude keeps every cell in a row the same width.
            let row = Int(floor(p.latitude / cell))
            let width = cell / max(0.1, cos((Double(row) + 0.5) * cell * .pi / 180))
            groups[Key(row: row, column: Int(floor(p.longitude / width))), default: []].append(p)
        }
        // Two places on either side of a grid line can still be close enough for one pin to cover the other.
        var lists: [[AccessPoint]] = []
        for list in groups.values.map({ $0.sorted { $0.id < $1.id } }).sorted(by: { $0[0].id < $1[0].id }) {
            let c = middle(list), shrink = max(0.1, cos(c.latitude * .pi / 180))
            if let i = lists.firstIndex(where: { let m = middle($0); return abs(m.latitude - c.latitude) < cell * 0.4 && abs(m.longitude - c.longitude) * shrink < cell * 0.4 }) { lists[i] += list } else { lists.append(list) }
        }
        return lists.map { list in
            let sorted = list.sorted { $0.id < $1.id }
            guard sorted.count > 1 else { return single(sorted[0]) }
            return PlaceCluster(points: sorted)
        }.sorted { $0.id < $1.id } + alone
    }
    private static func middle(_ list: [AccessPoint]) -> Coordinate {
        let n = Double(list.count)
        return Coordinate(latitude: list.map(\.latitude).reduce(0, +) / n, longitude: list.map(\.longitude).reduce(0, +) / n)
    }
    private static func single(_ p: AccessPoint) -> PlaceCluster { PlaceCluster(points: [p]) }
}
