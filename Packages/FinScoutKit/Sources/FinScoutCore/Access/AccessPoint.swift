import Foundation

public struct AccessPoint: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable {
        case boatRamp, carryInLaunch, pier, bank, dock, other
        public var title: String {
            switch self {
            case .boatRamp: return "Boat ramp"
            case .carryInLaunch: return "Carry-in launch"
            case .pier: return "Pier"
            case .bank: return "Bank or shore"
            case .dock: return "Dock"
            case .other: return "Other access"
            }
        }
    }
    public enum CoordinateQuality: String, Codable, Sendable { case entrance, facility, approximate, centroid }
    public enum Access: String, Codable, Sendable { case `public`, restricted, unknown }
    public enum Operation: String, Codable, Sendable { case open, closed, seasonal, unknown }
    public enum Verification: String, Codable, Sendable { case verified, pendingReview, unverified }
    public struct Amenities: Codable, Hashable, Sendable {
        public var parking: TriState?
        public var restrooms: TriState?
        public var wheelchairAccessible: TriState?
        public var lighting: TriState?
        public var fishCleaning: TriState?
        public init(parking: TriState? = nil, restrooms: TriState? = nil, wheelchairAccessible: TriState? = nil, lighting: TriState? = nil, fishCleaning: TriState? = nil) {
            self.parking = parking; self.restrooms = restrooms; self.wheelchairAccessible = wheelchairAccessible; self.lighting = lighting; self.fishCleaning = fishCleaning
        }
    }
    public struct SourceFeature: Codable, Hashable, Sendable { public var sourceID: String; public var sourceFeatureID: String? }

    public var id: String
    public var sourceID: String
    public var sourceFeatureID: String?
    public var mergedFrom: [SourceFeature]
    public var name: String
    public var kinds: [Kind]
    public var waterClasses: [WaterClass]
    public var waterbodyName: String?
    public var waterbodyID: String?
    public var latitude: Double
    public var longitude: Double
    public var coordinateQuality: CoordinateQuality
    public var access: Access
    public var operation: Operation
    public var managingAgency: String?
    public var county: String?
    public var state: String?
    public var amenities: Amenities
    public var fee: TriState
    public var feeDescription: String?
    public var permitRequired: TriState
    public var permitDescription: String?
    public var hours: String?
    public var targetTaxonIDs: [TaxonID]
    public var officialURL: String?
    public var lastCheckedAt: Date?
    public var refreshBy: CalendarDate?
    public var verification: Verification
    public var notes: String?

    public init(id: String, sourceID: String, name: String, kinds: [Kind], waterClasses: [WaterClass] = [], waterbodyName: String? = nil, latitude: Double, longitude: Double, coordinateQuality: CoordinateQuality = .approximate, access: Access = .public, operation: Operation = .unknown, managingAgency: String? = nil, county: String? = nil, amenities: Amenities = Amenities(), fee: TriState = .unknown, permitRequired: TriState = .unknown, officialURL: String? = nil, lastCheckedAt: Date? = nil, refreshBy: CalendarDate? = nil, verification: Verification) {
        self.id = id; self.sourceID = sourceID; sourceFeatureID = nil; mergedFrom = []; self.name = name; self.kinds = kinds; self.waterClasses = waterClasses
        self.waterbodyName = waterbodyName; waterbodyID = nil; self.latitude = latitude; self.longitude = longitude; self.coordinateQuality = coordinateQuality
        self.access = access; self.operation = operation; self.managingAgency = managingAgency; self.county = county; state = nil; self.amenities = amenities
        self.fee = fee; feeDescription = nil; self.permitRequired = permitRequired; permitDescription = nil; hours = nil; targetTaxonIDs = []
        self.officialURL = officialURL; self.lastCheckedAt = lastCheckedAt; self.refreshBy = refreshBy; self.verification = verification; notes = nil
    }

    enum CodingKeys: String, CodingKey {
        case id, sourceID, sourceFeatureID, mergedFrom, name, kinds, waterClasses, waterbodyName, waterbodyID, latitude, longitude, coordinateQuality, access, operation, managingAgency, county, state, amenities, fee, feeDescription, permitRequired, permitDescription, hours, targetTaxonIDs, officialURL, lastCheckedAt, refreshBy, verification, notes
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        sourceID = try c.decode(String.self, forKey: .sourceID)
        sourceFeatureID = try c.decodeIfPresent(String.self, forKey: .sourceFeatureID)
        mergedFrom = try c.list(.mergedFrom)
        name = try c.decode(String.self, forKey: .name)
        kinds = try c.list(.kinds)
        waterClasses = try c.list(.waterClasses)
        waterbodyName = try c.decodeIfPresent(String.self, forKey: .waterbodyName)
        waterbodyID = try c.decodeIfPresent(String.self, forKey: .waterbodyID)
        latitude = try c.decode(Double.self, forKey: .latitude)
        longitude = try c.decode(Double.self, forKey: .longitude)
        guard (-90...90).contains(latitude), (-180...180).contains(longitude) else {
            throw DecodingError.dataCorruptedError(forKey: .latitude, in: c, debugDescription: "coordinate out of range")
        }
        // Anything the source left out reads as unknown, never as yes.
        coordinateQuality = try c.decodeIfPresent(CoordinateQuality.self, forKey: .coordinateQuality) ?? .approximate
        access = try c.decodeIfPresent(Access.self, forKey: .access) ?? .unknown
        operation = try c.decodeIfPresent(Operation.self, forKey: .operation) ?? .unknown
        managingAgency = try c.decodeIfPresent(String.self, forKey: .managingAgency)
        county = try c.decodeIfPresent(String.self, forKey: .county)
        state = try c.decodeIfPresent(String.self, forKey: .state)
        amenities = try c.decodeIfPresent(Amenities.self, forKey: .amenities) ?? Amenities()
        fee = try c.decodeIfPresent(TriState.self, forKey: .fee) ?? .unknown
        feeDescription = try c.decodeIfPresent(String.self, forKey: .feeDescription)
        permitRequired = try c.decodeIfPresent(TriState.self, forKey: .permitRequired) ?? .unknown
        permitDescription = try c.decodeIfPresent(String.self, forKey: .permitDescription)
        hours = try c.decodeIfPresent(String.self, forKey: .hours)
        targetTaxonIDs = try c.list(.targetTaxonIDs)
        officialURL = try c.decodeIfPresent(String.self, forKey: .officialURL)
        lastCheckedAt = try c.decodeIfPresent(Date.self, forKey: .lastCheckedAt)
        refreshBy = try c.decodeIfPresent(CalendarDate.self, forKey: .refreshBy)
        verification = try c.decodeIfPresent(Verification.self, forKey: .verification) ?? .unverified
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
    }
}

public struct AccessPack: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var version: String
    public var dataClass: DataClass
    public var sources: [Source]
    public var points: [AccessPoint]
    public init(version: String, dataClass: DataClass, sources: [Source], points: [AccessPoint]) {
        schemaVersion = 1; self.version = version; self.dataClass = dataClass; self.sources = sources; self.points = points
    }
}

/// What the app may say about a place right now.
public enum AccessStanding: String, Sendable {
    case verifiedPublic, checkOverdue, closed, restricted, unverified
    public var title: String {
        switch self {
        case .verifiedPublic: return "Public access"
        case .checkOverdue: return "Listed as public, check overdue"
        case .closed: return "Closed"
        case .restricted: return "Restricted"
        case .unverified: return "Access not verified"
        }
    }
}

extension AccessPoint {
    public func standing(on today: CalendarDate) -> AccessStanding {
        if operation == .closed { return .closed }
        if access == .restricted { return .restricted }
        guard access == .public, verification == .verified, lastCheckedAt != nil else { return .unverified }
        if let refreshBy, today > refreshBy { return .checkOverdue }
        return .verifiedPublic
    }
}

public struct Coordinate: Hashable, Codable, Sendable {
    public var latitude: Double
    public var longitude: Double
    public init(latitude: Double, longitude: Double) { self.latitude = latitude; self.longitude = longitude }

    public func meters(to other: Coordinate) -> Double {
        let r = 6_371_008.8
        let p1 = latitude * .pi / 180, p2 = other.latitude * .pi / 180
        let dp = p2 - p1, dl = (other.longitude - longitude) * .pi / 180
        let a = sin(dp / 2) * sin(dp / 2) + cos(p1) * cos(p2) * sin(dl / 2) * sin(dl / 2)
        return 2 * r * asin(min(1, sqrt(a)))
    }
}

public struct AccessFilter: Hashable, Sendable {
    public var text = ""
    public var kinds: Set<AccessPoint.Kind> = []
    public var water: WaterClass?
    public var wheelchairAccessible = false
    public var noFee = false
    public var savedOnly = false
    /// Adds places FinScout cannot confirm. Off by default, and always labelled.
    public var includeUnverified = false
    public var withinMeters: Double?
    public init() {}
    public var activeCount: Int {
        kinds.count + (water == nil ? 0 : 1) + (wheelchairAccessible ? 1 : 0) + (noFee ? 1 : 0) + (savedOnly ? 1 : 0) + (includeUnverified ? 1 : 0) + (withinMeters == nil ? 0 : 1)
    }

    public func apply(to points: [AccessPoint], from origin: Coordinate?, saved: Set<String>, today: CalendarDate) -> [(point: AccessPoint, meters: Double?)] {
        let words = SpeciesIndex.fold(text).split(separator: " ")
        return points.compactMap { p -> (AccessPoint, Double?)? in
            switch p.standing(on: today) {
            case .verifiedPublic, .checkOverdue: break
            // A saved place stays visible with its new status rather than vanishing.
            case .closed, .restricted, .unverified: guard includeUnverified || (savedOnly && saved.contains(p.id)) else { return nil }
            }
            if savedOnly && !saved.contains(p.id) { return nil }
            if !kinds.isEmpty && kinds.isDisjoint(with: p.kinds) { return nil }
            if let water, !p.waterClasses.contains(water) { return nil }
            if wheelchairAccessible && p.amenities.wheelchairAccessible != .yes { return nil }
            if noFee && p.fee != .no { return nil }
            if !words.isEmpty {
                let hay = SpeciesIndex.fold([p.name, p.waterbodyName, p.county, p.managingAgency].compactMap { $0 }.joined(separator: " ")).split(separator: " ")
                guard words.allSatisfy({ w in hay.contains { $0.hasPrefix(w) } }) else { return nil }
            }
            let meters = origin.map { $0.meters(to: Coordinate(latitude: p.latitude, longitude: p.longitude)) }
            if let limit = withinMeters { guard let m = meters, m <= limit else { return nil } }
            return (p, meters)
        }
        .sorted { a, b in a.1 != b.1 ? (a.1 ?? .infinity) < (b.1 ?? .infinity) : (a.0.name, a.0.id) < (b.0.name, b.0.id) }
        .map { (point: $0.0, meters: $0.1) }
    }
}
