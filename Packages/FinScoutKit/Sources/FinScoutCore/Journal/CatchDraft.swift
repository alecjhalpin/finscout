import Foundation

/// Everything about one catch while the angler is still working on it: the single input to both the rule check and the saved record.
public struct CatchDraft: Hashable, Sendable {
    /// How sure the catch time is. A new draft starts at the current time, which is only a guess until something confirms it.
    public enum TimeBasis: Hashable, Sendable { case assumed, undatedPhoto, known }
    public var recordID: UUID?
    public var caughtAt: Date
    public private(set) var timeBasis: TimeBasis = .assumed
    public var timeZoneID: String
    public var identity: SpeciesIdentity = .unknown
    public var speciesName: String?
    public var identification: IdentificationRecord?
    public var reportedMisidentification = false
    public var photoIDs: [String] = []
    public var place = RecordedPlace()
    public var placeConfirmed = false
    /// The reading always helps check the chosen place. It is saved only if the angler wants that.
    public var keepsPosition = false
    /// The position the journal already holds for this catch. Only the angler removes it.
    private var savedFix: LocationFix?
    public var length: LengthReading?
    public var weight: WeightReading?
    public var disposition: Disposition = .notRecorded
    public var tripID: UUID? { didSet { if tripID != oldValue { counts = [:] } } }
    public var bait = ""
    public var technique = ""
    public var notes = ""
    public var counts: [String: CountFact] = [:]
    public var answers: [String: Bool] = [:]

    public init(caughtAt: Date, timeZoneID: String) { self.caughtAt = caughtAt; self.timeZoneID = timeZoneID }

    public init(_ r: CatchRecord) {
        recordID = r.id; caughtAt = r.caughtAt; timeZoneID = r.timeZoneID
        identity = r.taxonID.map(SpeciesIdentity.confirmed) ?? .unknown
        speciesName = r.speciesName; identification = r.identification; reportedMisidentification = r.reportedMisidentification ?? false
        photoIDs = r.photoIDs; place = r.place; placeConfirmed = r.place.jurisdictionID != nil; keepsPosition = r.place.fix != nil
        timeBasis = .known; savedFix = r.place.fix
        length = r.length; weight = r.weight; disposition = r.disposition; tripID = r.tripID
        bait = r.bait ?? ""; technique = r.technique ?? ""; notes = r.notes ?? ""
    }

    public var taxonID: TaxonID? { if case .confirmed(let t) = identity { return t } else { return nil } }

    /// Changing the facts a count or an answer was about makes it out of date.
    public mutating func confirmSpecies(_ t: Taxon) {
        if taxonID != t.id { counts = [:]; answers = [:] }
        identity = .confirmed(t.id)
        speciesName = t.name
    }
    public mutating func setPlace(_ p: RecordedPlace) {
        if p.jurisdictionID != place.jurisdictionID || p.waterbodyID != place.waterbodyID { counts = [:]; answers = [:] }
        place = p
        placeConfirmed = true
    }
    public mutating func setCaughtAt(_ d: Date) { setTime(d, .known) }
    /// A photo from the library may be old, or carry no date at all. It never replaces a time that is already known.
    public mutating func useLibraryPhotoDate(_ takenAt: Date?, now: Date) {
        guard timeBasis != .known else { return }
        if let takenAt, takenAt <= now { setTime(takenAt, .known) } else { setTime(caughtAt, .undatedPhoto) }
    }
    /// The fish is in front of the camera, so the catch is now and a later library photo does not change that.
    public mutating func usedCamera() { timeBasis = .known }

    private mutating func setTime(_ d: Date, _ basis: TimeBasis) {
        let matched = place.fix.map(matchesCatch) ?? false
        if d != caughtAt { counts = [:] }
        caughtAt = d
        timeBasis = basis
        // The reading was taken for another time, so it is no longer kept unless the angler asks again.
        if matched, let fix = place.fix, !matchesCatch(fix), fix != savedFix { keepsPosition = false }
    }

    // MARK: Position

    /// Whether a reading was taken when the fish was caught. Where the phone is now says nothing about an older catch.
    public func matchesCatch(_ fix: LocationFix) -> Bool {
        timeBasis != .undatedPhoto && abs(caughtAt.timeIntervalSince(fix.takenAt)) <= LocationResolver.maximumFixAge
    }
    /// A position that needs the angler's own decision, because it was not read at the time of the catch.
    public var unmatchedFix: LocationFix? { place.fix.flatMap { matchesCatch($0) ? nil : $0 } }

    /// What happens to the position when a new reading arrives. A reading from another time is kept only if the angler then turns it on,
    /// and never replaces a position that is already kept.
    public func position(after reading: LocationFix, current: LocationFix?, keeps: Bool, prefersPosition: Bool) -> (fix: LocationFix?, keeps: Bool) {
        if matchesCatch(reading) { return (reading, keeps || prefersPosition) }
        if keeps, let current { return (current, true) }
        return (reading, false)
    }

    public func request(resolver: LocationResolver, pack: RulePack?, asOf: Date) -> EvaluationRequest {
        var p = CatchPlace()
        if placeConfirmed, let j = place.jurisdictionID {
            p = resolver.confirm(jurisdictionID: j, waterbody: place.waterbodyID.flatMap { pack?.waterbody($0) }, waterClass: place.waterClass, fix: place.fix, caughtAt: caughtAt)
            // An ID the current pack no longer has must not silently read as "no waterbody chosen".
            if place.waterbodyID != nil && p.waterbodyID == nil { p.waterbodyID = place.waterbodyID }
        }
        return EvaluationRequest(identity: identity, place: p, caughtAt: caughtAt, asOf: asOf, length: length, weight: weight, counts: counts, answers: answers)
    }

    public func record(now: Date, evaluation: Evaluation?) -> CatchRecord {
        func clean(_ s: String) -> String? { let t = s.trimmingCharacters(in: .whitespacesAndNewlines); return t.isEmpty ? nil : t }
        var place = place
        if !keepsPosition { place.fix = nil }
        var r = CatchRecord(id: recordID ?? UUID(), createdAt: now, caughtAt: caughtAt, timeZoneID: timeZoneID, taxonID: taxonID, speciesName: speciesName, identification: identification, photoIDs: photoIDs, place: place, length: length, weight: weight, disposition: disposition, tripID: tripID, bait: clean(bait), technique: clean(technique), notes: clean(notes))
        r.reportedMisidentification = reportedMisidentification ? true : nil
        r.rulePackVersion = evaluation?.rulePackVersion
        r.lastVerdict = evaluation?.verdict
        return r
    }
}
