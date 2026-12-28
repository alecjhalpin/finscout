import Foundation

public struct CSVExport: Sendable {
    /// Off by default. A fishing spot is private until the angler decides otherwise.
    public var includesLocation = false
    /// Off by default too: a note can name the spot.
    public var includesNotes = false
    public init(includesLocation: Bool = false, includesNotes: Bool = false) { self.includesLocation = includesLocation; self.includesNotes = includesNotes }

    static func cell(_ s: String) -> String {
        // A leading =, +, - or @ would run as a formula when the file opens in a spreadsheet.
        var v = s
        if let f = v.first, "=+-@\t\r".contains(f) { v = "'" + v }
        return v.contains(where: { ",\"\n\r".contains($0) }) ? "\"" + v.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : v
    }

    public func csv(_ catches: [CatchRecord]) -> String {
        var header = ["Caught at", "Time zone", "Species", "Taxon ID", "Length", "Length unit", "Length method", "Length source", "Weight", "Weight unit", "Weight source", "Kept or released", "Bait", "Technique"]
        if includesNotes { header.append("Notes") }
        if includesLocation { header += ["State or area", "Water", "Latitude", "Longitude"] }
        let f = ISO8601DateFormatter()
        var rows = [header.joined(separator: ",")]
        for c in catches.sorted(by: { $0.caughtAt < $1.caughtAt }) {
            f.timeZone = c.timeZone
            var r = [f.string(from: c.caughtAt), c.timeZoneID, c.speciesName ?? "", c.taxonID ?? "",
                     c.length?.value.description ?? "", c.length?.unit.rawValue ?? "", c.length?.method.title ?? "", c.length.map { $0.source == .physical ? "measured" : "estimated" } ?? "",
                     c.weight?.value.description ?? "", c.weight?.unit.rawValue ?? "", c.weight.map { $0.source == .physical ? "measured" : "estimated" } ?? "",
                     c.disposition.title, c.bait ?? "", c.technique ?? ""].map(Self.cell)
            if includesNotes { r.append(Self.cell(c.notes ?? "")) }
            if includesLocation {
                r += [Self.cell(c.place.jurisdictionID ?? ""), Self.cell(c.place.name ?? "")]
                // Numbers this method formats itself, so the formula guard would only damage them.
                r += [c.place.fix.map { String($0.coordinate.latitude) } ?? "", c.place.fix.map { String($0.coordinate.longitude) } ?? ""]
            }
            rows.append(r.joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }
}
