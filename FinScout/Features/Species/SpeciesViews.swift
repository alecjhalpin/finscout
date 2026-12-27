import FinScoutCore
import SwiftUI
import UIKit

/// A licensed reference picture, or a drawn placeholder. Never another species standing in.
struct SpeciesImage: View {
    var taxon: Taxon
    var pixels = 480
    @State private var image: UIImage?
    var body: some View {
        let name = taxon.primaryImage?.file
        Color.clear
            .overlay {
                if let name, let i = image ?? BundledImage.cached(name, pixels: pixels) { Image(uiImage: i).resizable().scaledToFill() } else {
                    ZStack { Palette.sage; Image(systemName: "fish").font(.title2).foregroundStyle(Palette.pine) }
                }
            }
            .clipped().contentShape(.rect)
            .task(id: name) { if let name { image = await BundledImage.load(name, pixels: pixels) } }
            .accessibilityHidden(true)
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
    /// Picking a fish to compare says nothing about what was caught.
    var isComparing = false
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
                    Group {
                        if isComparing { Button { onPick(t); dismiss() } label: { SpeciesRow(taxon: t) }.buttonStyle(.plain) } else {
                            NavigationLink { SpeciesDetailView(taxon: t) { onPick($0); dismiss() } } label: { SpeciesRow(taxon: t) }
                        }
                    }
                    .listRowBackground(Palette.raised)
                }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Name, nickname or scientific name")
            .autocorrectionDisabled()
            .navigationTitle(isComparing ? "Compare with" : "Choose the species")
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

/// The groups anglers ask for, worked out from each fish's family and name.
enum SpeciesGroup: String, CaseIterable {
    case all = "All Species", bass = "Bass", trout = "Trout", panfish = "Panfish", catfish = "Catfish", pike = "Pike", drum = "Drum", sharks = "Sharks", favorites = "Favorites"
    func contains(_ t: Taxon) -> Bool {
        let isBass = t.name.localizedCaseInsensitiveContains("bass")
        return switch self {
        case .all, .favorites: true
        case .bass: isBass
        case .trout: t.family == "Salmonidae"
        case .panfish: (t.family == "Centrarchidae" && !isBass) || t.name == "Yellow Perch"
        case .catfish: ["Ictaluridae", "Ariidae"].contains(t.family)
        case .pike: t.family == "Esocidae"
        case .drum: t.family == "Sciaenidae"
        case .sharks: (t.familyCommonName ?? "").localizedCaseInsensitiveContains("shark") || t.familyCommonName == "Sand tigers"
        }
    }
}

struct SpeciesGuideView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var water: WaterClass?
    @State private var group: SpeciesGroup = .all
    var body: some View {
        let logged = model.data.species.collected(in: model.journal.catches)
        let found = model.data.species.search(query, water: water).filter { group.contains($0) && (group != .favorites || model.journal.favouriteTaxa.contains($0.id)) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                SceneHeader(title: "Species Field Guide", subtitle: "Compare fish, read what sets them apart, and track the ones you log.")
                SearchField(prompt: "Search species, such as trout or bass", text: $query, id: "speciesSearch").padding(.horizontal, Space.gutter)
                ScrollView(.horizontal) {
                    HStack(spacing: Space.s) { ForEach(SpeciesGroup.allCases, id: \.self) { g in Chip(title: g.rawValue, icon: nil, isOn: group == g) { group = g } } }
                        .padding(.vertical, 1).padding(.horizontal, Space.gutter)
                }
                .scrollIndicators(.hidden)
                Group {
                    if query.isEmpty, !model.data.species.taxa.isEmpty { collection(logged) }
                    if query.isEmpty, !logged.isEmpty, !found.isEmpty { Text("Fish you logged come first, then A to Z.").font(.footnote).foregroundStyle(Palette.muted) }
                    if found.isEmpty {
                        StateMessage(icon: "fish", title: model.data.species.taxa.isEmpty ? "No species guide" : "No match", message: model.data.species.taxa.isEmpty ? "This version of FinScout has no species list." : "Try another name or turn off a filter.").panel()
                    }
                    ForEach(query.isEmpty ? found.filter { logged.contains($0.id) } + found.filter { !logged.contains($0.id) } : found) { t in NavigationLink { SpeciesDetailView(taxon: t) } label: { GuideCard(taxon: t, isLogged: logged.contains(t.id)) }.buttonStyle(.plain) }
                }
                .padding(.horizontal, Space.gutter)
            }
            .padding(.bottom, Space.xl)
        }
        .ignoresSafeArea(edges: .top)
        .compactBar("Species Field Guide", hasNavigationBar: true)
        .scrollDismissesKeyboard(.immediately)
        .foregroundStyle(Palette.text)
        .screenBackground()
        .navigationTitle("Species guide").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { WaterMenu(water: $water) }
        }
    }
    private func collection(_ logged: Set<TaxonID>) -> some View {
        let all = model.data.species.taxa.count, mine = logged.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                FishMark().fill(Palette.pine, style: .init(eoFill: true)).frame(width: 42, height: 22).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) { Text("My Collection").font(.headline); Text("\(mine) of \(all) species logged").font(.footnote).foregroundStyle(Palette.muted) }
                Spacer()
                Text((Double(mine) / Double(all)).formatted(.percent.precision(.fractionLength(0)))).font(.title3.weight(.heavy)).foregroundStyle(Palette.pine)
            }
            GeometryReader { g in
                ZStack(alignment: .leading) { Capsule().fill(Palette.sand); Capsule().fill(Palette.pineFill).frame(width: mine == 0 ? 0 : max(12, g.size.width * CGFloat(mine) / CGFloat(all))) }
            }
            .frame(height: 12).accessibilityHidden(true)
        }
        .panel(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

private struct GuideCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    var taxon: Taxon
    var isLogged: Bool
    var body: some View {
        let big = typeSize.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            SpeciesImage(taxon: taxon).frame(width: big ? nil : 142, height: big ? 170 : 100).clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .top) {
                    Text(taxon.name).font(.headline.weight(.bold))
                    Spacer(minLength: 4)
                    Image(systemName: isLogged ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(isLogged ? Palette.positive : Palette.muted).accessibilityLabel(isLogged ? "Logged" : "Not logged yet")
                }
                Text(taxon.scientificName).font(.subheadline).italic()
                if let f = taxon.familyCommonName ?? taxon.family { Text("Family: \(f)").font(.footnote).foregroundStyle(Palette.muted) }
                if !taxon.waterClasses.isEmpty { Text("Water: \(taxon.waterClasses.map { $0.title.lowercased() }.joined(separator: ", "))").font(.footnote).foregroundStyle(Palette.muted) }
            }
            .multilineTextAlignment(.leading)
            if !big { Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Palette.muted) }
        }
        .panel(padding: 8)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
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
                    SectionTitle(text: "How to recognize it")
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
                            if let other = model.data.species.taxon(l.taxonID) {
                                NavigationLink { CompareView(first: taxon, second: other) } label: { Label("Compare side by side", systemImage: "rectangle.split.2x1").font(.subheadline.weight(.bold)).frame(minHeight: 44) }.foregroundStyle(Palette.pine)
                            }
                        }
                        .panel()
                    }
                }
                NavigationLink { CompareView(first: taxon) } label: { Label("Compare with any fish", systemImage: "rectangle.split.2x1") }.buttonStyle(.secondary).accessibilityIdentifier("compareAny")
                if let h = taxon.handlingNotes { SectionTitle(text: "Handling"); Text(h).font(.subheadline).panel() }
                let facts = [("Family", taxon.familyCommonName ?? taxon.family), ("Water", taxon.waterClasses.map(\.title).joined(separator: ", ").nilIfEmpty), ("Typical length", taxon.lengthText), ("Habitat", taxon.habitat), ("Range", taxon.range)].filter { $0.1 != nil }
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
        .solidBar(taxon.name)
        .screenBackground()
        .navigationTitle(taxon.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                let on = model.journal.favouriteTaxa.contains(taxon.id)
                Button { model.edit { if $0.favouriteTaxa.remove(taxon.id) == nil { $0.favouriteTaxa.insert(taxon.id) } } } label: { Image(systemName: on ? "heart.fill" : "heart") }
                    .accessibilityLabel(on ? "Remove from favorites" : "Add to favorites")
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
}

/// Every picture with its maker, licence and changes, as the licences ask.
struct SpeciesGallery: View {
    var images: [Taxon.Image]
    var name: String
    @State private var index = 0
    @State private var showsCredit = false
    var body: some View {
        let shown = images[min(index, images.count - 1)]
        VStack(alignment: .leading, spacing: 8) {
            TabView(selection: $index) {
                ForEach(images.indices, id: \.self) { i in
                    ZStack {
                        GalleryPicture(file: images[i].file)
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
                // The maker and the license stay in view, as the licenses ask. The rest folds away.
                DisclosureGroup("Photo: \(shown.creator), \(shown.licence)", isExpanded: $showsCredit) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let m = shown.modifications { Text(m) }
                        HStack(spacing: Space.m) {
                            if let u = shown.licenceURL.flatMap(URL.init(string:)) { Link("License: \(shown.licence)", destination: u) }
                            if let u = shown.sourceURL.flatMap(URL.init(string:)) { Link("Original photo", destination: u) }
                        }
                        .fontWeight(.semibold).foregroundStyle(Palette.teal).frame(minHeight: 44)
                        Text(shown.sourceURL?.contains("inaturalist.org") == true ? "Named by community members, not checked by a fisheries expert." : "Named by the source, not checked again by a fisheries expert.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .tint(Palette.pine)
                .accessibilityIdentifier("photoCredit")
            }
            .font(.footnote).foregroundStyle(Palette.muted)
        }
    }
}

private struct GalleryPicture: View {
    var file: String
    @State private var image: UIImage?
    var body: some View {
        Color.clear.overlay { if let i = image ?? BundledImage.cached(file, pixels: 1_200) { Image(uiImage: i).resizable().scaledToFill() } else { Palette.sage } }.clipped().contentShape(.rect)
            .task(id: file) { image = await BundledImage.load(file, pixels: 1_200) }
    }
}
