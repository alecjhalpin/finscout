import Foundation

/// A decimal that is stored as text in data files so that no binary floating point value ever reaches a comparison.
public struct ExactDecimal: Hashable, Comparable, Sendable, CustomStringConvertible {
    public let value: Decimal

    public init(_ value: Decimal) { self.value = value }

    /// Strict: digits with at most one ".", optional leading "-". Rejects "12 in", "1e3" and "1,5".
    public init?(_ string: String) {
        var body = Substring(string)
        if body.hasPrefix("-") { body = body.dropFirst() }
        let parts = body.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2, body.count <= 30,
              parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy { ("0"..."9").contains($0) } }),
              let d = Decimal(string: string, locale: Locale(identifier: "en_US_POSIX")) else { return nil }
        self.value = d
    }

    public var description: String { NSDecimalNumber(decimal: value).stringValue }
    public static func < (a: ExactDecimal, b: ExactDecimal) -> Bool { a.value < b.value }
}

extension ExactDecimal: Codable {
    public init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        let s = try c.decode(String.self)
        guard let v = ExactDecimal(s) else {
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Exact numbers must be plain decimal strings, got \(s)")
        }
        self = v
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

public enum LengthUnit: String, Codable, Sendable, CaseIterable {
    case inches = "in", centimeters = "cm", millimeters = "mm", feet = "ft"

    /// Exact by definition (international inch).
    public var millimeters: Decimal {
        switch self {
        case .inches: return Decimal(254) / 10
        case .centimeters: return 10
        case .millimeters: return 1
        case .feet: return Decimal(3048) / 10
        }
    }
}

public enum WeightUnit: String, Codable, Sendable, CaseIterable {
    case pounds = "lb", ounces = "oz", kilograms = "kg", grams = "g"

    /// Exact by definition (international avoirdupois pound).
    public var grams: Decimal {
        switch self {
        case .pounds: return Decimal(string: "453.59237")!
        case .ounces: return Decimal(string: "28.349523125")!
        case .kilograms: return 1000
        case .grams: return 1
        }
    }
}

public enum LengthMethod: String, Codable, Sendable, CaseIterable {
    case total, fork, standard, lowerJawFork, carapace, unspecified

    public var title: String {
        switch self {
        case .total: return "Total length"
        case .fork: return "Fork length"
        case .standard: return "Standard length"
        case .lowerJawFork: return "Lower jaw to fork"
        case .carapace: return "Carapace"
        case .unspecified: return "Method not stated"
        }
    }
}

public enum MeasurementSource: String, Codable, Sendable {
    /// Read by the angler from a physical ruler, board or scale.
    case physical
    /// Produced by the camera. Never used in a rule comparison.
    case cameraEstimate
    /// Calculated from a formula. Never used in a rule comparison.
    case formula
}

public struct LengthReading: Hashable, Codable, Sendable {
    public var value: ExactDecimal
    public var unit: LengthUnit
    public var method: LengthMethod
    public var source: MeasurementSource
    /// Plus or minus, in the same unit. nil means the angler did not state one.
    public var uncertainty: ExactDecimal?

    public init(value: ExactDecimal, unit: LengthUnit, method: LengthMethod, source: MeasurementSource, uncertainty: ExactDecimal? = nil) {
        self.value = value
        self.unit = unit
        self.method = method
        self.source = source
        self.uncertainty = uncertainty
    }
    public var millimeters: Decimal { value.value * unit.millimeters }
    public var uncertaintyMillimeters: Decimal { (uncertainty?.value ?? 0) * unit.millimeters }
}

public struct WeightReading: Hashable, Codable, Sendable {
    public var value: ExactDecimal
    public var unit: WeightUnit
    public var source: MeasurementSource
    public var uncertainty: ExactDecimal?

    public init(value: ExactDecimal, unit: WeightUnit, source: MeasurementSource, uncertainty: ExactDecimal? = nil) {
        self.value = value
        self.unit = unit
        self.source = source
        self.uncertainty = uncertainty
    }
    public var grams: Decimal { value.value * unit.grams }
    public var uncertaintyGrams: Decimal { (uncertainty?.value ?? 0) * unit.grams }
}

/// A range with explicit edges. A missing edge means unbounded on that side.
public struct SizeRange: Hashable, Codable, Sendable {
    public var min: ExactDecimal?
    public var minInclusive: Bool?
    public var max: ExactDecimal?
    public var maxInclusive: Bool?

    public init(min: ExactDecimal? = nil, minInclusive: Bool? = nil, max: ExactDecimal? = nil, maxInclusive: Bool? = nil) {
        self.min = min
        self.minInclusive = minInclusive
        self.max = max
        self.maxInclusive = maxInclusive
    }

    /// `factor` converts this range's unit to the base unit that `value` is in.
    public func contains(_ value: Decimal, factor: Decimal) -> Bool {
        if let m = min {
            let edge = m.value * factor
            if value < edge || (value == edge && !(minInclusive ?? false)) { return false }
        }
        if let m = max {
            let edge = m.value * factor
            if value > edge || (value == edge && !(maxInclusive ?? false)) { return false }
        }
        return true
    }

    /// Edges without a stated inclusivity, and empty or backwards ranges, are data errors.
    public var problems: [String] {
        var out: [String] = []
        if min == nil && max == nil { out.append("range has no edge") }
        if min != nil && minInclusive == nil { out.append("min has no minInclusive") }
        if max != nil && maxInclusive == nil { out.append("max has no maxInclusive") }
        if let a = min, let b = max, a > b || (a == b && !((minInclusive ?? false) && (maxInclusive ?? false))) {
            out.append("range is empty")
        }
        if let a = min, a.value < 0 { out.append("min is negative") }
        if let b = max, b.value < 0 { out.append("max is negative") }
        return out
    }
}

extension Array where Element == SizeRange {
    /// Three-state test of a reading with a tolerance against a union of permitted ranges.
    /// nil means the reading's uncertainty crosses an edge, so the answer is not known.
    func contains(_ value: Decimal, plusMinus tolerance: Decimal, factor: Decimal) -> Bool? {
        let here = contains { $0.contains(value, factor: factor) }
        guard tolerance > 0 else { return here }
        let low = value - tolerance
        let high = value + tolerance
        var probes = [low, high]
        // Any edge that lies inside the tolerance band could flip the answer; test it and both sides of it.
        for range in self {
            for edge in [range.min, range.max].compactMap({ $0 }) {
                let e = edge.value * factor
                if e >= low && e <= high {
                    probes.append(e)
                    let step = tolerance / 1_000_000
                    if e - step >= low { probes.append(e - step) }
                    if e + step <= high { probes.append(e + step) }
                }
            }
        }
        return probes.allSatisfy { p in contains { $0.contains(p, factor: factor) } == here } ? here : nil
    }
}
