import FinScoutCore
import Foundation

/// Checks data packs the same way the app does. Exit code 1 means the app would refuse a file.
/// Usage: packcheck <folder with *.json>            validate everything
///        packcheck review <rulepack.json> [ruleset] print a sheet for a person to compare with the source
func fail(_ m: String) -> Never { FileHandle.standardError.write(Data((m + "\n").utf8)); exit(2) }
let args = Array(CommandLine.arguments.dropFirst())
guard let first = args.first else { fail("usage: packcheck <folder> | packcheck review <rulepack.json> [ruleset]") }
func decode<T: Decodable>(_ t: T.Type, _ u: URL) throws -> T { try FinScoutJSON.decoder().decode(t, from: Data(contentsOf: u)) }

if first == "review" {
    guard args.count > 1 else { fail("review needs a rule pack") }
    let pack = try decode(RulePack.self, URL(fileURLWithPath: args[1]))
    let e = RuleEvaluator(environment: .production)
    for set in pack.ruleSets where args.count < 3 || set.id == args[2] {
        print("# \(set.name) (\(set.id), \(set.status.rawValue))\n")
        print("| OK? | Species | Rule | Where | Dates and conditions | Source and place | Notes |\n|---|---|---|---|---|---|---|")
        for r in set.rules {
            let taxa = r.taxa.isEveryFish ? "Every fish" : (r.taxa.groupIDs.map { g in pack.taxonGroups.first { $0.id == g }?.name ?? g } + r.taxa.taxonIDs).joined(separator: ", ")
            let place = (r.waterScope.waterbodyIDs.map { pack.waterbody($0)?.name ?? $0 } + r.waterScope.waterClasses.map(\.title) + [r.waterScope.areaDescription].compactMap { $0 }).joined(separator: ", ")
            let when = [r.effectiveStart.map { "from \($0)" }, r.effectiveEnd.map { "to \($0)" }].compactMap { $0 } + r.conditions.map(\.question)
            let s = pack.source(r.sourceID)
            let cells = ["[ ]", taxa, "\(r.type.title): \(e.describe(r))", place.isEmpty ? "All waters" : place, when.joined(separator: "; "), "[\(s?.title ?? r.sourceID)](\(s?.officialURL ?? "")) \(r.locator ?? "")", r.notes ?? ""]
            print("| " + cells.map { $0.replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: "\n", with: " ") }.joined(separator: " | ") + " |")
        }
        print("")
    }
    exit(0)
}

let folder = URL(fileURLWithPath: first)
let names = try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }.sorted()
var errors = 0
var known: Set<TaxonID>?
do { if names.contains("species.json") {
    let s = try decode(SpeciesPack.self, folder.appendingPathComponent("species.json"))
    known = Set(s.taxa.map(\.id))
    print("species.json: \(s.taxa.count) species, \(s.taxa.filter { !$0.images.isEmpty }.count) with images")
    if known!.count != s.taxa.count { errors += 1; print("  error: duplicate species id") }
    for t in s.taxa { for l in t.lookAlikes where !known!.contains(l.taxonID) { print("  warning: \(t.id) look-alike \(l.taxonID) has no record") } }
} } catch { errors += 1; print("species.json: \(error)") }
for n in names {
    let u = folder.appendingPathComponent(n)
    do {
        if n.hasPrefix("rulepack") {
            let p = try decode(RulePack.self, u)
            let problems = RulePackValidator().validate(p, knownTaxa: known)
            errors += problems.filter { $0.severity == .error }.count
            print("\(n): \(p.ruleSets.flatMap(\.rules).count) rules, \(p.waterbodies.count) waterbodies, \(p.sources.count) sources, \(problems.count) problems")
            for x in problems { print("  \(x)") }
        } else if n.hasPrefix("access") {
            let p = try decode(AccessPack.self, u)
            let ids = Set(p.sources.map(\.id))
            let bad = p.points.filter { !ids.contains($0.sourceID) }
            if Set(p.points.map(\.id)).count != p.points.count || !bad.isEmpty { errors += 1; print("  error: duplicate ids or unknown sources") }
            let today = CalendarDate(Date(), in: .current)
            print("\(n): \(p.points.count) points,", Dictionary(grouping: p.points, by: { $0.standing(on: today).rawValue }).mapValues(\.count))
        } else if n.hasPrefix("stations") {
            print("\(n): \(try decode(StationPack.self, u).stations.count) stations")
        } else if n == "official-directory.json" {
            print("\(n): \(try decode(OfficialDirectory.self, u).states.count) states")
        } else if n == "state-outlines.json" {
            print("\(n): \(try decode(StateBoundaries.File.self, u).states.count) outlines")
        }
    } catch { errors += 1; print("\(n): \(error)") }
}
exit(errors == 0 ? 0 : 1)
