import Foundation

public enum JournalFileError: Error, Hashable, Sendable {
    /// Written by a newer version of the app. It is left untouched.
    case newerVersion(Int)
    /// Neither the file nor its backup can be read. Both are kept.
    case unreadable
    case cannotWrite(String)
}

/// The journal on disk: one JSON file, replaced atomically, with the previous good version kept beside it.
public struct JournalFile: Sendable {
    public typealias Migration = @Sendable (inout [String: Any]) throws -> Void
    public let url: URL
    /// `migrations[n]` upgrades schema n to n + 1.
    let migrations: [Int: Migration]
    let targetSchema: Int

    public init(url: URL) { self.init(url: url, migrations: [:], targetSchema: Journal.currentSchema) }
    init(url: URL, migrations: [Int: Migration], targetSchema: Int) { self.url = url; self.migrations = migrations; self.targetSchema = targetSchema }

    public var backupURL: URL { url.appendingPathExtension("backup") }

    public struct LoadResult: Sendable {
        public var journal: Journal
        /// The main file was damaged and the previous version was used.
        public var recoveredFromBackup: Bool
    }

    public func load() throws -> LoadResult {
        let fm = FileManager.default
        guard fm.fileExists(atPath: url.path) || fm.fileExists(atPath: backupURL.path) else { return LoadResult(journal: Journal(), recoveredFromBackup: false) }
        do { return LoadResult(journal: try read(url), recoveredFromBackup: false) } catch let e as JournalFileError {
            if case .newerVersion = e { throw e }
        } catch {}
        do {
            let j = try read(backupURL)
            // Keep the damaged file for support rather than overwriting it on the next save.
            let aside = url.appendingPathExtension("damaged")
            try? fm.removeItem(at: aside)
            try? fm.moveItem(at: url, to: aside)
            return LoadResult(journal: j, recoveredFromBackup: true)
        } catch let e as JournalFileError {
            throw e
        } catch { throw JournalFileError.unreadable }
    }

    private func read(_ u: URL) throws -> Journal {
        let data = try Data(contentsOf: u)
        guard var object = try JSONSerialization.jsonObject(with: data) as? [String: Any], let found = object["schemaVersion"] as? Int else { throw JournalFileError.unreadable }
        if found > targetSchema { throw JournalFileError.newerVersion(found) }
        guard found < targetSchema else { return try FinScoutJSON.decoder().decode(Journal.self, from: data) }
        for v in found..<targetSchema {
            guard let step = migrations[v] else { throw JournalFileError.unreadable }
            try step(&object)
            object["schemaVersion"] = v + 1
        }
        return try FinScoutJSON.decoder().decode(Journal.self, from: JSONSerialization.data(withJSONObject: object))
    }

    public func save(_ journal: Journal) throws {
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let data = try FinScoutJSON.encoder(pretty: false).encode(journal)
            if let current = try? Data(contentsOf: url), (try? read(url)) != nil { try current.write(to: backupURL, options: .atomic) }
            try data.write(to: url, options: .atomic)
        } catch { throw JournalFileError.cannotWrite(String(describing: error)) }
    }

    public func deleteAll() throws {
        for u in [url, backupURL, url.appendingPathExtension("damaged")] where FileManager.default.fileExists(atPath: u.path) { try FileManager.default.removeItem(at: u) }
    }
}
