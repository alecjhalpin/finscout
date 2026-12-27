import Foundation

public struct LocationFix: Hashable, Codable, Sendable {
    public var coordinate: Coordinate
    /// Radius in metres. Negative means the reading is invalid.
    public var horizontalAccuracy: Double
    public var takenAt: Date
    public init(coordinate: Coordinate, horizontalAccuracy: Double, takenAt: Date) {
        self.coordinate = coordinate; self.horizontalAccuracy = horizontalAccuracy; self.takenAt = takenAt
    }
}

/// Simplified state outlines from US Census cartographic boundaries. They suggest a state; they never decide one.
public struct StateBoundaries: Sendable {
    public struct Outline: Codable, Sendable {
        /// Postal code, such as "GA".
        public var state: String
        public var name: String
        /// Each ring is a flat list: lon, lat, lon, lat.
        public var rings: [[Double]]
        public init(state: String, name: String, rings: [[Double]]) { self.state = state; self.name = name; self.rings = rings }
    }
    public struct File: Codable, Sendable { public var schemaVersion: Int; public var source: String; public var licence: String; public var states: [Outline] }
    public let outlines: [Outline]
    /// The outlines are generalised, so anything this close to an edge is treated as uncertain.
    public let toleranceMeters: Double
    public init(outlines: [Outline], toleranceMeters: Double = 5_000) { self.outlines = outlines; self.toleranceMeters = toleranceMeters }

    public struct Match: Hashable, Sendable {
        public var state: String?
        public var isNearEdge: Bool
        /// Other states whose edge is within the uncertainty.
        public var neighbours: [String]
    }

    public func match(_ fix: LocationFix) -> Match {
        let c = fix.coordinate
        let reach = toleranceMeters + max(0, fix.horizontalAccuracy)
        let cosLat = max(0.01, cos(c.latitude * .pi / 180))
        var inside: String?
        var near: [String] = []
        for o in outlines {
            var isIn = false
            var closest = Double.infinity
            for ring in o.rings {
                let n = ring.count / 2
                guard n >= 3 else { continue }
                var j = n - 1
                for i in 0..<n {
                    let xi = ring[2 * i], yi = ring[2 * i + 1], xj = ring[2 * j], yj = ring[2 * j + 1]
                    if (yi > c.latitude) != (yj > c.latitude), c.longitude < (xj - xi) * (c.latitude - yi) / (yj - yi) + xi { isIn.toggle() }
                    // Distance to the segment on a local flat projection.
                    let k = 111_320.0
                    let ax = (xi - c.longitude) * k * cosLat, ay = (yi - c.latitude) * k
                    let bx = (xj - c.longitude) * k * cosLat, by = (yj - c.latitude) * k
                    let dx = bx - ax, dy = by - ay
                    let len = dx * dx + dy * dy
                    let t = len == 0 ? 0 : max(0, min(1, -(ax * dx + ay * dy) / len))
                    let px = ax + t * dx, py = ay + t * dy
                    closest = min(closest, (px * px + py * py).squareRoot())
                    j = i
                }
            }
            if isIn { inside = o.state }
            if closest <= reach { near.append(o.state) }
        }
        return Match(state: inside, isNearEdge: !near.isEmpty, neighbours: near.filter { $0 != inside }.sorted())
    }
}

/// Turns a reading and the angler's choices into a place the evaluator can judge.
public struct LocationResolver: Sendable {
    public let boundaries: StateBoundaries
    /// A reading older or newer than this, relative to the catch, says nothing about where the catch was.
    public static let maximumFixAge: TimeInterval = 15 * 60
    public static let maximumAccuracy: Double = 1_000
    public init(boundaries: StateBoundaries) { self.boundaries = boundaries }

    public struct Suggestion: Hashable, Sendable {
        public var stateCode: String?
        public var jurisdictionID: String?
        public var waterbodies: [Waterbody]
        public var ambiguities: Set<PlaceAmbiguity>
    }

    /// A starting point for the angler to confirm. Always carries `.notConfirmed`.
    public func suggest(fix: LocationFix, caughtAt: Date, waterbodies: [Waterbody]) -> Suggestion {
        var a: Set<PlaceAmbiguity> = [.notConfirmed]
        if fix.horizontalAccuracy < 0 || fix.horizontalAccuracy > Self.maximumAccuracy { a.insert(.approximateFix) }
        if abs(caughtAt.timeIntervalSince(fix.takenAt)) > Self.maximumFixAge { a.insert(.staleFix) }
        let m = boundaries.match(fix)
        if m.isNearEdge { a.insert(.nearBoundary) }
        if m.state == nil { a.insert(.offshore) }
        let id = m.state.map { "us-" + $0.lowercased() }
        let margin = 0.01
        let c = fix.coordinate
        let waters = waterbodies.filter { w in
            guard let b = w.bounds, id == nil || w.jurisdictionIDs.contains(id!) || m.isNearEdge else { return false }
            return c.latitude >= b.minLat - margin && c.latitude <= b.maxLat + margin && c.longitude >= b.minLon - margin && c.longitude <= b.maxLon + margin
        }
        if waters.count > 1 { a.insert(.multipleWaterbodies) }
        return Suggestion(stateCode: m.state, jurisdictionID: id, waterbodies: waters, ambiguities: a)
    }

    /// The angler's explicit choice wins over the reading. It is flagged only where a good reading contradicts it.
    /// Being near a state line is settled by choosing the waterbody, unless that water is itself shared.
    public func confirm(jurisdictionID: String, waterbody: Waterbody?, waterClass: WaterClass?, fix: LocationFix?, caughtAt: Date) -> CatchPlace {
        var a: Set<PlaceAmbiguity> = []
        if let waterbody, waterbody.coManaged || waterbody.jurisdictionIDs.count > 1 { a.insert(.coManaged) }
        if waterbody?.kind == .offshore { a.insert(.offshore) }
        if let fix {
            let s = suggest(fix: fix, caughtAt: caughtAt, waterbodies: [])
            let usable = !s.ambiguities.contains(.approximateFix) && !s.ambiguities.contains(.staleFix)
            if usable {
                if let b = waterbody?.bounds {
                    let c = fix.coordinate, margin = 0.05
                    if c.latitude < b.minLat - margin || c.latitude > b.maxLat + margin || c.longitude < b.minLon - margin || c.longitude > b.maxLon + margin { a.insert(.conflictsWithFix) }
                }
                if let suggested = s.jurisdictionID, suggested != jurisdictionID, jurisdictionID.split(separator: "-").count == 2 {
                    a.insert(s.ambiguities.contains(.nearBoundary) ? .nearBoundary : .conflictsWithFix)
                } else if s.ambiguities.contains(.nearBoundary) && waterbody == nil {
                    a.insert(.nearBoundary)
                } else if s.ambiguities.contains(.offshore) && !s.ambiguities.contains(.nearBoundary) {
                    a.insert(.offshore)
                }
            }
        }
        return CatchPlace(jurisdictionID: jurisdictionID, waterbodyID: waterbody?.id, waterClass: waterClass, confirmedByUser: true, ambiguities: a)
    }
}

/// Where to read the rules when FinScout has none of its own.
public struct OfficialDirectory: Codable, Sendable {
    public struct State: Codable, Hashable, Sendable, Identifiable {
        public var jurisdictionID: String
        public var state: String
        public var name: String
        public var agency: String
        public var regulationsURL: String?
        public var saltwaterAgency: String?
        public var saltwaterURL: String?
        public var licenseURL: String?
        public var checkedAt: Date?
        public var note: String?
        public var id: String { jurisdictionID }
    }
    public struct Federal: Codable, Hashable, Sendable, Identifiable {
        public var id: String
        public var name: String
        public var url: String
        public var checkedAt: Date?
    }
    public var schemaVersion: Int
    public var version: String
    public var dataClass: DataClass
    public var states: [State]
    public var federal: [Federal]
    public func state(_ jurisdictionID: String) -> State? { states.first { $0.jurisdictionID == jurisdictionID } }
}
