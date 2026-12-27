import FinScoutCore
import Observation
import SwiftUI
import UIKit

/// One catch being worked on, from the photo to the saved record. Nothing is stored until the angler saves.
@MainActor @Observable
final class CatchSession: Identifiable {
    enum Step: Hashable { case check, details }
    enum Identification: Equatable {
        case notRun, running
        case unavailable(String)
        case done(IdentificationOutcome)
        case failed(String)
    }
    let id = UUID()
    var draft: CatchDraft
    var path: [Step] = []
    /// Photos not saved yet.
    private(set) var newPhotos: [Data] = []
    private(set) var problems: [PhotoQuality.Problem] = []
    private(set) var identification: Identification = .notRun
    let isNew: Bool

    init(new draft: CatchDraft) { self.draft = draft; isNew = true }
    init(editing record: CatchRecord) { draft = CatchDraft(record); isNew = false }

    func add(_ photo: PhotoStore.Imported, fromLibrary: Bool, now: Date) {
        newPhotos.append(photo.jpeg)
        problems = photo.problems
        // A library photo may be old. Its own date is a better first guess than now.
        if fromLibrary, let t = photo.takenAt, t <= now { draft.setCaughtAt(t) }
    }
    func removePhoto(at i: Int) { newPhotos.remove(at: i) }

    func identify(with provider: any FishIdentifying) async {
        guard let jpeg = newPhotos.first, identification == .notRun else { return }
        if let reason = provider.unavailableReason { identification = .unavailable(reason); return }
        identification = .running
        do {
            let outcome = try await provider.identify(imageData: jpeg)
            identification = .done(outcome)
            draft.identification = outcome.record
        } catch let e as IdentificationError {
            switch e { case .modelUnavailable(let m): identification = .unavailable(m); case .poorPhoto(let m), .failed(let m): identification = .failed(m) }
        } catch { identification = .failed("Identification did not finish. Choose the species yourself.") }
    }

    /// Returns a problem to show, or nil once saved.
    func save(in model: AppModel) -> String? {
        var ids: [String] = []
        for p in newPhotos {
            guard let id = try? model.photos.save(p) else {
                for i in ids { model.photos.delete(i) }
                return "The photo could not be saved. Check the free space on this iPhone, or remove the photo and save the rest."
            }
            ids.append(id)
        }
        draft.photoIDs += ids
        newPhotos = []
        draft.timeZoneID = model.timeZone(of: draft).identifier
        model.save(draft, evaluation: draft.taxonID == nil ? nil : model.evaluate(draft))
        return nil
    }
}

extension IdentificationOutcome {
    var record: IdentificationRecord { switch self { case .likely(let r), .ambiguous(let r), .notRecognised(let r): r } }
}

/// Hosts the steps of a catch.
struct CatchFlow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var session: CatchSession
    /// Straight to the rule check or the form, without a photo step.
    var start: Start = .photo
    enum Start { case photo, check, details }
    @State private var confirmsDiscard = false

    /// The rule check opens on a dark photo, where green buttons would vanish without the newer glass bar.
    private var barTint: Color {
        let onCheck = session.path.last == .check || (session.path.isEmpty && start == .check)
        if #available(iOS 26, *) { return Palette.pine }
        return onCheck ? .white : Palette.pine
    }

    var body: some View {
        VStack(spacing: 0) {
            flow
            if model.isDemo { DemoStrip() }
        }
        .background(Palette.surface)
    }
    private var flow: some View {
        NavigationStack(path: $session.path) {
            Group {
                switch start {
                case .photo: ReviewPhotoView(session: session)
                case .check: CheckView(session: session)
                case .details: CatchFormView(session: session, onSaved: { dismiss() })
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { confirmsDiscard = true } }
            }
            .navigationDestination(for: CatchSession.Step.self) { s in
                switch s {
                case .check: CheckView(session: session)
                case .details: CatchFormView(session: session, onSaved: { dismiss() })
                }
            }
        }
        .tint(barTint)
        .interactiveDismissDisabled()
        .confirmationDialog(session.isNew ? "Discard this catch?" : "Discard your changes?", isPresented: $confirmsDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { dismiss() }
            Button("Keep working", role: .cancel) {}
        }
    }
}
