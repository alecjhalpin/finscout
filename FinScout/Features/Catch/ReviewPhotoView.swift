import FinScoutCore
import SwiftUI

/// The photo, what the model makes of it, and the angler's own decision about the species.
struct ReviewPhotoView: View {
    @Environment(AppModel.self) private var model
    @Bindable var session: CatchSession
    @Environment(\.dismiss) private var dismiss
    @State private var picksSpecies = false
    @State private var shown: Taxon?
    /// The species the angler settled on. The result page shows only a confirmed fish.
    @State private var confirmed: Taxon?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                photo
                if confirmed == nil, !session.problems.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(session.problems, id: \.self) { Banner(kind: .attention, message: $0.advice) }
                        Button { dismiss() } label: { Label("Take another photo", systemImage: "arrow.counterclockwise") }.buttonStyle(.secondary)
                    }
                }
                if let confirmed { about(confirmed) } else {
                    result
                    actions
                }
            }
            .padding(Space.gutter)
        }
        .foregroundStyle(Palette.text)
        .screenBackground()
        .navigationTitle("Scan Result")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.success, trigger: confirmed?.id)
        .task { await session.identify(with: model.identifier) }
        .sheet(isPresented: $picksSpecies) { SpeciesPicker(water: session.draft.place.waterClass) { confirm($0) } }
        .sheet(item: $shown) { t in NavigationStack { SpeciesDetailView(taxon: t, onConfirm: confirmed == nil ? { confirm($0) } : nil).toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { shown = nil } } } } }
    }

    private func confirm(_ t: Taxon) {
        session.draft.confirmSpecies(t)
        shown = nil
        withAnimation(.snappy) { confirmed = t }
    }

    @ViewBuilder private var photo: some View {
        if let data = session.newPhotos.first, let image = UIImage(data: data) {
            WholePhoto(image: image)
                .overlay(alignment: .bottomTrailing) { if model.isDemo { PictureLabel(text: "Demo photo").padding(12) } }
                .accessibilityElement()
                .accessibilityLabel("Your photo")
        }
    }

    // MARK: Confirmed

    @ViewBuilder private func about(_ t: Taxon) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t.name).font(.largeTitle.weight(.heavy)).accessibilityAddTraits(.isHeader)
            Text(t.scientificName).font(.title3).italic()
        }
        ViewThatFits(in: .horizontal) {
            HStack { confirmedChip; Spacer(minLength: 8); alternatives }
            VStack(alignment: .leading, spacing: 4) { confirmedChip; alternatives }
        }
        Divider().overlay(Palette.border)
        HStack(alignment: .top, spacing: 16) {
            FishMark().fill(Palette.pine, style: .init(eoFill: true)).frame(width: 74, height: 40).padding(.top, 4).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                Text("About This Species").font(.headline).accessibilityAddTraits(.isHeader)
                if t.idClues.isEmpty { Text("No sourced clues for this fish yet.").foregroundStyle(Palette.muted) }
                ForEach(t.idClues.prefix(2), id: \.self) { Text($0).foregroundStyle(Palette.muted) }
            }
            .font(.subheadline)
        }
        Button { session.path = [.check] } label: {
            HStack(spacing: 16) {
                ScalesMark().stroke(style: .init(lineWidth: 2.2, lineCap: .round, lineJoin: .round)).frame(width: 42, height: 38).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Check Legal Requirements").font(.title3.weight(.bold))
                    Text(model.isDemo ? "See the invented demo rules for this fish." : "See the rules for this species where you are.").font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.headline)
            }
            .foregroundStyle(Palette.onFill)
            .padding(18)
            .background(Palette.clayFill, in: .rect(cornerRadius: Space.corner))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("checkRules")
        HStack(spacing: 12) {
            Button { shown = t } label: { Label("Field Guide", systemImage: "text.book.closed").lineLimit(1).minimumScaleFactor(0.7) }.buttonStyle(.secondary)
            Button { session.path = [.details] } label: { Label("Add to Log", systemImage: "book").lineLimit(1).minimumScaleFactor(0.7) }.buttonStyle(.secondary).accessibilityIdentifier("addToLog")
        }
    }
    private var confirmedChip: some View {
        Label("You confirmed this", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.bold)).foregroundStyle(Palette.positive)
            .padding(.horizontal, 12).padding(.vertical, 7).background(Palette.sage, in: .capsule)
    }
    private var alternatives: some View {
        Button {
            session.draft.identity = .unknown; session.draft.speciesName = nil
            withAnimation(.snappy) { confirmed = nil }
        } label: { HStack(spacing: 5) { Text("View alternatives").underline(); Image(systemName: "chevron.right").imageScale(.small) }.font(.subheadline.weight(.bold)).foregroundStyle(Palette.clay).frame(minHeight: 44) }
            .buttonStyle(.plain)
    }

    // MARK: Suggestions

    @ViewBuilder private var result: some View {
        switch session.identification {
        case .notRun, .running:
            HStack(spacing: 12) { ProgressView(); Text("Looking at the photo on this iPhone") }.panel()
        case .unavailable(let m): Banner(title: "Choose the species yourself", message: m)
        case .failed(let m): Banner(kind: .attention, title: "Could not identify the fish", message: m)
        case .done(let o):
            switch o {
            case .likely(let r):
                heading("Best match", "A suggestion, not a fact. Compare the photo with the features before you confirm.", r.isDemo)
                candidates(r, limit: 1)
            case .ambiguous(let r):
                heading("It could be one of these", "These fish look alike, and their rules may differ. Open each one and compare.", r.isDemo)
                candidates(r, limit: 3)
            case .notRecognised:
                StateMessage(icon: "questionmark.circle", title: "Not recognized", message: "The model does not know this fish or cannot see it well enough.").panel()
            }
        }
    }
    private func heading(_ title: String, _ text: String, _ isDemo: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.title.weight(.heavy)).accessibilityAddTraits(.isHeader)
            Text(isDemo ? "\(text) Demo answer: no model looked at this photo." : text).font(.subheadline).foregroundStyle(Palette.muted)
        }
    }

    private func candidates(_ r: IdentificationRecord, limit: Int) -> some View {
        ForEach(r.candidates.filter { $0.taxonID != nil }.prefix(limit)) { c in
            if let t = c.taxonID.flatMap(model.data.species.taxon) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        SpeciesImage(taxon: t).frame(width: 132, height: 92).clipShape(.rect(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(t.name).font(.title3.weight(.bold))
                            Text(t.scientificName).font(.subheadline).italic().foregroundStyle(Palette.muted)
                        }
                    }
                    ForEach(t.idClues.prefix(1), id: \.self) { Label($0, systemImage: "eye").font(.subheadline).foregroundStyle(Palette.muted) }
                    HStack(spacing: Space.s) {
                        Button("Compare") { shown = t }.buttonStyle(.secondary)
                        Button("This is it") { confirm(t) }.buttonStyle(.primary)
                    }
                }
                .panel(padding: 12)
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
            Text("If you are not sure what it is, a rule check cannot settle it. Ask the agency or read the official rules.").font(.footnote).foregroundStyle(Palette.muted).frame(maxWidth: .infinity)
        }
    }
}
