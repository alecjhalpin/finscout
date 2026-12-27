import FinScoutCore
import Foundation
import Observation
import SwiftUI

enum AppTab: String, Hashable, CaseIterable { case explore, forecast, scan, journal, profile }

struct Preferences: Codable, Equatable {
    var usesMetric = false
    var homeJurisdictionID: String?
    var hasSeenIntro = false
    /// Attaches the current position to a new catch. Off until the angler turns it on.
    var attachesLocation = false
    var forecastPlace: SavedPlace?
}

struct SavedPlace: Codable, Hashable, Identifiable {
    var name: String
    var coordinate: Coordinate
    var id: String { "\(name)\(coordinate.latitude)\(coordinate.longitude)" }
}

@MainActor @Observable
final class AppModel {
    var tab: AppTab = .explore
    let data: AppData
    let identifier: any FishIdentifying
    let evaluator: RuleEvaluator
    let conditions: ConditionsService
    let responseCache: ResponseCache
    let photos: PhotoStore
    let location: LocationService
    let isDemo: Bool
    /// The clock. Fixed in demo mode so screenshots do not change from day to day.
    let now: () -> Date

    private(set) var journal = Journal()
    private(set) var journalProblem: String?
    private(set) var journalIsReadOnly = false
    private(set) var recentlyDeleted: CatchRecord?
    private let file: JournalFile
    private let writer = JournalWriter()

    var preferences: Preferences {
        didSet { if preferences != oldValue, let d = try? JSONEncoder().encode(preferences) { defaults.set(d, forKey: "preferences") } }
    }
    private let defaults: UserDefaults

    init(data: AppData, identifier: any FishIdentifying, evaluator: RuleEvaluator, fetcher: any HTTPFetching, directory: URL, defaults: UserDefaults, isDemo: Bool, now: @escaping @Sendable () -> Date = { Date() }) {
        self.data = data
        self.identifier = identifier
        self.evaluator = evaluator
        self.isDemo = isDemo
        self.now = now
        self.defaults = defaults
        responseCache = ResponseCache(directory: directory.appending(path: "ProviderCache"))
        conditions = ConditionsService(loader: CachedLoader(fetcher: fetcher, cache: responseCache, now: now))
        photos = PhotoStore(directory: directory.appending(path: "Photos"))
        location = LocationService()
        file = JournalFile(url: directory.appending(path: "journal.json"))
        preferences = defaults.data(forKey: "preferences").flatMap { try? JSONDecoder().decode(Preferences.self, from: $0) } ?? Preferences()
        do {
            let r = try file.load()
            journal = r.journal
            if r.recoveredFromBackup { journalProblem = "The journal file was damaged, so FinScout restored the previous saved version. The last change may be missing." }
        } catch JournalFileError.newerVersion {
            journalIsReadOnly = true
            journalProblem = "This journal was saved by a newer version of FinScout. Update the app to use it. Nothing has been changed."
        } catch {
            journalIsReadOnly = true
            journalProblem = "The journal could not be read. The files were left as they are, and new changes will not be saved."
        }
    }

    /// The only way the journal changes. Saves after every edit.
    func edit(_ change: (inout Journal) -> Void) {
        guard !journalIsReadOnly else { return }
        change(&journal)
        let snapshot = journal
        Task {
            if let problem = await writer.save(snapshot, to: file) { journalProblem = problem }
        }
    }

    func save(_ draft: CatchDraft, evaluation: Evaluation?) {
        let record = draft.record(now: now(), evaluation: evaluation)
        edit { j in
            if j.catches.contains(where: { $0.id == record.id }) { j.update(record, at: now()) } else { j.add(record) }
        }
    }

    func deleteCatch(_ id: UUID) {
        discardDeleted()
        edit { recentlyDeleted = $0.deleteCatch(id) }
    }
    func undoDelete() {
        guard let c = recentlyDeleted else { return }
        recentlyDeleted = nil
        edit { $0.add(c) }
    }
    /// Photos go only when undo is no longer offered.
    func discardDeleted() {
        guard let c = recentlyDeleted else { return }
        recentlyDeleted = nil
        for id in c.photoIDs { photos.delete(id) }
    }

    func deleteEverything() async {
        recentlyDeleted = nil
        journal = Journal()
        await writer.deleteAll(file)
        photos.deleteAll()
        await responseCache.clear()
        preferences = Preferences(hasSeenIntro: true)
        journalIsReadOnly = false
        journalProblem = nil
        await LicenceNotifications.cancelAll()
    }

    func newDraft() -> CatchDraft {
        var d = CatchDraft(caughtAt: now(), timeZoneID: TimeZone.current.identifier)
        if let trip = journal.activeTrip {
            d.tripID = trip.id
            if trip.place.jurisdictionID != nil { d.setPlace(trip.place) }
        }
        return d
    }

    func evaluate(_ draft: CatchDraft) -> Evaluation {
        evaluator.evaluate(draft.request(resolver: data.resolver, pack: data.rules, asOf: now()), pack: data.rules)
    }

    var today: CalendarDate { CalendarDate(now(), in: .current) }
}

/// Serialises writes so an older snapshot can never land after a newer one.
private actor JournalWriter {
    func save(_ j: Journal, to file: JournalFile) -> String? {
        do { try file.save(j); return nil } catch { return "The last change could not be saved. Check the free space on this iPhone." }
    }
    func deleteAll(_ file: JournalFile) { try? file.deleteAll() }
}
