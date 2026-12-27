import Foundation

public struct ClassifierManifest: Codable, Hashable, Sendable {
    public struct Label: Codable, Hashable, Sendable {
        public var index: Int
        public var name: String
        public var taxonID: TaxonID?
        public var isReject: Bool?
        public init(index: Int, name: String, taxonID: TaxonID?, isReject: Bool? = nil) { self.index = index; self.name = name; self.taxonID = taxonID; self.isReject = isReject }
    }
    public struct Calibration: Codable, Hashable, Sendable {
        public enum Status: String, Codable, Sendable { case calibrated, uncalibrated }
        public var status: Status
        public var method: String?
        public var temperature: Double?
        public var reportURL: String?
        public init(status: Status, method: String? = nil, temperature: Double? = nil, reportURL: String? = nil) { self.status = status; self.method = method; self.temperature = temperature; self.reportURL = reportURL }
    }
    public struct Thresholds: Codable, Hashable, Sendable {
        public var accept: Double
        public var minimumMargin: Double
        public var reject: Double
        public init(accept: Double, minimumMargin: Double, reject: Double) { self.accept = accept; self.minimumMargin = minimumMargin; self.reject = reject }
    }
    public var schemaVersion: Int
    public var modelID: String
    public var version: String
    public var file: String
    public var sha256: String?
    public var format: String?
    public var inputWidth: Int?
    public var inputHeight: Int?
    public var labels: [Label]
    public var calibration: Calibration
    public var thresholds: Thresholds
    public var licence: String?
    public var provenance: String?
    public var geographicScope: String?
    public var approvedForProduction: Bool
    public init(modelID: String, version: String, file: String, labels: [Label], calibration: Calibration, thresholds: Thresholds, approvedForProduction: Bool) {
        schemaVersion = 1; self.modelID = modelID; self.version = version; self.file = file; self.labels = labels
        self.calibration = calibration; self.thresholds = thresholds; self.approvedForProduction = approvedForProduction
    }
}

public struct IdentificationCandidate: Codable, Hashable, Sendable, Identifiable {
    public var taxonID: TaxonID?
    public var label: String
    public var score: Double
    public var id: String { taxonID ?? label }
    public init(taxonID: TaxonID?, label: String, score: Double) { self.taxonID = taxonID; self.label = label; self.score = score }
}

/// What the model said, kept separately from what the angler later confirms.
public struct IdentificationRecord: Codable, Hashable, Sendable {
    public var modelID: String
    public var modelVersion: String
    public var inferredAt: Date
    public var candidates: [IdentificationCandidate]
    /// True only for the test provider. Never a real identification.
    public var isDemo: Bool
    public init(modelID: String, modelVersion: String, inferredAt: Date, candidates: [IdentificationCandidate], isDemo: Bool) {
        self.modelID = modelID; self.modelVersion = modelVersion; self.inferredAt = inferredAt; self.candidates = candidates; self.isDemo = isDemo
    }
}

public enum IdentificationOutcome: Hashable, Sendable {
    /// One candidate stands clear of the rest. Still needs the angler's confirmation.
    case likely(IdentificationRecord)
    /// Several candidates are plausible.
    case ambiguous(IdentificationRecord)
    /// Nothing the model knows fits.
    case notRecognised(IdentificationRecord)
}

public enum IdentificationError: Error, Hashable, Sendable {
    case modelUnavailable(String)
    case poorPhoto(String)
    case failed(String)
}

public protocol FishIdentifying: Sendable {
    /// nil when ready; otherwise the honest reason it cannot run.
    var unavailableReason: String? { get }
    var isDemo: Bool { get }
    func identify(imageData: Data) async throws -> IdentificationOutcome
}

public struct UnavailableIdentifier: FishIdentifying {
    public let unavailableReason: String?
    public let isDemo = false
    public init(reason: String = "Automatic identification is not available yet. No fish model has passed FinScout's accuracy checks.") { unavailableReason = reason }
    public func identify(imageData: Data) async throws -> IdentificationOutcome { throw IdentificationError.modelUnavailable(unavailableReason ?? "") }
}

/// Turns raw scores into an outcome using only the thresholds recorded with the model.
public struct IdentificationPolicy: Sendable {
    public let manifest: ClassifierManifest
    public init(_ manifest: ClassifierManifest) { self.manifest = manifest }

    public func outcome(scores: [Double], at date: Date, lookAlikes: (TaxonID) -> [TaxonID], isDemo: Bool = false) -> IdentificationOutcome {
        let ranked = manifest.labels.filter { scores.indices.contains($0.index) && scores[$0.index].isFinite }
            .map { (label: $0, score: scores[$0.index]) }.sorted { $0.score > $1.score }
        let record = IdentificationRecord(modelID: manifest.modelID, modelVersion: manifest.version, inferredAt: date,
            candidates: ranked.filter { $0.label.isReject != true }.prefix(5).map { IdentificationCandidate(taxonID: $0.label.taxonID, label: $0.label.name, score: $0.score) }, isDemo: isDemo)
        guard let top = ranked.first, top.label.isReject != true, top.score >= manifest.thresholds.reject else { return .notRecognised(record) }
        let second = ranked.dropFirst().first?.score ?? 0
        // A look-alike anywhere among the plausible candidates keeps the question open, however wide the margin.
        let similar = Set(top.label.taxonID.map(lookAlikes) ?? [])
        let closeLookAlike = ranked.dropFirst().contains { r in r.score >= manifest.thresholds.reject && r.label.taxonID.map(similar.contains) == true }
        let clear = top.score >= manifest.thresholds.accept && top.score - second >= manifest.thresholds.minimumMargin && !closeLookAlike && top.label.taxonID != nil
        return clear ? .likely(record) : .ambiguous(record)
    }

    /// A number is shown as a probability only when a calibration report backs it.
    public func confidenceText(_ score: Double) -> String {
        guard manifest.calibration.status == .calibrated, manifest.calibration.reportURL != nil else {
            return score >= manifest.thresholds.accept ? "Strong match" : (score >= manifest.thresholds.reject ? "Possible match" : "Weak match")
        }
        return "\(Int((score * 100).rounded()))% likely"
    }
}
