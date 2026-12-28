import Foundation

public enum Disposition: String, Codable, Sendable, CaseIterable {
    case released, kept, notRecorded
    public var title: String {
        switch self { case .released: return "Released"; case .kept: return "Kept"; case .notRecorded: return "Not recorded" }
    }
}

public struct RecordedPlace: Codable, Hashable, Sendable {
    public var jurisdictionID: String?
    public var waterbodyID: String?
    /// What the angler calls it. Used when the water is not in FinScout's list.
    public var name: String?
    public var waterClass: WaterClass?
    public var fix: LocationFix?
    public init(jurisdictionID: String? = nil, waterbodyID: String? = nil, name: String? = nil, waterClass: WaterClass? = nil, fix: LocationFix? = nil) {
        self.jurisdictionID = jurisdictionID; self.waterbodyID = waterbodyID; self.name = name; self.waterClass = waterClass; self.fix = fix
    }
}

public struct CatchRecord: Codable, Hashable, Sendable, Identifiable {
    public struct Correction: Codable, Hashable, Sendable {
        public var at: Date
        public var summary: String
        public init(at: Date, summary: String) { self.at = at; self.summary = summary }
    }
    public var id: UUID
    public var createdAt: Date
    public var caughtAt: Date
    public var timeZoneID: String
    /// The species the angler confirmed. Never filled in by a model.
    public var taxonID: TaxonID?
    public var speciesName: String?
    /// What the model suggested, kept as it was.
    public var identification: IdentificationRecord?
    public var reportedMisidentification: Bool?
    public var photoIDs: [String]
    public var place: RecordedPlace
    public var length: LengthReading?
    public var weight: WeightReading?
    public var disposition: Disposition
    public var tripID: UUID?
    public var bait: String?
    public var technique: String?
    public var notes: String?
    public var rulePackVersion: String?
    public var lastVerdict: Verdict?
    public var corrections: [Correction]

    public init(id: UUID = UUID(), createdAt: Date, caughtAt: Date, timeZoneID: String, taxonID: TaxonID? = nil, speciesName: String? = nil, identification: IdentificationRecord? = nil, photoIDs: [String] = [], place: RecordedPlace = RecordedPlace(), length: LengthReading? = nil, weight: WeightReading? = nil, disposition: Disposition = .notRecorded, tripID: UUID? = nil, bait: String? = nil, technique: String? = nil, notes: String? = nil) {
        self.id = id; self.createdAt = createdAt; self.caughtAt = caughtAt; self.timeZoneID = timeZoneID; self.taxonID = taxonID
        self.speciesName = speciesName; self.identification = identification; self.photoIDs = photoIDs; self.place = place
        self.length = length; self.weight = weight; self.disposition = disposition; self.tripID = tripID; self.bait = bait
        self.technique = technique; self.notes = notes; self.corrections = []
    }
    public var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }
    public var localDay: CalendarDate { CalendarDate(caughtAt, in: timeZone) }
}

public struct Trip: Codable, Hashable, Sendable, Identifiable {
    /// Fish kept before or outside the app that a limit may count.
    public struct PriorKept: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        public var taxonID: TaxonID
        public var speciesName: String
        public var count: Int
        /// True if kept on the trip's first day; false if only held in possession from earlier.
        public var keptToday: Bool
        public init(id: UUID = UUID(), taxonID: TaxonID, speciesName: String, count: Int, keptToday: Bool) {
            self.id = id; self.taxonID = taxonID; self.speciesName = speciesName; self.count = count; self.keptToday = keptToday
        }
    }
    public struct ChecklistItem: Codable, Hashable, Sendable, Identifiable {
        public var id: UUID
        public var text: String
        public var isDone: Bool
        public init(id: UUID = UUID(), text: String, isDone: Bool = false) { self.id = id; self.text = text; self.isDone = isDone }
    }
    public var id: UUID
    public var name: String
    public var startedAt: Date
    public var endedAt: Date?
    public var timeZoneID: String
    public var place: RecordedPlace
    public var priorKept: [PriorKept]
    public var checklist: [ChecklistItem]
    public var notes: String?
    public init(id: UUID = UUID(), name: String, startedAt: Date, endedAt: Date? = nil, timeZoneID: String, place: RecordedPlace = RecordedPlace(), priorKept: [PriorKept] = [], checklist: [ChecklistItem] = [], notes: String? = nil) {
        self.id = id; self.name = name; self.startedAt = startedAt; self.endedAt = endedAt; self.timeZoneID = timeZoneID
        self.place = place; self.priorKept = priorKept; self.checklist = checklist; self.notes = notes
    }
}

public struct GearItem: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: String, Codable, Sendable, CaseIterable { case rod, reel, lure, bait, line, other
        public var title: String { rawValue.capitalized }
    }
    public var id: UUID
    public var name: String
    public var kind: Kind
    public var notes: String?
    public init(id: UUID = UUID(), name: String, kind: Kind, notes: String? = nil) { self.id = id; self.name = name; self.kind = kind; self.notes = notes }
}

public struct LicenceReminder: Codable, Hashable, Sendable, Identifiable {
    public var id: UUID
    public var name: String
    public var jurisdictionID: String?
    public var expires: CalendarDate
    public var remindDaysBefore: Int
    public init(id: UUID = UUID(), name: String, jurisdictionID: String? = nil, expires: CalendarDate, remindDaysBefore: Int = 14) {
        self.id = id; self.name = name; self.jurisdictionID = jurisdictionID; self.expires = expires; self.remindDaysBefore = remindDaysBefore
    }
}

public struct Journal: Codable, Hashable, Sendable {
    public static let currentSchema = 1
    public var schemaVersion: Int = Journal.currentSchema
    public var catches: [CatchRecord] = []
    public var trips: [Trip] = []
    public var gear: [GearItem] = []
    public var licences: [LicenceReminder] = []
    /// Full copies, so a saved place still opens offline with the date it was checked.
    public var savedAccess: [AccessPoint] = []
    public var favouriteTaxa: Set<TaxonID> = []
    public init() {}

    public var activeTrip: Trip? { trips.filter { $0.endedAt == nil }.max { $0.startedAt < $1.startedAt } }

    // MARK: Catches

    public mutating func add(_ c: CatchRecord) { catches.append(c) }

    /// Saves an edit and records what changed, so a corrected bag count can be explained later.
    /// `check` is the rule check of the edited facts. `isRecheck` means the angler answered its questions again during this edit.
    public mutating func update(_ new: CatchRecord, at date: Date, check: Evaluation? = nil, isRecheck: Bool = false) {
        guard let i = catches.firstIndex(where: { $0.id == new.id }) else { return }
        let old = catches[i]
        var changes: [String] = []
        if old.taxonID != new.taxonID { changes.append("species from \(old.speciesName ?? "none") to \(new.speciesName ?? "none")") }
        if old.disposition != new.disposition { changes.append("\(old.disposition.title) to \(new.disposition.title)") }
        if old.length != new.length { changes.append("length") }
        if old.weight != new.weight { changes.append("weight") }
        if old.caughtAt != new.caughtAt { changes.append("catch time") }
        if old.place != new.place { changes.append("place") }
        var saved = new
        saved.createdAt = old.createdAt
        saved.identification = old.identification ?? new.identification
        saved.corrections = old.corrections
        if !changes.isEmpty {
            saved.corrections.append(.init(at: date, summary: "Changed " + changes.joined(separator: ", ")))
        }
        // The old check was about the old facts, so it goes when they change and the new one takes its place.
        // Without a change it stays: the new check lacks the answers given the first time.
        let keepsOld = changes.isEmpty && !isRecheck && old.lastVerdict != nil
        saved.lastVerdict = keepsOld ? old.lastVerdict : check?.verdict
        saved.rulePackVersion = keepsOld ? old.rulePackVersion : check?.rulePackVersion
        catches[i] = saved
    }
    /// Returns the removed record so the caller can offer undo and clean up photos afterwards.
    @discardableResult public mutating func deleteCatch(_ id: UUID) -> CatchRecord? {
        catches.firstIndex { $0.id == id }.map { catches.remove(at: $0) }
    }

    // MARK: Trips

    public mutating func start(_ trip: Trip) {
        for i in trips.indices where trips[i].endedAt == nil { trips[i].endedAt = max(trips[i].startedAt, trip.startedAt) }
        trips.append(trip)
    }
    public mutating func endActiveTrip(at date: Date) {
        guard let id = activeTrip?.id, let i = trips.firstIndex(where: { $0.id == id }) else { return }
        trips[i].endedAt = max(date, trips[i].startedAt)
    }
    /// Removes the trip but keeps its catches.
    public mutating func deleteTrip(_ id: UUID) {
        trips.removeAll { $0.id == id }
        for i in catches.indices where catches[i].tripID == id { catches[i].tripID = nil }
    }
    public func catches(in trip: Trip) -> [CatchRecord] { catches.filter { $0.tripID == trip.id }.sorted { $0.caughtAt > $1.caughtAt } }

    // MARK: Saved places

    public func isSaved(_ id: String) -> Bool { savedAccess.contains { $0.id == id } }
    public mutating func toggleSaved(_ p: AccessPoint) {
        if isSaved(p.id) { savedAccess.removeAll { $0.id == p.id } } else { savedAccess.append(p) }
    }
}

public struct CatchQuery: Hashable, Sendable {
    public var text = ""
    public var taxonID: TaxonID?
    public var disposition: Disposition?
    public var from: CalendarDate?
    public var to: CalendarDate?
    public init() {}
    public var isActive: Bool { taxonID != nil || disposition != nil || from != nil || to != nil }

    public func apply(to catches: [CatchRecord]) -> [CatchRecord] {
        let words = SpeciesIndex.fold(text).split(separator: " ")
        return catches.filter { c in
            if let taxonID, c.taxonID != taxonID { return false }
            if let disposition, c.disposition != disposition { return false }
            if let from, c.localDay < from { return false }
            if let to, c.localDay > to { return false }
            guard !words.isEmpty else { return true }
            let hay = SpeciesIndex.fold([c.speciesName, c.place.name, c.bait, c.technique, c.notes].compactMap { $0 }.joined(separator: " ")).split(separator: " ")
            return words.allSatisfy { w in hay.contains { $0.hasPrefix(w) } }
        }.sorted { ($0.caughtAt, $0.id.uuidString) > ($1.caughtAt, $1.id.uuidString) }
    }
}
