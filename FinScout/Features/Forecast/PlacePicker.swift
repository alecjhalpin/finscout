import FinScoutCore
import MapKit
import SwiftUI

struct PlacePicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var onPick: (SavedPlace) -> Void
    @State private var query = ""
    @State private var results: [SavedPlace] = []
    @State private var note: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Task {
                            if let f = await model.location.locate() { pick(SavedPlace(name: "My location", coordinate: f.coordinate)) } else { note = model.location.problem?.message }
                        }
                    } label: { Label(model.location.isLocating ? "Finding your location" : "Use my location", systemImage: "location.fill") }
                    .disabled(model.location.isLocating)
                    if let note { Text(note).font(.footnote).foregroundStyle(Palette.attention) }
                }
                if !results.isEmpty {
                    Section("Places") { ForEach(results) { p in Button(p.name) { pick(p) } } }
                } else if query.count > 2 {
                    Text("No match. Try a town or lake name with the state.").foregroundStyle(Palette.muted)
                }
                if !model.journal.savedAccess.isEmpty {
                    Section("Saved spots") {
                        ForEach(model.journal.savedAccess) { p in Button(p.name) { pick(SavedPlace(name: p.name, coordinate: p.coordinate)) } }
                    }
                }
                if let tides = model.data.stations?.stations.filter({ $0.provider == .noaaTides && (query.isEmpty || $0.name.localizedCaseInsensitiveContains(query)) }), !tides.isEmpty {
                    Section("Tide stations") {
                        ForEach(tides.sorted { $0.name < $1.name }.prefix(query.isEmpty ? 5 : 20)) { s in
                            Button(s.name) { pick(SavedPlace(name: s.name, coordinate: Coordinate(latitude: s.latitude, longitude: s.longitude))) }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Town, lake or river")
            .navigationTitle("Choose a place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
            .task(id: query) { await search() }
        }
    }
    private func pick(_ p: SavedPlace) { onPick(p); dismiss() }
    private func search() async {
        guard query.count > 2 else { results = []; return }
        try? await Task.sleep(for: .milliseconds(350))
        guard !Task.isCancelled else { return }
        let r = MKLocalSearch.Request()
        r.naturalLanguageQuery = query
        r.region = ExploreView.georgia
        let found = try? await MKLocalSearch(request: r).start()
        guard !Task.isCancelled else { return }
        results = (found?.mapItems ?? []).prefix(8).map { item in
            let c = item.placemark.coordinate
            let detail = [item.name, item.placemark.administrativeArea].compactMap { $0 }.joined(separator: ", ")
            return SavedPlace(name: detail, coordinate: Coordinate(latitude: c.latitude, longitude: c.longitude))
        }
    }
}
