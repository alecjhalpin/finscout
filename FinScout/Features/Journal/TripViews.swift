import FinScoutCore
import SwiftUI

struct TripsSection: View {
    @Environment(AppModel.self) private var model
    @Binding var newTrip: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let t = model.journal.activeTrip {
                NavigationLink(value: t) {
                    VStack(alignment: .leading, spacing: 8) {
                        StatusBadge(icon: "record.circle", text: "On this trip now", tint: Palette.positive)
                        Text(t.name).font(.title3.weight(.bold))
                        Text(line(t)).font(.subheadline).foregroundStyle(Palette.muted)
                    }
                    .panel()
                }
                .buttonStyle(.plain)
            } else {
                Button { newTrip = true } label: { Label("Start a trip", systemImage: "plus") }.buttonStyle(.action)
            }
            let past = model.journal.trips.filter { $0.id != model.journal.activeTrip?.id }.sorted { $0.startedAt > $1.startedAt }
            if past.isEmpty && model.journal.activeTrip == nil { Text("A trip groups your catches and helps count the fish you keep.").font(.subheadline).foregroundStyle(Palette.muted) }
            ForEach(past) { t in
                NavigationLink(value: t) { VStack(alignment: .leading, spacing: 4) { Text(t.name).font(.headline); Text(line(t)).font(.subheadline).foregroundStyle(Palette.muted) }.panel() }.buttonStyle(.plain)
            }
        }
        .foregroundStyle(Palette.text)
        .sheet(isPresented: $newTrip) { NewTripView() }
    }
    private func line(_ t: Trip) -> String {
        let n = model.journal.catches(in: t).count
        return "\(t.startedAt.formatted(date: .abbreviated, time: .omitted)), \(n) \(n == 1 ? "catch" : "catches")"
    }
}

struct NewTripView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var draft = CatchDraft(caughtAt: Date(), timeZoneID: TimeZone.current.identifier)
    @State private var picksPlace = false
    var body: some View {
        NavigationStack {
            Form {
                TextField("Name, such as Saturday at the lake", text: $name)
                Button { picksPlace = true } label: { FactRow(label: "Where", value: draft.place.summary(model.data)) }.buttonStyle(.plain)
            }
            .scrollContentBackground(.hidden).screenBackground()
            .navigationTitle("Start a trip").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Start") {
                        let now = model.now()
                        let title = name.trimmingCharacters(in: .whitespaces).nilIfEmpty ?? "Trip on \(now.formatted(date: .abbreviated, time: .omitted))"
                        let items = ["Fishing license", "Ruler and scale", "Life jackets", "Check closures and weather"].map { Trip.ChecklistItem(text: $0) }
                        model.edit { $0.start(Trip(name: title, startedAt: now, timeZoneID: TimeZone.current.identifier, place: { var p = draft.place; if !draft.keepsPosition { p.fix = nil }; return p }(), checklist: items)) }
                        dismiss()
                    }
                }
            }
            .sheet(isPresented: $picksPlace) { WhereView(draft: $draft) }
        }
        .presentationDetents([.medium, .large])
    }
}

struct TripView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var newItem = ""
    @State private var addsPrior = false
    @State private var confirmsDelete = false

    private func change(_ f: @escaping (inout Trip) -> Void) { model.edit { j in if let i = j.trips.firstIndex(where: { $0.id == id }) { f(&j.trips[i]) } } }

    var body: some View {
        if let t = model.journal.trips.first(where: { $0.id == id }) { content(t) } else { StateMessage(icon: "trash", title: "This trip was deleted", message: "Go back to your journal.").screenBackground() }
    }
    private func content(_ t: Trip) -> some View {
        let list = model.journal.catches(in: t)
        return Form {
            Section {
                TextField("Name", text: Binding(get: { t.name }, set: { v in change { $0.name = v } }))
                FactRow(label: "Where", value: t.place.summary(model.data))
                FactRow(label: "Started", value: t.startedAt.formatted(date: .abbreviated, time: .shortened))
                if let e = t.endedAt { FactRow(label: "Ended", value: e.formatted(date: .abbreviated, time: .shortened)) } else { Button("End this trip") { model.edit { $0.endActiveTrip(at: model.now()) } } }
            }
            Section {
                let kept = Dictionary(grouping: list.filter { $0.disposition == .kept }, by: { $0.speciesName ?? "Not identified" }).sorted { $0.key < $1.key }
                ForEach(kept, id: \.key) { FactRow(label: $0.key, value: "\($0.value.count)") }
                ForEach(t.priorKept) { p in FactRow(label: "\(p.speciesName), added by hand", value: "\(p.count)") }
                    .onDelete { i in change { $0.priorKept.remove(atOffsets: i) } }
                Button("Add fish kept outside FinScout") { addsPrior = true }
            } header: { Text("Kept on this trip") } footer: { Text("Rule checks use these numbers as a starting point, then ask you to confirm them.") }
            Section("Checklist") {
                ForEach(t.checklist) { item in
                    Button { change { trip in if let i = trip.checklist.firstIndex(where: { $0.id == item.id }) { trip.checklist[i].isDone.toggle() } } } label: {
                        Label(item.text, systemImage: item.isDone ? "checkmark.circle.fill" : "circle").foregroundStyle(item.isDone ? Palette.muted : Palette.text)
                    }
                    .accessibilityValue(item.isDone ? "Done" : "Not done")
                }
                .onDelete { i in change { $0.checklist.remove(atOffsets: i) } }
                TextField("Add an item", text: $newItem).onSubmit { if let s = newItem.trimmingCharacters(in: .whitespaces).nilIfEmpty { change { $0.checklist.append(.init(text: s)) } }; newItem = "" }
            }
            Section("Catches") {
                if list.isEmpty { Text("None yet").foregroundStyle(Palette.muted) }
                ForEach(list) { c in NavigationLink(value: c.id) { VStack(alignment: .leading) { Text(c.speciesName ?? "Not identified"); Text("\(c.disposition.title), \(c.caughtAt.formatted(c.style(.dateTime.hour().minute())))").font(.footnote).foregroundStyle(Palette.muted) } } }
            }
            Section("Notes") { TextField("Notes", text: Binding(get: { t.notes ?? "" }, set: { v in change { $0.notes = v.nilIfEmpty } }), axis: .vertical).lineLimit(2...8) }
            Button("Delete trip", role: .destructive) { confirmsDelete = true }
        }
        .scrollContentBackground(.hidden).screenBackground()
        .navigationTitle(t.name).navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Delete this trip? Its catches stay in your journal.", isPresented: $confirmsDelete, titleVisibility: .visible) { Button("Delete trip", role: .destructive) { model.edit { $0.deleteTrip(id) }; dismiss() } }
        .sheet(isPresented: $addsPrior) { PriorKeptView { p in change { $0.priorKept.append(p) } } }
    }
}

struct PriorKeptView: View {
    @Environment(\.dismiss) private var dismiss
    var onAdd: (Trip.PriorKept) -> Void
    @State private var taxon: Taxon?
    @State private var count = 1
    @State private var today = true
    @State private var picks = false
    var body: some View {
        NavigationStack {
            Form {
                Button { picks = true } label: { FactRow(label: "Species", value: taxon?.name ?? "Choose", isUnknown: taxon == nil) }.buttonStyle(.plain)
                Stepper("\(count) fish", value: $count, in: 1...100)
                Toggle("Kept today", isOn: $today)
            }
            .scrollContentBackground(.hidden).screenBackground()
            .navigationTitle("Fish already kept").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { if let t = taxon { onAdd(.init(taxonID: t.id, speciesName: t.name, count: count, keptToday: today)) }; dismiss() }.disabled(taxon == nil) }
            }
            .sheet(isPresented: $picks) { SpeciesPicker(water: nil) { taxon = $0 } }
        }
        .presentationDetents([.medium, .large])
    }
}
