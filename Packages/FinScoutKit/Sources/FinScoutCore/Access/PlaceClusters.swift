import Foundation

/// Nearby places drawn as one pin with a count, so a crowded map stays readable.
public struct PlaceCluster: Hashable, Sendable, Identifiable {
    public var points: [AccessPoint]
    public var center: Coordinate
    public var id: String { points.count == 1 ? points[0].id : "cluster-\(points.count)-\(points[0].id)" }

    /// Groups by a grid fixed to the ground, so pins do not regroup while the map pans. The grid halves as the map zooms in.
    /// A selected place always keeps its own pin.
    public static func group(_ points: [AccessPoint], latitudeSpan: Double, selected: String? = nil) -> [PlaceCluster] {
        guard latitudeSpan > 0.04 else { return points.map(single) }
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
        return groups.values.map { list in
            let sorted = list.sorted { $0.id < $1.id }
            guard sorted.count > 1 else { return single(sorted[0]) }
            let n = Double(sorted.count)
            return PlaceCluster(points: sorted, center: Coordinate(latitude: sorted.map(\.latitude).reduce(0, +) / n, longitude: sorted.map(\.longitude).reduce(0, +) / n))
        }.sorted { $0.id < $1.id } + alone
    }
    private static func single(_ p: AccessPoint) -> PlaceCluster { PlaceCluster(points: [p], center: Coordinate(latitude: p.latitude, longitude: p.longitude)) }
}
