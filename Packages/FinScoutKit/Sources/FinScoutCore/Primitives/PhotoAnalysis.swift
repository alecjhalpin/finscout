import Foundation

/// Estimates a length from a photo that also shows something of known length lying beside the fish.
public enum PhotoMeasure {
    public struct Point: Hashable, Sendable {
        public var x: Double
        public var y: Double
        public init(x: Double, y: Double) { self.x = x; self.y = y }
        func distance(to o: Point) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
    }
    public struct Estimate: Hashable, Sendable {
        public var inches: Double
        public var plusMinusInches: Double
        /// Always an estimate. The evaluator refuses it by design.
        public func reading(method: LengthMethod) -> LengthReading {
            func one(_ v: Double, _ rule: FloatingPointRoundingRule) -> ExactDecimal { ExactDecimal(Decimal(Int((v * 10).rounded(rule))) / 10) }
            return LengthReading(value: one(inches, .toNearestOrEven), unit: .inches, method: method, source: .cameraEstimate, uncertainty: one(plusMinusInches, .up))
        }
    }

    /// Points are in the photo's own pixels. `touchError` is how far off each marked point may be, in the same pixels.
    /// The spread combines the four marked points with 5 percent for tilt and for the ruler and fish lying at different heights. That 5 percent is a judgement, not a measured figure.
    public static func estimate(reference: (Point, Point), referenceInches: Double, fish: (Point, Point), touchError: Double) -> Estimate? {
        let r = reference.0.distance(to: reference.1)
        let f = fish.0.distance(to: fish.1)
        guard referenceInches > 0, r > touchError * 8, f > touchError * 4 else { return nil }
        let inches = referenceInches * f / r
        let e = touchError * 2.0.squareRoot()
        let relative = ((e / r) * (e / r) + (e / f) * (e / f) + 0.05 * 0.05).squareRoot()
        return Estimate(inches: inches, plusMinusInches: inches * relative)
    }
}

/// Simple checks that catch photos no model should be asked about.
public enum PhotoQuality {
    public enum Problem: String, Sendable, CaseIterable {
        case tooDark, tooBright, blurry, tooSmall
        public var advice: String {
            switch self {
            case .tooDark: return "The photo is very dark. Move into more light if you can."
            case .tooBright: return "Glare is washing out the photo. Try another angle."
            case .blurry: return "The photo looks blurry. Hold steady and tap the fish to focus."
            case .tooSmall: return "The photo is too small to show detail."
            }
        }
    }

    /// `pixels` is 8-bit grey, row by row, already reduced to a few hundred pixels across.
    public static func problems(pixels: [UInt8], width: Int, height: Int) -> [Problem] {
        guard width >= 64, height >= 64, pixels.count >= width * height else { return [.tooSmall] }
        var out: [Problem] = []
        var sum = 0
        var blown = 0
        for p in pixels.prefix(width * height) { sum += Int(p); if p >= 250 { blown += 1 } }
        let n = Double(width * height)
        let mean = Double(sum) / n
        if mean < 35 { out.append(.tooDark) }
        if Double(blown) / n > 0.35 { out.append(.tooBright) }
        // Variance of the Laplacian: sharp edges give a wide spread.
        var total = 0.0, squares = 0.0, count = 0.0
        for y in 1..<(height - 1) {
            for x in 1..<(width - 1) {
                let i = y * width + x
                let l = Double(4 * Int(pixels[i]) - Int(pixels[i - 1]) - Int(pixels[i + 1]) - Int(pixels[i - width]) - Int(pixels[i + width]))
                total += l; squares += l * l; count += 1
            }
        }
        let variance = squares / count - (total / count) * (total / count)
        if variance < 25 && !out.contains(.tooDark) { out.append(.blurry) }
        return out
    }
}
