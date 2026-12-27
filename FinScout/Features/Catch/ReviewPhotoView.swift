import FinScoutCore
import SwiftUI

/// The photo, what the model makes of it, and the angler's own decision about the species.
struct ReviewPhotoView: View {
    @Environment(AppModel.self) private var model
    @Bindable var session: CatchSession
    @State private var picksSpecies = false
    @State private var shown: Taxon?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                if let data = session.newPhotos.first, let image = UIImage(data: data) {
                    Image(uiImage: image).resizable().scaledToFill()
                        .frame(maxWidth: .infinity).frame(height: 250).clipShape(.rect(cornerRadius: Space.corner))
                        .accessibilityLabel("Your photo")
                }
                ForEach(session.problems, id: \.self) { Banner(kind: .attention, message: $0.advice) }
                result
                actions
            }
            .padding(Space.gutter)
        }
        .foregroundStyle(Palette.text)
        .screenBackground()
        .navigationTitle("Which fish is it?")
        .navigationBarTitleDisplayMode(.inline)
        .task { await session.identify(with: model.identifier) }
        .sheet(isPresented: $picksSpecies) { SpeciesPicker(water: session.draft.place.waterClass) { confirm($0) } }
        .sheet(item: $shown) { t in NavigationStack { SpeciesDetailView(taxon: t) { confirm($0) } } }
    }

    private func confirm(_ t: Taxon) {
        session.draft.confirmSpecies(t)
        session.path = [.check]
    }

    @ViewBuilder private var result: some View {
        switch session.identification {
        case .notRun, .running:
            HStack(spacing: 12) { ProgressView(); Text("Looking at the photo on this iPhone") }.panel()
        case .unavailable(let m): Banner(title: "Choose the species yourself", message: m)
        case .failed(let m): Banner(kind: .attention, title: "Could not identify the fish", message: m)
        case .done(let o):
            if o.record.isDemo { Banner(kind: .attention, title: "Demo result", message: "This is an invented answer for testing. No model looked at the photo.") }
            switch o {
            case .likely(let r):
                SectionTitle(text: "Best match")
                candidates(r, limit: 1)
                Text("A suggestion, not a fact. Compare the photo with the features before you confirm.").font(.footnote).foregroundStyle(Palette.muted)
            case .ambiguous(let r):
                SectionTitle(text: "It could be one of these")
                Text("These fish look alike, and their rules may differ. Open each one and compare.").font(.subheadline).foregroundStyle(Palette.muted)
                candidates(r, limit: 3)
            case .notRecognised:
                StateMessage(icon: "questionmark.circle", title: "Not recognized", message: "The model does not know this fish or cannot see it well enough.").panel()
            }
        }
    }

    private func candidates(_ r: IdentificationRecord, limit: Int) -> some View {
        ForEach(r.candidates.filter { $0.taxonID != nil }.prefix(limit)) { c in
            if let t = c.taxonID.flatMap(model.data.species.taxon) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        SpeciesImage(taxon: t).frame(width: 96, height: 72).clipShape(.rect(cornerRadius: 10))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.name).font(.headline)
                            Text(t.scientificName).font(.subheadline).italic().foregroundStyle(Palette.muted)
                        }
                    }
                    ForEach(t.idClues.prefix(2), id: \.self) { Label($0, systemImage: "eye").font(.subheadline).foregroundStyle(Palette.muted) }
                    HStack(spacing: Space.s) {
                        Button("Compare") { shown = t }.buttonStyle(.secondary)
                        Button("This is it") { confirm(t) }.buttonStyle(.primary)
                    }
                }
                .panel()
            }
        }
    }

    private var actions: some View {
        VStack(spacing: Space.s) {
            Button { picksSpecies = true } label: { Label("Search species", systemImage: "magnifyingglass") }
                .buttonStyle(.action)
                .accessibilityIdentifier("searchSpecies")
            if case .done(.ambiguous(let r)) = session.identification {
                Button("I cannot tell these apart") {
                    session.draft.identity = .ambiguous(r.candidates.compactMap(\.taxonID)); session.draft.speciesName = nil; session.path = [.check]
                }
                .buttonStyle(.secondary)
            }
            Button("I don't know the species") { session.draft.identity = .unknown; session.draft.speciesName = nil; session.path = [.details] }.buttonStyle(.secondary)
                .accessibilityIdentifier("unknownSpecies")
            Text("If you are not sure what it is, the safe choice is to release it.").font(.footnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
        }
    }
}
