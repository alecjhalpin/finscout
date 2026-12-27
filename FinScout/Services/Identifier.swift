import CoreML
import FinScoutCore
import Foundation
import ImageIO
import Vision

enum IdentifierFactory {
    /// Uses a bundled model only if its evaluation was approved. Otherwise the app says identification is unavailable.
    static func make(bundle: Bundle = .main) -> any FishIdentifying {
        guard let url = bundle.url(forResource: "classifier-manifest", withExtension: "json"), let data = try? Data(contentsOf: url),
              let manifest = try? FinScoutJSON.decoder().decode(ClassifierManifest.self, from: data), manifest.approvedForProduction else { return UnavailableIdentifier() }
        let name = (manifest.file as NSString).deletingPathExtension
        guard let model = bundle.url(forResource: name, withExtension: "mlmodelc") else {
            return UnavailableIdentifier(reason: "The identification model is missing from this version of the app.")
        }
        let species = (try? PackStore(directory: bundle.resourceURL ?? bundle.bundleURL).load(SpeciesPack.self, AppData.speciesFile))?.taxa ?? []
        return CoreMLIdentifier(manifest: manifest, modelURL: model, lookAlikes: Dictionary(species.map { ($0.id, $0.lookAlikes.map(\.taxonID)) }, uniquingKeysWith: { a, _ in a }))
    }
}

/// Runs the bundled classifier on the device. The photo never leaves it.
struct CoreMLIdentifier: FishIdentifying {
    let manifest: ClassifierManifest
    let modelURL: URL
    let lookAlikes: [TaxonID: [TaxonID]]
    var unavailableReason: String? { nil }
    var isDemo: Bool { false }

    func identify(imageData: Data) async throws -> IdentificationOutcome {
        guard let source = CGImageSourceCreateWithData(imageData as CFData, nil), let image = PhotoStore.downsample(source, to: 1_024) else { throw IdentificationError.poorPhoto("The photo could not be read.") }
        let scores: [Double]
        do {
            let model = try VNCoreMLModel(for: MLModel(contentsOf: modelURL))
            let request = VNCoreMLRequest(model: model)
            request.imageCropAndScaleOption = .centerCrop
            try VNImageRequestHandler(cgImage: image).perform([request])
            if let r = request.results as? [VNClassificationObservation] {
                let byName = Dictionary(r.map { ($0.identifier, Double($0.confidence)) }, uniquingKeysWith: { a, _ in a })
                var s = [Double](repeating: 0, count: (manifest.labels.map(\.index).max() ?? -1) + 1)
                for l in manifest.labels where l.index >= 0 { s[l.index] = byName[l.name] ?? 0 }
                scores = s
            } else if let r = request.results?.first as? VNCoreMLFeatureValueObservation, let a = r.featureValue.multiArrayValue {
                scores = (0..<a.count).map { a[$0].doubleValue }
            } else { throw IdentificationError.failed("The model returned nothing.") }
        } catch let e as IdentificationError { throw e } catch { throw IdentificationError.failed("Identification did not finish. Search for the species instead.") }
        return IdentificationPolicy(manifest).outcome(scores: scores, at: Date(), lookAlikes: { lookAlikes[$0] ?? [] })
    }
}
