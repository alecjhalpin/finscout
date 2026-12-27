import FinScoutCore
import Foundation

/// Everything that ships as data. Each part loads on its own; a part that is missing or damaged is named, never papered over.
struct AppData: Sendable {
    var rules: RulePack?
    var species = SpeciesIndex([])
    var speciesSources: [Source] = []
    var access: AccessPack?
    /// Coastal piers and shore spots from DNR's accessible fishing list. Many stand beside a boat ramp the app already shows, so they are never merged with it.
    var coast: [AccessPoint] = []
    var liveAccess: LiveAccessRules?
    var stations: StationPack?
    var directory: OfficialDirectory?
    var resolver = LocationResolver(boundaries: StateBoundaries(outlines: []))
    var manifestVersion: String?
    /// File name to plain-language problem.
    var problems: [String: String] = [:]

    static let rulesFile = "rulepack-us-ga.json"
    static let speciesFile = "species.json"
    static let accessFile = "access-us-ga.json"
    static let stationsFile = "stations-us-ga.json"

    static func load(from directory: URL) -> AppData {
        let store = PackStore(directory: directory)
        var d = AppData()
        d.manifestVersion = store.manifest?.version
        func attempt<T>(_ file: String, _ body: () throws -> T) -> T? {
            do { return try body() } catch let e as PackError { d.problems[file] = e.message } catch { d.problems[file] = "\(file) could not be read." }
            return nil
        }
        // Production builds accept production data only.
        d.rules = attempt(rulesFile) { try store.loadRules(rulesFile) }.flatMap { $0.dataClass == .production ? $0 : nil }
        if let s = attempt(speciesFile, { try store.load(SpeciesPack.self, speciesFile) }), s.dataClass == .production {
            d.species = SpeciesIndex(s.taxa)
            d.speciesSources = s.sources
        }
        d.access = attempt(accessFile) { try store.load(AccessPack.self, accessFile) }.flatMap { $0.dataClass == .production ? $0 : nil }
        if let c = attempt("access-coast-us-ga.json", { try store.load(AccessPack.self, "access-coast-us-ga.json") }), c.dataClass == .production {
            d.coast = c.points
            d.access?.sources += c.sources
        }
        d.liveAccess = attempt("live-access-us-ga.json") { try store.load(LiveAccessRules.self, "live-access-us-ga.json") }
        d.stations = attempt(stationsFile) { try store.load(StationPack.self, stationsFile) }
        d.directory = attempt("official-directory.json") { try store.load(OfficialDirectory.self, "official-directory.json") }
        if let b = attempt("state-outlines.json", { try store.load(StateBoundaries.File.self, "state-outlines.json") }) {
            d.resolver = LocationResolver(boundaries: StateBoundaries(outlines: b.states))
        }
        return d
    }

    func jurisdictionName(_ id: String?) -> String? {
        guard let id else { return nil }
        return rules?.jurisdiction(id)?.name ?? directory?.state(id)?.name ?? id
    }
}
