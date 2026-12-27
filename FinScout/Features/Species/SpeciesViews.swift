import FinScoutCore
import SwiftUI
import UIKit

/// A licensed reference picture, or a drawn placeholder. Never another species standing in.
struct SpeciesImage: View {
    var taxon: Taxon
    var body: some View {
        ZStack {
            Palette.teal.opacity(0.12)
            if let name = taxon.primaryImage?.file, let image = Self.load(name) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "fish").font(.title2).foregroundStyle(Palette.teal)
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }
    static func load(_ file: String) -> UIImage? {
        let name = (file as NSString).lastPathComponent
        return Bundle.main.url(forResource: name, withExtension: nil).flatMap { UIImage(contentsOfFile: $0.path) }
    }
}

struct SpeciesRow: View {
    var taxon: Taxon
    var body: some View {
        HStack(spacing: 14) {
            SpeciesImage(taxon: taxon).frame(width: 72, height: 54).clipShape(.rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(taxon.name).font(.headline).foregroundStyle(Palette.text)
                Text(taxon.scientificName).font(.footnote).italic().foregroundStyle(Palette.muted)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 60)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct SpeciesPicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var water: WaterClass?
    var onPick: (Taxon) -> Void
    @State private var query = ""

    var body: some View {
        NavigationStack {
            let found = model.data.species.search(query, water: water)
            List {
                if model.data.species.taxa.isEmpty {
                    StateMessage(icon: "fish", title: "No species guide", message: "This version of FinScout has no species list. You can still save the catch and write the name in the notes.").listRowBackground(Color.clear)
                } else if found.isEmpty {
                    StateMessage(icon: "magnifyingglass", title: "No match", message: "Try another common name, or the scientific name. If the fish is not listed, save it without a species.").listRowBackground(Color.clear)
                }
                ForEach(found) { t in
                    NavigationLink { SpeciesDetailView(taxon: t) { onPick($0); dismiss() } } label: { SpeciesRow(taxon: t) }
                        .listRowBackground(Palette.raised)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, nickname or scientific name")
            .autocorrectionDisabled()
            .navigationTitle("Choose the species")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) { WaterMenu(water: $water) }
            }
        }
    }
}

struct WaterMenu: View {
    @Binding var water: WaterClass?
    var body: some View {
        Menu {
            Picker("Water", selection: $water) {
                Text("Any water").tag(WaterClass?.none)
                ForEach(WaterClass.allCases, id: \.self) { Text($0.title).tag(WaterClass?.some($0)) }
            }
        } label: { Label(water?.title ?? "Water", systemImage: water == nil ? "drop" : "drop.fill") }
    }
}

struct SpeciesGuideView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var water: WaterClass?
    @State private var favouritesOnly = false
    var body: some View {
        let found = model.data.species.search(query, water: water).filter { !favouritesOnly || model.journal.favouriteTaxa.contains($0.id) }
        List {
            Toggle("Favourites only", isOn: $favouritesOnly).listRowBackground(Palette.raised)
            if found.isEmpty {
                StateMessage(icon: "fish", title: model.data.species.taxa.isEmpty ? "No species guide" : "No match", message: model.data.species.taxa.isEmpty ? "This version of FinScout has no species list." : "Try another name or turn off a filter.").listRowBackground(Color.clear)
            }
            ForEach(found) { t in NavigationLink { SpeciesDetailView(taxon: t) } label: { SpeciesRow(taxon: t) }.listRowBackground(Palette.raised) }
        }
        .scrollContentBackground(.hidden)
        .screenBackground()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name or scientific name")
        .navigationTitle("Species guide")
        .toolbar { ToolbarItem(placement: .primaryAction) { WaterMenu(water: $water) } }
    }
}

struct SpeciesDetailView: View {
    @Environment(AppModel.self) private var model
    var taxon: Taxon
    /// Set when the page is part of choosing a species.
    var onConfirm: ((Taxon) -> Void)?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                if taxon.images.isEmpty {
                    SpeciesImage(taxon: taxon).frame(height: 160).clipShape(.rect(cornerRadius: Space.corner))
                    Text("No photo yet that FinScout may use.").font(.footnote).foregroundStyle(Palette.muted)
                } else { SpeciesGallery(images: taxon.images, name: taxon.name) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(taxon.name).font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text(taxon.scientificName).font(.title3).italic().foregroundStyle(Palette.muted)
                    let others = Array(taxon.commonNames.dropFirst()) + taxon.aliases
                    if !others.isEmpty { Text("Also called \(others.joined(separator: ", "))").font(.subheadline).foregroundStyle(Palette.muted) }
                }
                ForEach(taxon.statuses, id: \.self) { s in
                    StatusBadge(icon: s.status == .protected ? "shield.fill" : "info.circle", text: "\(s.status.rawValue.capitalized) in \(model.data.jurisdictionName(s.jurisdictionID) ?? s.jurisdictionID)", tint: s.status == .protected || s.status == .invasive ? Palette.attention : Palette.teal)
                }
                if let n = taxon.taxonNote { Banner(message: n) }
                if !taxon.idClues.isEmpty {
                    SectionTitle(text: "How to recognise it")
                    VStack(alignment: .leading, spacing: 10) { ForEach(taxon.idClues, id: \.self) { Label($0, systemImage: "eye") } }.font(.subheadline).panel()
                }
                if taxon.idClues.isEmpty { Banner(message: "No sourced clues for telling this fish apart yet. Check with the agency if you are not sure.") }
                if !taxon.lookAlikes.isEmpty {
                    SectionTitle(text: "Easy to confuse with")
                    ForEach(taxon.lookAlikes, id: \.self) { l in
                        VStack(alignment: .leading, spacing: 8) {
                            if let other = model.data.species.taxon(l.taxonID) {
                                NavigationLink { SpeciesDetailView(taxon: other, onConfirm: onConfirm) } label: { SpeciesRow(taxon: other) }.buttonStyle(.plain)
                            }
                            Text(l.distinguishing).font(.subheadline)
                        }
                        .panel()
                    }
                }
                if let h = taxon.handlingNotes { SectionTitle(text: "Handling"); Text(h).font(.subheadline).panel() }
                let facts = [("Family", taxon.familyCommonName ?? taxon.family), ("Water", taxon.waterClasses.map(\.title).joined(separator: ", ").nilIfEmpty), ("Typical length", lengthText), ("Habitat", taxon.habitat), ("Range", taxon.range)].filter { $0.1 != nil }
                if !facts.isEmpty {
                    SectionTitle(text: "About")
                    VStack(spacing: 10) { ForEach(facts, id: \.0) { FactRow(label: $0.0, value: $0.1 ?? "") } }.panel()
                }
                if let sources = sourceList, !sources.isEmpty {
                    SectionTitle(text: "Sources")
                    VStack(alignment: .leading, spacing: 0) { ForEach(sources) { OfficialLinkRow(title: $0.title, subtitle: $0.authority, url: $0.officialURL) } }.panel()
                }
            }
            .foregroundStyle(Palette.text)
            .padding(Space.gutter)
        }
        .screenBackground()
        .navigationTitle(taxon.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                let on = model.journal.favouriteTaxa.contains(taxon.id)
                Button { model.edit { if $0.favouriteTaxa.remove(taxon.id) == nil { $0.favouriteTaxa.insert(taxon.id) } } } label: { Image(systemName: on ? "heart.fill" : "heart") }
                    .accessibilityLabel(on ? "Remove from favourites" : "Add to favourites")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if let onConfirm {
                Button("My fish is a \(taxon.name)") { onConfirm(taxon) }.buttonStyle(.action).padding(.horizontal, Space.gutter).padding(.vertical, 10).background(.bar)
                    .accessibilityIdentifier("confirmSpecies")
            }
        }
    }
    private var sourceList: [Source]? { model.data.speciesSources.filter { taxon.sourceIDs.contains($0.id) } }
    private var lengthText: String? {
        guard let l = taxon.typicalLength else { return nil }
        let range = [l.minInches, l.maxInches].compactMap { $0.map { $0.formatted(.number.precision(.fractionLength(0...1))) } }.joined(separator: " to ")
        return [range.nilIfEmpty.map { "\($0) in" }, l.note].compactMap { $0 }.joined(separator: ". ").nilIfEmpty
    }
}

/// Every picture with its maker, licence and changes, as the licences ask.
struct SpeciesGallery: View {
    var images: [Taxon.Image]
    var name: String
    @State private var index = 0
    var body: some View {
        let shown = images[min(index, images.count - 1)]
        VStack(alignment: .leading, spacing: 8) {
            TabView(selection: $index) {
                ForEach(images.indices, id: \.self) { i in
                    ZStack {
                        Palette.teal.opacity(0.12)
                        if let u = SpeciesImage.load(images[i].file) { Image(uiImage: u).resizable().scaledToFill() }
                    }
                    .frame(maxWidth: .infinity).frame(height: 250).clipped().tag(i)
                    .accessibilityElement().accessibilityLabel("Picture \(i + 1) of \(images.count), \(images[i].caption ?? name)")
                }
            }
            .tabViewStyle(.page(indexDisplayMode: images.count > 1 ? .always : .never))
            .frame(height: 250)
            .clipShape(.rect(cornerRadius: Space.corner))
            VStack(alignment: .leading, spacing: 2) {
                if let c = shown.caption, c != name { Text(c).fontWeight(.semibold).foregroundStyle(Palette.text) }
                Text("Picture: \(shown.creator)")
                if let m = shown.modifications { Text(m) }
                HStack(spacing: Space.m) {
                    if let u = shown.licenceURL.flatMap(URL.init(string:)) { Link(shown.licence, destination: u) } else { Text(shown.licence) }
                    if let u = shown.sourceURL.flatMap(URL.init(string:)) { Link("Original", destination: u) }
                }
                .fontWeight(.semibold).foregroundStyle(Palette.teal).frame(minHeight: 44)
                Text(shown.sourceURL?.contains("inaturalist.org") == true ? "Named by community members, not checked by a fisheries expert." : "Named by the source, not checked again by a fisheries expert.")
            }
            .font(.footnote).foregroundStyle(Palette.muted)
        }
    }
}
