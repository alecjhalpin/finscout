import FinScoutCore
import PhotosUI
import SwiftUI

/// The record itself: everything the angler wants to remember.
struct CatchFormView: View {
    @Environment(AppModel.self) private var model
    @Bindable var session: CatchSession
    var onSaved: () -> Void
    @State private var sheet: CheckView.Sheet?
    @State private var item: PhotosPickerItem?
    @State private var problem: String?

    var body: some View {
        Form {
            Section {
                fact("Species", session.draft.speciesName ?? "Not identified", .species)
                fact("Where", session.draft.place.summary(model.data), .place)
                fact("Length", session.draft.length.map(Format.length) ?? "Not measured", .length)
                fact("Weight", session.draft.weight.map(Format.weight) ?? "Not weighed", .weight)
                DatePicker("Caught", selection: Binding(get: { session.draft.caughtAt }, set: { session.draft.setCaughtAt($0) }), in: ...model.now())
                    .environment(\.timeZone, model.timeZone(of: session.draft))
                if let fix = session.draft.unmatchedFix {
                    Toggle("Keep the exact position in my journal", isOn: $session.draft.keepsPosition)
                    PositionWarning(draft: session.draft, fix: fix)
                }
            }
            Section {
                Picker("Kept or released", selection: $session.draft.disposition) { ForEach(Disposition.allCases, id: \.self) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("disposition")
                if session.draft.disposition == .kept, session.draft.taxonID == nil || model.evaluate(session.draft).verdict != .meetsChecked {
                    Text("FinScout has not confirmed that this fish may be kept.").font(.footnote).foregroundStyle(Palette.attention)
                }
                if !session.path.contains(.check) || session.path.last == .check { Button("Check the rules") { session.path.append(.check) } }
            } header: { Text("What happened") } footer: { Text("Kept fish count toward your bag in later checks.") }
            Section("Photos") {
                ForEach(Array(session.newPhotos.enumerated()), id: \.offset) { i, d in
                    HStack {
                        if let u = UIImage(data: d) { Image(uiImage: u).resizable().scaledToFill().frame(width: 72, height: 54).clipShape(.rect(cornerRadius: 8)) }
                        Text("New photo")
                        Spacer()
                        Button("Remove", role: .destructive) { session.removePhoto(at: i) }.buttonStyle(.borderless)
                    }
                }
                ForEach(session.draft.photoIDs, id: \.self) { id in
                    HStack { CatchPhoto(id: id, pixels: 200).frame(width: 72, height: 54).clipShape(.rect(cornerRadius: 8)); Text("Saved photo") }
                }
                PhotosPicker(selection: $item, matching: .images) { Label("Add a photo", systemImage: "photo.badge.plus") }
            }
            Section("Details") {
                if !model.journal.trips.isEmpty {
                    Picker("Trip", selection: $session.draft.tripID) {
                        Text("None").tag(UUID?.none)
                        ForEach(model.journal.trips.sorted { $0.startedAt > $1.startedAt }) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                TextField("Bait or lure", text: $session.draft.bait)
                let gear = model.journal.gear.filter { $0.kind == .lure || $0.kind == .bait }
                if !gear.isEmpty { Menu("Choose from my gear") { ForEach(gear) { g in Button(g.name) { session.draft.bait = g.name } } } }
                TextField("Technique", text: $session.draft.technique)
                TextField("Notes", text: $session.draft.notes, axis: .vertical).lineLimit(3...8)
            }
            if session.draft.identification != nil {
                Section { Toggle("The photo suggestion was wrong", isOn: $session.draft.reportedMisidentification) } footer: { Text("Kept in your journal only. Nothing is sent.") }
            }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .navigationTitle(session.isNew ? "Save catch" : "Edit catch")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { if let p = session.save(in: model) { problem = p } else { UINotificationFeedbackGenerator().notificationOccurred(.success); onSaved() } }
                    .fontWeight(.bold).disabled(model.journalIsReadOnly).accessibilityIdentifier("saveCatch")
            }
        }
        .task(id: item) {
            guard let item, let d = try? await item.loadTransferable(type: Data.self) else { return }
            if let p = try? PhotoStore.prepare(d) { session.add(p, fromLibrary: true, now: model.now()) } else { problem = "That photo could not be read." }
            self.item = nil
        }
        .alert("Not saved", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
        .sheet(item: $sheet) { s in
            switch s {
            case .species: SpeciesPicker(water: nil) { session.draft.confirmSpecies($0) }
            case .place: WhereView(draft: $session.draft)
            case .length: LengthView(session: session, wanted: session.draft.length?.method ?? .total)
            case .weight: WeightView(draft: $session.draft)
            }
        }
    }
    private func fact(_ title: String, _ value: String, _ s: CheckView.Sheet) -> some View {
        Button { sheet = s } label: {
            HStack { FactRow(label: title, value: value); Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Palette.muted) }.frame(minHeight: 30).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
