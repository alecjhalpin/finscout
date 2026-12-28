import FinScoutCore
import SwiftUI

/// The angler says where the fish was caught. A location reading only makes suggestions.
struct WhereView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var draft: CatchDraft
    @State private var place = RecordedPlace()
    @State private var suggestion: LocationResolver.Suggestion?
    @State private var query = ""
    @State private var usesOwnName = false
    @State private var keepsPosition = false
    @State private var note: String?

    private struct Option: Identifiable { var id: String; var name: String }
    private var options: [Option] {
        let known = (model.data.rules?.jurisdictions ?? []).map { Option(id: $0.id, name: $0.name) }
        let ids = Set(known.map(\.id))
        return known + (model.data.directory?.states ?? []).filter { !ids.contains($0.jurisdictionID) }.map { Option(id: $0.jurisdictionID, name: $0.name) }.sorted { $0.name < $1.name }
    }
    private var waters: [Waterbody] {
        let q = query.lowercased()
        return (model.data.rules?.waterbodies ?? []).filter { w in
            w.jurisdictionIDs.contains(place.jurisdictionID ?? "") && (q.isEmpty || ([w.name] + w.aliases).contains { $0.lowercased().contains(q) })
        }.sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button { Task { await locate() } } label: { Label(model.location.isLocating ? "Finding your location" : "Suggest from my location", systemImage: "location.fill") }.disabled(model.location.isLocating)
                    if let note { Text(note).font(.footnote).foregroundStyle(Palette.muted) }
                    if let fix = place.fix {
                        Toggle("Keep the exact position in my journal", isOn: $keepsPosition)
                        if !draft.matchesCatch(fix) { PositionWarning(draft: draft, fix: fix) }
                    }
                } footer: { Text("The position stays on this iPhone. It is used to spot state lines and check your choice.") }
                Section("State or area") {
                    Picker("Rules of", selection: Binding(get: { place.jurisdictionID }, set: { if $0 != place.jurisdictionID { place.jurisdictionID = $0; place.waterbodyID = nil } })) {
                        Text("Choose").tag(String?.none)
                        ForEach(options) { Text($0.name).tag(String?.some($0.id)) }
                    }
                    .pickerStyle(.navigationLink)
                }
                if place.jurisdictionID != nil {
                    Section {
                        Picker("Type of water", selection: $place.waterClass) {
                            Text("Not sure").tag(WaterClass?.none)
                            ForEach(WaterClass.allCases, id: \.self) { Text($0.title).tag(WaterClass?.some($0)) }
                        }
                    }
                    Section {
                        Toggle("My water is not in this list", isOn: $usesOwnName)
                        if usesOwnName {
                            TextField("Name of the lake, river or beach", text: Binding(get: { place.name ?? "" }, set: { place.name = $0.isEmpty ? nil : $0 }))
                        } else {
                            TextField("Find a water", text: $query).autocorrectionDisabled()
                            ForEach(waters) { w in
                                Button { place.waterbodyID = w.id; place.name = w.name } label: {
                                    HStack {
                                        VStack(alignment: .leading) {
                                            Text(w.name).foregroundStyle(Palette.text)
                                            if w.coManaged { Text("Shared water: rules differ").font(.footnote).foregroundStyle(Palette.attention) }
                                        }
                                        Spacer()
                                        if place.waterbodyID == w.id { Image(systemName: "checkmark").foregroundStyle(Palette.pine) }
                                    }
                                }
                                .accessibilityAddTraits(place.waterbodyID == w.id ? .isSelected : [])
                            }
                            if waters.isEmpty { Text("FinScout has no waters listed here. Turn on the switch above and type the name.").font(.footnote).foregroundStyle(Palette.muted) }
                        }
                    } header: { Text("Waterbody") } footer: { Text("The list holds waters with their own rules. For any other water, FinScout cannot rule out a special rule.") }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Where was it caught?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Confirm") {
                        if usesOwnName { place.waterbodyID = nil }
                        draft.keepsPosition = keepsPosition
                        draft.setPlace(place)
                        dismiss()
                    }
                    .disabled(place.jurisdictionID == nil)
                }
            }
            .onAppear {
                place = draft.place
                if place.jurisdictionID == nil { place.jurisdictionID = model.preferences.homeJurisdictionID }
                usesOwnName = place.waterbodyID == nil && place.name != nil
                keepsPosition = draft.keepsPosition || (model.preferences.attachesLocation && place.fix.map(draft.matchesCatch) ?? true)
            }
        }
    }

    private func locate() async {
        guard let fix = await model.location.locate() else { note = model.location.problem?.message; return }
        (place.fix, keepsPosition) = draft.position(after: fix, current: place.fix, keeps: keepsPosition, prefersPosition: model.preferences.attachesLocation)
        let s = model.data.resolver.suggest(fix: fix, caughtAt: draft.caughtAt, waterbodies: model.data.rules?.waterbodies ?? [])
        suggestion = s
        if let j = s.jurisdictionID, options.contains(where: { $0.id == j }), j != place.jurisdictionID { place.jurisdictionID = j; place.waterbodyID = nil }
        let others = s.ambiguities.subtracting([.notConfirmed]).map(\.message).sorted()
        note = (["Suggested \(model.data.jurisdictionName(s.jurisdictionID) ?? "no state"). Check it, then choose the water."] + others).joined(separator: " ")
    }
}

/// Says why a position is not kept by itself: it was not read when the fish was caught.
struct PositionWarning: View {
    var draft: CatchDraft
    var fix: LocationFix
    var body: some View {
        Text(draft.timeBasis == .undatedPhoto
            ? "This photo has no date, so your location now may not be where the fish was caught. Set the catch time, or keep the position only if it is the right spot."
            : "This position was read \(fix.takenAt.formatted(date: .abbreviated, time: .shortened)), not when the fish was caught. Keep it only if it is the right spot.")
            .font(.footnote).foregroundStyle(Palette.attention)
    }
}
