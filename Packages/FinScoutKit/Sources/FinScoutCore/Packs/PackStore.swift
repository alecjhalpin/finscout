import Foundation

/// Lists every data file in a build or download with its hash. A file that does not match is refused.
public struct PackManifest: Codable, Hashable, Sendable {
    public struct Entry: Codable, Hashable, Sendable { public var file: String; public var sha256: String; public var bytes: Int }
    public var schemaVersion: Int
    public var version: String
    public var files: [Entry]
    public init(schemaVersion: Int = 1, version: String, files: [Entry]) { self.schemaVersion = schemaVersion; self.version = version; self.files = files }
}

public enum PackError: Error, Hashable, Sendable {
    case missing(String), notListed(String), hashMismatch(String), unreadable(String, String), invalid(String, [String])
    public var message: String {
        switch self {
        case .missing(let f): return "\(f) is not in this version of the app."
        case .notListed(let f): return "\(f) is not listed in the data manifest."
        case .hashMismatch(let f): return "\(f) did not pass its integrity check and was not used."
        case .unreadable(let f, _): return "\(f) could not be read."
        case .invalid(let f, _): return "\(f) failed validation and was not used."
        }
    }
}

public struct PackStore: Sendable {
    public let directory: URL
    public let manifest: PackManifest?
    public init(directory: URL) {
        self.directory = directory
        manifest = (try? Data(contentsOf: directory.appendingPathComponent("data-manifest.json"))).flatMap { try? FinScoutJSON.decoder().decode(PackManifest.self, from: $0) }
    }

    public func load<T: Decodable>(_ type: T.Type, _ file: String) throws -> T {
        let url = directory.appendingPathComponent(file)
        guard let data = try? Data(contentsOf: url) else { throw PackError.missing(file) }
        guard let entry = manifest?.files.first(where: { $0.file == file }) else { throw PackError.notListed(file) }
        guard entry.bytes == data.count, entry.sha256 == SHA256Digest.hex(data) else { throw PackError.hashMismatch(file) }
        do { return try FinScoutJSON.decoder().decode(T.self, from: data) } catch { throw PackError.unreadable(file, String(describing: error)) }
    }

    public func loadRules(_ file: String) throws -> RulePack {
        let pack = try load(RulePack.self, file)
        let errors = RulePackValidator().validate(pack).filter { $0.severity == .error }
        guard errors.isEmpty else { throw PackError.invalid(file, errors.map(\.description)) }
        return pack
    }
}
