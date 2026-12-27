import Foundation

public struct Taxon: Codable, Hashable, Sendable, Identifiable {
    public struct LookAlike: Codable, Hashable, Sendable {
        public var taxonID: TaxonID
        public var distinguishing: String
        public init(taxonID: TaxonID, distinguishing: String) { self.taxonID = taxonID; self.distinguishing = distinguishing }
    }
    public struct TypicalLength: Codable, Hashable, Sendable {
        public var minInches: Double?
        public var maxInches: Double?
        public var note: String?
    }
    public struct Status: Codable, Hashable, Sendable {
        public enum Kind: String, Codable, Sendable { case native, introduced, invasive, protected }
        public var jurisdictionID: String
        public var status: Kind
        public var sourceID: String?
    }
    public struct Image: Codable, Hashable, Sendable {
        public var file: String
        public var caption: String?
        public var creator: String
        public var licence: String
        public var licenceURL: String?
        public var sourceURL: String?
        public var modifications: String?
        public var isPrimary: Bool?
    }

    public var id: TaxonID
    public var scientificName: String
    public var commonNames: [String]
    public var aliases: [String]
    public var synonyms: [String]
    public var family: String?
    public var familyCommonName: String?
    public var waterClasses: [WaterClass]
    public var idClues: [String]
    public var lookAlikes: [LookAlike]
    public var typicalLength: TypicalLength?
    public var habitat: String?
    public var range: String?
    public var handlingNotes: String?
    /// A caution about the name or legal standing, such as a listing that is only proposed.
    public var taxonNote: String?
    public var statuses: [Status]
    public var images: [Image]
    public var sourceIDs: [String]

    public init(id: TaxonID, scientificName: String, commonNames: [String], aliases: [String] = [], synonyms: [String] = [], family: String? = nil, familyCommonName: String? = nil, waterClasses: [WaterClass] = [], idClues: [String] = [], lookAlikes: [LookAlike] = [], habitat: String? = nil, range: String? = nil, handlingNotes: String? = nil) {
        self.id = id; self.scientificName = scientificName; self.commonNames = commonNames; self.aliases = aliases
        self.synonyms = synonyms; self.family = family; self.familyCommonName = familyCommonName; self.waterClasses = waterClasses
        self.idClues = idClues; self.lookAlikes = lookAlikes; self.typicalLength = nil; self.habitat = habitat; self.range = range
        self.handlingNotes = handlingNotes; self.taxonNote = nil; self.statuses = []; self.images = []; self.sourceIDs = []
    }

    enum CodingKeys: String, CodingKey {
        case id, scientificName, commonNames, aliases, synonyms, family, familyCommonName, waterClasses, idClues, lookAlikes, typicalLength, habitat, range, handlingNotes, taxonNote, statuses, images, sourceIDs
    }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        scientificName = try c.decode(String.self, forKey: .scientificName)
        commonNames = try c.list(.commonNames)
        aliases = try c.list(.aliases)
        synonyms = try c.list(.synonyms)
        family = try c.decodeIfPresent(String.self, forKey: .family)
        familyCommonName = try c.decodeIfPresent(String.self, forKey: .familyCommonName)
        waterClasses = try c.list(.waterClasses)
        idClues = try c.list(.idClues)
        lookAlikes = try c.list(.lookAlikes)
        typicalLength = try c.decodeIfPresent(TypicalLength.self, forKey: .typicalLength)
        habitat = try c.decodeIfPresent(String.self, forKey: .habitat)
        range = try c.decodeIfPresent(String.self, forKey: .range)
        handlingNotes = try c.decodeIfPresent(String.self, forKey: .handlingNotes)
        taxonNote = try c.decodeIfPresent(String.self, forKey: .taxonNote)
        statuses = try c.list(.statuses)
        images = try c.list(.images)
        sourceIDs = try c.list(.sourceIDs)
    }
    public var name: String { commonNames.first ?? scientificName }
    public var primaryImage: Image? { images.first { $0.isPrimary == true } ?? images.first }
}

public struct SpeciesPack: Codable, Hashable, Sendable {
    public var schemaVersion: Int
    public var version: String
    public var dataClass: DataClass
    public var sources: [Source]
    public var taxa: [Taxon]
    public init(schemaVersion: Int = 1, version: String, dataClass: DataClass, sources: [Source] = [], taxa: [Taxon]) {
        self.schemaVersion = schemaVersion; self.version = version; self.dataClass = dataClass; self.sources = sources; self.taxa = taxa
    }
    enum CodingKeys: String, CodingKey { case schemaVersion, version, dataClass, sources, taxa }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        version = try c.decode(String.self, forKey: .version)
        dataClass = try c.decode(DataClass.self, forKey: .dataClass)
        sources = try c.list(.sources)
        taxa = try c.list(.taxa)
    }
}

/// Offline species lookup. Needs no model and no network.
public struct SpeciesIndex: Sendable {
    public let taxa: [Taxon]
    private let byID: [TaxonID: Taxon]
    private let terms: [(taxon: Int, text: String, weight: Int)]

    public init(_ taxa: [Taxon]) {
        self.taxa = taxa.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        byID = Dictionary(taxa.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var t: [(Int, String, Int)] = []
        for (i, x) in self.taxa.enumerated() {
            for (n, name) in x.commonNames.enumerated() { t.append((i, Self.fold(name), n == 0 ? 0 : 1)) }
            for a in x.aliases { t.append((i, Self.fold(a), 1)) }
            for s in [x.scientificName] + x.synonyms { t.append((i, Self.fold(s), 2)) }
        }
        terms = t.map { (taxon: $0.0, text: $0.1, weight: $0.2) }
    }

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en_US"))
            .map { $0.isLetter || $0.isNumber ? String($0) : " " }.joined().split(separator: " ").joined(separator: " ")
    }

    public func taxon(_ id: TaxonID) -> Taxon? { byID[id] }

    /// Every query word must start a word in one of the species' names. Best matches first.
    public func search(_ query: String, water: WaterClass? = nil) -> [Taxon] {
        let q = Self.fold(query)
        let pool = { (t: Taxon) in water == nil || t.waterClasses.isEmpty || t.waterClasses.contains(water!) }
        guard !q.isEmpty else { return taxa.filter(pool) }
        let words = q.split(separator: " ")
        var best: [Int: Int] = [:]
        for term in terms {
            let parts = term.text.split(separator: " ")
            guard words.allSatisfy({ w in parts.contains { $0.hasPrefix(w) } }) else { continue }
            let score = term.weight * 10 + (term.text == q ? 0 : term.text.hasPrefix(q) ? 1 : 2)
            best[term.taxon] = min(best[term.taxon] ?? .max, score)
        }
        return best.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.map { taxa[$0.key] }.filter(pool)
    }
}
