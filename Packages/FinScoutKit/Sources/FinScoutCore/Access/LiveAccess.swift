import Foundation

/// How to read a state agency's public map layer on the device. The rules ship with the app; the agency's data never does.
public struct LiveAccessRules: Codable, Sendable {
    /// Column to pattern. Every pattern must be found; a column that starts with "!" must not match.
    public typealias Condition = [String: String]
    public struct SourceInfo: Codable, Sendable { public var id: String; public var authority: String; public var title: String; public var officialURL: String; public var rights: String? }
    struct Drop: Codable, Sendable { var `if`: Condition; var why: String }
    struct Water: Codable, Sendable { var `if`: Condition; var classes: [WaterClass] }
    struct Permit: Codable, Sendable { var `if`: Condition; var required: TriState; var description: String? }
    struct Facts: Codable, Sendable { struct Values: Codable, Sendable { var officialURL: String?; var hours: String? }; var `if`: Condition; var set: Values }
    struct Note: Codable, Sendable { var field: String; var prefix: String?; var suffix: String?; var match: String?; var skip: String? }
    public struct Closures: Codable, Sendable {
        struct Item: Codable, Sendable { var match: String; var county: String?; var operation: AccessPoint.Operation; var note: String }
        public var url: String
        public var comparedAt: Date
        /// How many days a comparison with the agency's closures page supports the word "open". A proposed setting.
        var openValidDays: Int?
        var trust: TimeInterval { Double(openValidDays ?? 7) * 86_400 }
        var items: [Item]
    }
    var schemaVersion: Int
    public var version: String
    public var source: SourceInfo
    public var queryURL: String
    var requiredFields: [String]
    var minimumPlausibleRows: Int
    var bounds: GeoBounds
    var restrictedText: String
    var fields: [String: Field]
    var kindFlags: [String: AccessPoint.Kind]
    var dropIf: [Drop]
    var publicIf: [Condition]
    var openIf: Condition
    var seasonalIf: Condition
    var waterClassIf: [Water]
    var agencyNames: [String: String?]
    var officialHosts: String
    var notes: [Note]
    var permitIf: [Permit]
    var factsIf: [Facts]
    var taxonFlags: [String: TaxonID]
    public var closures: Closures

    /// Most entries name one column; some hold a list.
    enum Field: Codable, Sendable {
        case one(String), many([String])
        init(from d: Decoder) throws { let c = try d.singleValueContainer(); if let s = try? c.decode(String.self) { self = .one(s) } else { self = .many(try c.decode([String].self)) } }
        func encode(to e: Encoder) throws { var c = e.singleValueContainer(); switch self { case .one(let s): try c.encode(s); case .many(let m): try c.encode(m) } }
        var name: String? { if case .one(let s) = self { s } else { nil } }
    }

}

/// The small file the app refreshes between releases. It can change closures and switch the source off, and nothing else:
/// in particular it cannot change which service is asked or which places count as public.
public struct LiveAccessUpdate: Codable, Sendable {
    var schemaVersion: Int
    var sourceEnabled: Bool
    var closures: LiveAccessRules.Closures
    public static let url = URL(string: "https://raw.githubusercontent.com/alecjhalpin/finscout/main/remote/access-updates-us-ga.json")!

    static func parse(_ data: Data, replacing old: LiveAccessRules.Closures, now: Date) throws -> LiveAccessUpdate {
        let u = try FinScoutJSON.decoder().decode(LiveAccessUpdate.self, from: data)
        guard u.schemaVersion == 1, u.closures.url == old.url, u.closures.items.count <= 500,
              u.closures.comparedAt <= now.addingTimeInterval(300),
              u.closures.items.allSatisfy({ $0.match.count <= 300 && !$0.match.isEmpty && (try? NSRegularExpression(pattern: $0.match)) != nil && $0.note.count <= 500 }) else { throw ProviderError.unreadable("access update") }
        return u
    }
}

public struct LiveAccessPage: Sendable {
    public var rows: Int
    public var points: [AccessPoint]
    public var hasMore: Bool
}

public struct LiveAccessParser: Sendable {
    public let rules: LiveAccessRules
    public init(_ rules: LiveAccessRules) { self.rules = rules }

    public func url(offset: Int) -> URL? {
        guard var c = URLComponents(string: rules.queryURL) else { return nil }
        // Edits the encoded text so the provider's own encoding is not disturbed.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "resultOffset=0", with: "resultOffset=\(offset)")
        return c.url
    }

    private static func found(_ pattern: String, in text: String) -> Bool {
        guard let r = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return false }
        return r.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }

    private struct Row {
        var values: [String: String]
        func matches(_ c: LiveAccessRules.Condition) -> Bool {
            c.allSatisfy { key, pattern in
                key.hasPrefix("!") ? !LiveAccessParser.found(pattern, in: values[String(key.dropFirst())] ?? "") : LiveAccessParser.found(pattern, in: values[key] ?? "")
            }
        }
        func flag(_ key: String?) -> TriState {
            switch key.flatMap({ values[$0] })?.trimmingCharacters(in: .whitespaces).uppercased() { case "Y": .yes; case "N": .no; default: .unknown }
        }
        func text(_ key: String?) -> String? {
            guard let t = key.flatMap({ values[$0] })?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
            return t
        }
    }

    /// `now` decides whether the closure comparison is recent enough to call anything open.
    public func parse(_ data: Data, isFirstPage: Bool = true, now: Date) throws -> LiveAccessPage {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ProviderError.unreadable("access response") }
        // This service reports errors with HTTP 200.
        if let e = root["error"] as? [String: Any] { throw (e["code"] as? Int) == 429 ? ProviderError.rateLimited : ProviderError.server(e["code"] as? Int ?? 0) }
        guard let features = root["features"] as? [[String: Any]] else { throw ProviderError.unreadable("access response has no features") }
        let more = root["exceededTransferLimit"] as? Bool ?? false
        if isFirstPage {
            guard features.count >= rules.minimumPlausibleRows || more else { throw ProviderError.unreadable("access response is too short") }
            let columns = Set((features.first?["attributes"] as? [String: Any] ?? [:]).keys)
            guard rules.requiredFields.allSatisfy(columns.contains) else { throw ProviderError.unreadable("access response lost a column") }
        }
        return LiveAccessPage(rows: features.count, points: features.compactMap { point($0, now: now) }, hasMore: more && !features.isEmpty)
    }

    private func point(_ feature: [String: Any], now: Date) -> AccessPoint? {
        guard let attributes = feature["attributes"] as? [String: Any], let g = feature["geometry"] as? [String: Any],
              let lon = (g["x"] as? NSNumber)?.doubleValue, let lat = (g["y"] as? NSNumber)?.doubleValue,
              lat >= rules.bounds.minLat, lat <= rules.bounds.maxLat, lon >= rules.bounds.minLon, lon <= rules.bounds.maxLon else { return nil }
        let row = Row(values: attributes.compactMapValues { $0 is NSNull ? nil : "\($0)" })
        func column(_ f: String) -> String? { rules.fields[f]?.name }
        guard !rules.dropIf.contains(where: { row.matches($0.if) }), let name = row.text(column("name")), let id = row.text(column("id")) else { return nil }
        let kinds = AccessPoint.Kind.allCases.filter { k in rules.kindFlags.contains { $0.value == k && row.flag($0.key) == .yes } }
        guard !kinds.isEmpty else { return nil }

        let access: AccessPoint.Access = Self.found(rules.restrictedText, in: row.text(column("accessText")) ?? "") ? .restricted : (rules.publicIf.contains(where: row.matches) ? .public : .unknown)
        let status = row.text(column("operationText"))?.lowercased() ?? ""
        var operation: AccessPoint.Operation = status.contains("clos") ? .closed : (status == "open" && row.matches(rules.openIf) ? .open : .unknown)
        if operation != .closed && row.matches(rules.seasonalIf) { operation = .seasonal }

        let agencyCode = row.text(column("managingAgency"))
        let agency: String? = agencyCode.flatMap { code in if let known = rules.agencyNames[code] { known } else { code } }
        let amenities = AccessPoint.Amenities(parking: row.flag(column("parking")), restrooms: row.flag(column("restrooms")), wheelchairAccessible: .unknown, lighting: .unknown, fishCleaning: .unknown)
        var p = AccessPoint(id: "ga-dnr-" + id, sourceID: rules.source.id, name: name, kinds: kinds, waterClasses: rules.waterClassIf.first { row.matches($0.if) }?.classes ?? [],
                            waterbodyName: row.text(column("waterbodyName")), latitude: lat, longitude: lon, access: access, operation: operation, managingAgency: agency,
                            county: row.text(column("county")), amenities: amenities, fee: row.flag(column("fee")), verification: access == .public ? .verified : .pendingReview)
        p.sourceFeatureID = id
        p.state = "GA"
        if let permit = rules.permitIf.first(where: { row.matches($0.if) }) { p.permitRequired = permit.required; p.permitDescription = permit.description }
        p.officialURL = rules.source.officialURL
        if let link = row.text(column("officialURL")), let u = URL(string: link), u.scheme?.lowercased() == "https", let host = u.host, Self.found(rules.officialHosts, in: host) { p.officialURL = link }
        for f in rules.factsIf where row.matches(f.if) { p.officialURL = f.set.officialURL ?? p.officialURL; p.hours = f.set.hours ?? p.hours }
        p.targetTaxonIDs = rules.taxonFlags.filter { row.flag($0.key) == .yes }.map(\.value).sorted()

        var notes = rules.notes.compactMap { n -> String? in
            guard let t = row.text(n.field) else { return nil }
            if let s = n.skip, Self.found(s, in: t) { return nil }
            if let m = n.match, !Self.found(m, in: t) { return nil }
            return (n.prefix ?? "") + t + (n.suffix ?? "")
        }
        // Last, so a posted closure beats the layer's own "Open".
        for c in rules.closures.items where Self.found(c.match, in: "\(name) \(p.waterbodyName ?? "")") {
            if let county = c.county, county.lowercased() != p.county?.lowercased() { continue }
            p.operation = c.operation
            notes.append("\(c.note) Source: \(rules.closures.url)")
        }
        p.notes = notes.isEmpty ? nil : notes.joined(separator: " ")
        let age = now.timeIntervalSince(rules.closures.comparedAt)
        if p.operation == .open && (age < -300 || age > rules.closures.trust) { p.operation = .unknown }
        return p
    }

    /// Dates every point by the last successful answer. After 30 days a point no longer reads as verified.
    public static func dated(_ points: [AccessPoint], fetchedAt: Date) -> [AccessPoint] {
        let refresh = CalendarDate(fetchedAt.addingTimeInterval(30 * 86_400), in: TimeZone(identifier: "UTC")!)
        return points.map { var p = $0; p.lastCheckedAt = fetchedAt; p.refreshBy = refresh; return p }
    }

    /// One pin per place. The bundled record keeps its identity; bad news from either side wins.
    public static func join(bundled: [AccessPoint], live: [AccessPoint]) -> [AccessPoint] {
        func words(_ s: String) -> Set<Substring> { Set(SpeciesIndex.fold(s).split(separator: " ")) }
        var used = Set<String>()
        let merged = bundled.map { b -> AccessPoint in
            let here = Coordinate(latitude: b.latitude, longitude: b.longitude)
            let bWords = words(b.name)
            let hit = live.filter { !used.contains($0.id) && !Set($0.kinds).isDisjoint(with: b.kinds) && abs($0.latitude - b.latitude) < 0.001 }.compactMap { l -> (AccessPoint, Double)? in
                let d = here.meters(to: Coordinate(latitude: l.latitude, longitude: l.longitude))
                let lWords = words(l.name)
                let overlap = Double(bWords.intersection(lWords).count) / Double(max(1, min(bWords.count, lWords.count)))
                return d <= 25 || (d <= 75 && overlap >= 0.75) ? (l, d) : nil
            }.min { $0.1 < $1.1 }?.0
            guard let l = hit else { return b }
            used.insert(l.id)
            var m = b
            m.mergedFrom.append(.init(sourceID: l.sourceID, sourceFeatureID: l.sourceFeatureID))
            m.kinds = AccessPoint.Kind.allCases.filter { b.kinds.contains($0) || l.kinds.contains($0) }
            if l.operation == .closed { m.operation = .closed }
            if l.access == .restricted { m.access = .restricted }
            if b.verification != .verified && l.verification == .verified && l.access == .public && b.access != .restricted {
                m.access = .public; m.verification = .verified; m.lastCheckedAt = l.lastCheckedAt; m.refreshBy = l.refreshBy
            }
            if m.targetTaxonIDs.isEmpty { m.targetTaxonIDs = l.targetTaxonIDs }
            m.notes = [b.notes, l.notes].compactMap { $0 }.joined(separator: " ")
            if m.notes?.isEmpty == true { m.notes = nil }
            return m
        }
        return merged + live.filter { !used.contains($0.id) }
    }
}

public struct LiveAccessService: Sendable {
    public let loader: CachedLoader
    public let rules: LiveAccessRules
    public init(loader: CachedLoader, rules: LiveAccessRules) { self.loader = loader; self.rules = rules }
    static let policy = FreshnessPolicy(refreshAfter: 86_400, staleAfter: 30 * 86_400)

    /// The newer of the bundled and the refreshed closures. nil when the source has been switched off.
    public func currentRules(force: Bool = false) async throws -> LiveAccessRules? {
        let now = loader.now()
        let bundled = rules.closures
        let state = try await loader.load(LiveAccessUpdate.url, policy: FreshnessPolicy(refreshAfter: 43_200, staleAfter: bundled.trust), force: force) { try LiveAccessUpdate.parse($0, replacing: bundled, now: now) }
        guard let u = state.value else { return rules }
        guard u.sourceEnabled else { return nil }
        var r = rules
        if u.closures.comparedAt > bundled.comparedAt {
            r.closures = u.closures
            // An update may shorten the trust period, never lengthen it.
            r.closures.openValidDays = min(u.closures.openValidDays ?? .max, bundled.openValidDays ?? 7)
        }
        return r
    }

    /// The whole state in one request. The angler's position is never part of it.
    public func load(force: Bool = false) async throws -> LoadState<[AccessPoint]> {
        guard let current = try await currentRules(force: force) else { return .unavailable("Georgia DNR places are switched off in FinScout for now.") }
        let parser = LiveAccessParser(current)
        var points: [AccessPoint] = []
        var offset = 0
        var fetchedAt: Date?
        var problem: ProviderError?
        for page in 0..<10 {
            guard let url = parser.url(offset: offset) else { return .unavailable("The access service address is not valid.") }
            let now = loader.now()
            let state = try await loader.load(url, policy: Self.policy, force: force) { try parser.parse($0, isFirstPage: page == 0, now: now) }
            let f: Fetched<LiveAccessPage>
            switch state {
            case .loaded(let x, _): f = x
            case .failed(let e, let last):
                guard let last else { return .failed(e, last: nil) }
                f = last; problem = e
            case .unavailable(let m): return .unavailable(m)
            case .idle, .loading: return .idle
            }
            points += f.value.points
            fetchedAt = min(fetchedAt ?? f.fetchedAt, f.fetchedAt)
            offset += f.value.rows
            if !f.value.hasMore { break }
        }
        guard let at = fetchedAt else { return .idle }
        let result = Fetched(value: LiveAccessParser.dated(points, fetchedAt: at), fetchedAt: at)
        if let problem { return .failed(problem, last: result) }
        return .loaded(result, isStale: loader.isStale(result, Self.policy))
    }
}
