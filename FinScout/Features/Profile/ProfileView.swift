import FinScoutCore
import SwiftUI

struct ProfileView: View {
    enum Page { case trip, profile }
    @ScaledMetric(relativeTo: .body) private var iconWidth = 28.0
    @Environment(AppModel.self) private var model
    @State private var page: Page = .trip
    @State private var newTrip = false
    var body: some View {
        let s = JournalStatistics(model.journal.catches)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    SceneHeader(title: "Your Fishing", subtitle: "\(s.total) \(s.total == 1 ? "catch" : "catches") · \(s.species) species · no account needed", scene: .forest, style: .dark, height: 230)
                    VStack(alignment: .leading, spacing: Space.m) {
                        Segments(options: [(.trip, "Trip", "figure.fishing"), (.profile, "Profile", "person")], selection: $page)
                        switch page {
                        case .trip: trip(s)
                        case .profile: profile
                        }
                    }
                    .padding(.horizontal, Space.gutter)
                    .overlapsHeader()
                }
                .padding(.bottom, Space.xl)
            }
            .ignoresSafeArea(edges: .top)
            .compactBar("Your Fishing")
            .foregroundStyle(Palette.text)
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CatchRecord.ID.self) { CatchDetailView(id: $0) }
            .navigationDestination(for: Trip.self) { TripView(id: $0.id) }
            .sheet(isPresented: $newTrip) { NewTripView() }
        }
    }

    // MARK: Trip

    @ViewBuilder private func trip(_ s: JournalStatistics) -> some View {
        if let t = model.journal.activeTrip { ActiveTripCard(trip: t) } else {
            VStack(alignment: .leading, spacing: 0) {
                SceneImage(scene: .creek, pixels: 900).frame(height: 120)
                VStack(alignment: .leading, spacing: 10) {
                    Text("No trip in progress").font(.title3.weight(.bold))
                    Text("A trip groups your catches and helps count the fish you keep.").font(.subheadline).foregroundStyle(Palette.muted)
                    Button { newTrip = true } label: { Label("Start a trip", systemImage: "plus") }.buttonStyle(.action)
                }
                .padding(Space.m)
            }
            .background(Palette.raised).clipShape(.rect(cornerRadius: Space.corner)).overlay(RoundedRectangle(cornerRadius: Space.corner).strokeBorder(Palette.border))
        }
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { !model.preferences.attachesLocation }, set: { model.preferences.attachesLocation = !$0 })) {
                line("lock", "Catch Location", model.preferences.attachesLocation ? "New catches keep their exact position, on this iPhone only." : "New catches keep only the water you choose.")
            }
            .tint(Palette.positiveSwitch).padding(.vertical, 8)
            Divider().overlay(Palette.border)
            HStack {
                line("arrow.down.circle", "Offline Data", "Species guide, rule rows and journal work without a connection.")
                Spacer(minLength: 8)
                let ready = model.data.problems.isEmpty && !model.data.species.taxa.isEmpty
                Label(ready ? "Ready" : "Problem", systemImage: ready ? "checkmark" : "exclamationmark.triangle").font(.footnote.weight(.bold)).foregroundStyle(ready ? Palette.positive : Palette.attention)
            }
            .padding(.vertical, 8)
        }
        .panel(padding: 14)
        records(s)
    }
    private func line(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(Palette.pine).frame(width: iconWidth).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) { Text(title).font(.subheadline.weight(.bold)); Text(detail).font(.footnote).foregroundStyle(Palette.muted) }
        }
    }

    @ViewBuilder private func records(_ s: JournalStatistics) -> some View {
        let longest = s.bests.compactMap(\.longest).max { $0.length!.millimeters < $1.length!.millimeters }
        let heaviest = s.bests.compactMap(\.heaviest).max { $0.weight!.grams < $1.weight!.grams }
        VStack(alignment: .leading, spacing: 12) {
            Label("Personal Records", systemImage: "trophy").font(.headline).accessibilityAddTraits(.isHeader)
            Divider().overlay(Palette.border)
            if s.total == 0 { Text("Your records appear after your first measured catch.").font(.subheadline).foregroundStyle(Palette.muted) } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: recordWidth), spacing: 8, alignment: .top)], spacing: 14) {
                    record("Longest", longest?.speciesName, longest?.length.map(Format.length))
                    record("Heaviest", heaviest?.speciesName, heaviest?.weight.map(Format.weight))
                    record("Most Catches", s.bySpecies.first?.name, s.bySpecies.first.map { "\($0.count)" })
                }
                Text("Records use a ruler and a scale. Camera estimates do not count.").font(.caption).foregroundStyle(Palette.muted)
            }
        }
        .panel(padding: 14)
    }
    @ScaledMetric(relativeTo: .subheadline) private var recordWidth = 96.0
    private func record(_ title: String, _ name: String?, _ value: String?) -> some View {
        VStack(spacing: 3) {
            Text(title).font(.footnote.weight(.semibold))
            Text(name ?? "Not yet").font(.footnote).foregroundStyle(Palette.muted)
            Text(value ?? "None").font(.title2.weight(.heavy)).foregroundStyle(Palette.clay).lineLimit(1).minimumScaleFactor(0.6)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    // MARK: Profile

    @ViewBuilder private var profile: some View {
        @Bindable var model = model
        group("Fishing") {
            link("Species guide", "\(model.data.species.taxa.count) species, works offline", "fish") { SpeciesGuideView() }
            link("Rule coverage", "What FinScout has, state by state", "text.book.closed") { CoverageView() }
            link("License reminders", model.journal.licences.isEmpty ? "None set" : "\(model.journal.licences.count) set", "calendar.badge.clock") { LicencesView() }
            link("My gear", model.journal.gear.isEmpty ? "Nothing added" : model.journal.gear.count == 1 ? "1 item" : "\(model.journal.gear.count) items", "backpack") { GearView() }
        }
        group("Settings") {
            Toggle(isOn: $model.preferences.usesMetric) { Label("Metric units", systemImage: "ruler") }.tint(Palette.positiveSwitch).frame(minHeight: 48)
            Divider().overlay(Palette.border)
            HStack {
                Label("Home state", systemImage: "house")
                Spacer()
                Picker("Home state", selection: $model.preferences.homeJurisdictionID) {
                    Text("Not set").tag(String?.none)
                    ForEach(model.data.directory?.states ?? []) { Text($0.name).tag(String?.some($0.jurisdictionID)) }
                }
                .labelsHidden().pickerStyle(.menu).tint(Palette.pine)
            }
            .frame(minHeight: 48)
        }
        group("About") {
            link("Privacy and your data", "What leaves this iPhone, export and delete", "hand.raised") { PrivacyView() }
            link("Sources and credits", "Where the facts and pictures come from", "quote.bubble") { SourcesView() }
            link("Help and limits", "What FinScout can and cannot do", "questionmark.circle") { HelpView() }
        }
        Text("FinScout has no paid features, ads or tracking. Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"), data \(model.data.manifestVersion ?? "missing").").font(.footnote).foregroundStyle(Palette.muted)
    }
    private func group<V: View>(_ title: String, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: Space.s) { SectionTitle(text: title); VStack(spacing: 0) { content() }.panel(padding: 14) }
    }
    private func link<V: View>(_ title: String, _ detail: String, _ icon: String, @ViewBuilder to: @escaping () -> V) -> some View {
        NavigationLink(destination: to) {
            HStack(spacing: 14) {
                Image(systemName: icon).foregroundStyle(Palette.teal).frame(width: iconWidth)
                VStack(alignment: .leading, spacing: 1) { Text(title).font(.body.weight(.semibold)); Text(detail).font(.footnote).foregroundStyle(Palette.muted) }.multilineTextAlignment(.leading)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Palette.muted)
            }
            .padding(.vertical, 6).frame(minHeight: 58).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

struct CoverageView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    var body: some View {
        List {
            Section {
                Text("FinScout checks a catch only against rules that a person has compared with the official text. Everywhere else it links to the agency.").font(.subheadline)
                if let p = model.data.problems[AppData.rulesFile] { Banner(kind: .failure, message: p) }
            }
            .listRowBackground(Palette.raised)
            if let pack = model.data.rules, query.isEmpty {
                ForEach(pack.jurisdictions) { j in
                    Section(j.name) {
                        ForEach(pack.coverage.filter { $0.jurisdictionID == j.id }) { c in
                            DisclosureGroup {
                                if let n = c.notes { Text(n).font(.footnote) }
                                ForEach(c.gaps, id: \.self) { Label($0, systemImage: "exclamationmark.circle").font(.footnote) }
                            } label: { VStack(alignment: .leading, spacing: 4) { Text(title(c, pack)).font(.subheadline.weight(.semibold)); if model.isDemo { StatusBadge(icon: "theatermasks.fill", text: "Invented for the demo", tint: Palette.attention) } else { StatusBadge(icon: c.status == .verified ? "checkmark.seal.fill" : "hourglass", text: c.status.title, tint: c.status == .verified ? Palette.positive : Palette.attention) } } }
                        }
                        NavigationLink("Browse the rules") { RuleBrowser(pack: pack, jurisdiction: j) }
                    }
                    .listRowBackground(Palette.raised)
                }
            }
            if !(model.data.directory?.states ?? []).isEmpty { Section("Official links for every state") {
                ForEach((model.data.directory?.states ?? []).filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }) { s in
                    DisclosureGroup(s.name) {
                        OfficialLinkRow(title: s.agency, subtitle: "Fishing rules", url: s.regulationsURL)
                        if s.saltwaterURL != s.regulationsURL { OfficialLinkRow(title: s.saltwaterAgency ?? "Saltwater rules", subtitle: "Saltwater rules", url: s.saltwaterURL) }
                        OfficialLinkRow(title: "Licenses", subtitle: nil, url: s.licenseURL)
                        if let n = s.note { Text(n).font(.footnote).foregroundStyle(Palette.muted) }
                    }
                }
            }
            .listRowBackground(Palette.raised) }
            if query.isEmpty, model.data.directory != nil { Section("Federal waters") { ForEach(model.data.directory?.federal ?? []) { OfficialLinkRow(title: $0.name, subtitle: nil, url: $0.url) } }.listRowBackground(Palette.raised) }
        }
        .scrollContentBackground(.hidden).screenBackground()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find a state")
        .navigationTitle("Rule coverage").navigationBarTitleDisplayMode(.inline)
    }
    private func title(_ c: Coverage, _ pack: RulePack) -> String {
        let fish: String
        if c.taxa.isEveryFish { fish = "All fish" } else {
            let groups = c.taxa.groupIDs.compactMap { id in pack.taxonGroups.first { $0.id == id }?.name }
            let names = groups + c.taxa.taxonIDs.compactMap { model.data.species.taxon($0)?.name }
            fish = names.isEmpty ? "Listed species" : names.count > 3 ? "\(names.prefix(3).joined(separator: ", ")) and \(names.count - 3) more" : names.joined(separator: ", ")
        }
        return c.waterScope.waterClasses.isEmpty ? fish : "\(fish) (\(c.waterScope.waterClasses.map { $0.title.lowercased() }.joined(separator: ", ")))"
    }
}

struct RuleBrowser: View {
    @Environment(AppModel.self) private var model
    var pack: RulePack
    var jurisdiction: Jurisdiction
    @State private var query = ""
    private func name(_ r: Rule) -> String {
        if r.taxa.isEveryFish { return "All fish" }
        let g = r.taxa.groupIDs.compactMap { id in pack.taxonGroups.first { $0.id == id }?.name }
        return (g + r.taxa.taxonIDs.map { model.data.species.taxon($0)?.name ?? "A species not in the guide" }).joined(separator: ", ")
    }
    private func waters(_ r: Rule) -> String? {
        let w = r.waterScope
        let named = w.waterbodyIDs.compactMap { pack.waterbody($0)?.name }
        let except = w.excludedWaterbodyIDs.compactMap { pack.waterbody($0)?.name }
        return [named.joined(separator: ", ").nilIfEmpty, w.areaDescription, except.isEmpty ? nil : "Except \(except.joined(separator: ", "))", named.isEmpty ? w.waterClasses.map(\.title).joined(separator: ", ").nilIfEmpty : nil].compactMap { $0 }.joined(separator: ". ").nilIfEmpty
    }
    var body: some View {
        let rules = pack.ruleSets.filter { $0.jurisdictionID == jurisdiction.id }.flatMap(\.rules).filter { query.isEmpty || "\(name($0)) \(waters($0) ?? "")".localizedCaseInsensitiveContains(query) }
        List {
            Banner(kind: .attention, title: model.isDemo ? "Invented demo rules, not real law" : "For reference", message: model.isDemo ? "Every row here was made up to show how the app works." : "These rows were copied from official pages. Unless a source is marked reviewed, no person has checked the copy.").listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            if rules.isEmpty { Text(query.isEmpty ? "FinScout has no rows here yet." : "No rule matches.").listRowBackground(Palette.raised) }
            ForEach(rules) { r in
                VStack(alignment: .leading, spacing: 4) {
                    Text(name(r)).font(.headline)
                    Text(model.evaluator.describe(r)).font(.subheadline)
                    if let w = waters(r) { Text(w).font(.footnote).foregroundStyle(Palette.muted) }
                    ForEach(r.conditions, id: \.id) { Text("Only if: \($0.question)").font(.footnote).foregroundStyle(Palette.muted) }
                    if let s = pack.source(r.sourceID), let u = URL(string: s.officialURL) { Link("\(s.authority)\(r.locator.map { ", \($0)" } ?? "")", destination: u).font(.footnote.weight(.semibold)).foregroundStyle(Palette.teal) }
                }
                .padding(.vertical, 4).listRowBackground(Palette.raised)
            }
        }
        .scrollContentBackground(.hidden).screenBackground()
        .searchable(text: $query, prompt: "Species or water")
        .navigationTitle(jurisdiction.name).navigationBarTitleDisplayMode(.inline)
    }
}

struct LicencesView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var expires = Date()
    @State private var days = 14
    @State private var note: String?
    var body: some View {
        Form {
            Section { ForEach(model.journal.licences) { l in FactRow(label: l.name, value: l.expires.startOfDay(in: .current).formatted(date: .abbreviated, time: .omitted)) }
                    .onDelete { i in let gone = i.map { model.journal.licences[$0].id }; gone.forEach(LicenceNotifications.cancel); model.edit { $0.licences.remove(atOffsets: i) } }
                if model.journal.licences.isEmpty { Text("No reminders yet").foregroundStyle(Palette.muted) }
            } footer: { Text("FinScout does not check licenses with any agency and does not know if yours is valid. Do not enter a license number.") }
            Section("Add a reminder") {
                TextField("Name, such as Georgia fishing license", text: $name)
                DatePicker("Expires", selection: $expires, displayedComponents: .date)
                Stepper("Remind me \(days) days before", value: $days, in: 1...90)
                Button("Add") {
                    let l = LicenceReminder(name: name.trimmingCharacters(in: .whitespaces), expires: CalendarDate(expires, in: .current), remindDaysBefore: days)
                    model.edit { $0.licences.append(l) }
                    name = ""
                    Task { note = await LicenceNotifications.schedule(l) ? nil : "Notifications are off for FinScout, so the date is saved but no reminder will appear. You can turn them on in Settings." }
                }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                if let note { Text(note).font(.footnote).foregroundStyle(Palette.attention) }
            }
        }
        .scrollContentBackground(.hidden).screenBackground().navigationTitle("License reminders").navigationBarTitleDisplayMode(.inline)
    }
}

struct GearView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var kind: GearItem.Kind = .lure
    var body: some View {
        Form {
            Section("Add gear") {
                TextField("Name", text: $name)
                Picker("Type", selection: $kind) { ForEach(GearItem.Kind.allCases, id: \.self) { Text($0.title).tag($0) } }
                Button("Add") { let g = GearItem(name: name.trimmingCharacters(in: .whitespaces), kind: kind); model.edit { $0.gear.append(g) }; name = "" }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Section("My gear") {
                if model.journal.gear.isEmpty { Text("Lures and bait you add here can be picked when you save a catch.").foregroundStyle(Palette.muted) }
                ForEach(model.journal.gear) { FactRow(label: $0.name, value: $0.kind.title) }.onDelete { i in model.edit { $0.gear.remove(atOffsets: i) } }
            }
        }
        .scrollContentBackground(.hidden).screenBackground().navigationTitle("My gear").navigationBarTitleDisplayMode(.inline)
    }
}

struct PrivacyView: View {
    @Environment(AppModel.self) private var model
    @State private var confirms = false
    @State private var exports = false
    @State private var done = false
    var body: some View {
        Form {
            Section("Stays on this iPhone") { Text("Your photos, catches, places, notes, gear and license dates. FinScout has no account and no server of its own. An iPhone backup may include your journal.") }
            Section("What is sent, and to whom") {
                Text("National Weather Service: a forecast position rounded to about a kilometer.")
                Text("NOAA and the U.S. Geological Survey: the ID of the station you see.")
                Text("Georgia DNR: a request for its whole public access list. Your position is not included.")
                Text("GitHub: a request for FinScout's public list of access closures.")
                Text("Apple Maps: what you search for, the map area you view, and the position of a public place when FinScout shows a picture of it.")
                Text("Google Maps: only if you tap Open in Google Maps, and then only that public place's position.")
                Text("Like any website, these services see your internet address.").foregroundStyle(Palette.muted)
            }
            Section { Button("Export my journal") { exports = true }; Button("Delete everything", role: .destructive) { confirms = true }
                if done { Text("Everything was deleted.").foregroundStyle(Palette.positive) } } footer: { Text("Deletes the journal, photos, saved places, settings and stored forecasts. Files you exported stay where you put them.") }
        }
        .scrollContentBackground(.hidden).screenBackground().navigationTitle("Privacy and your data").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $exports) { ExportView() }
        .confirmationDialog("Delete all FinScout data? This cannot be undone.", isPresented: $confirms, titleVisibility: .visible) { Button("Delete everything", role: .destructive) { Task { await model.deleteEverything(); done = true } } }
    }
}

struct SourcesView: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        List {
            Section("Live services") {
                OfficialLinkRow(title: "National Weather Service", subtitle: "Weather, forecasts and warnings", url: "https://www.weather.gov")
                OfficialLinkRow(title: "NOAA/NOS/CO-OPS", subtitle: "Tides and coastal water readings", url: "https://tidesandcurrents.noaa.gov")
                OfficialLinkRow(title: "U.S. Geological Survey", subtitle: "River flow, level and temperature", url: "https://waterdata.usgs.gov")
                if let l = model.data.liveAccess?.source { OfficialLinkRow(title: l.authority, subtitle: "\(l.title), read from its public map service", url: l.officialURL) }
            }
            sources("Rules", model.data.rules?.sources)
            sources("Access places", model.data.access?.sources)
            sources("Species facts", model.data.speciesSources)
            if !Scenery.credits.isEmpty { Section("Scenery") { ForEach(Scenery.credits, id: \.self) { c in OfficialLinkRow(title: c.caption ?? "Landscape", subtitle: [c.creator, c.licence, c.modifications].compactMap { $0 }.joined(separator: ", "), url: c.sourceURL ?? c.licenceURL) } } }
            let pictures = model.data.species.taxa.flatMap { t in t.images.map { (t.name, $0) } }
            if !pictures.isEmpty { Section("Pictures") { ForEach(pictures, id: \.1) { p in OfficialLinkRow(title: p.0, subtitle: "\(p.1.creator), \(p.1.licence)", url: p.1.sourceURL ?? p.1.licenceURL) } } }
            Section("Map outlines") { Text("State outlines from the U.S. Census Bureau, public domain.").font(.subheadline) }
            Section { Text("These agencies do not run or endorse FinScout.").font(.subheadline) }
        }
        .listRowBackground(Palette.raised)
        .scrollContentBackground(.hidden).screenBackground().navigationTitle("Sources and credits").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func sources(_ title: String, _ list: [Source]?) -> some View {
        if let list, !list.isEmpty { Section(title) { ForEach(list) { OfficialLinkRow(title: $0.title, subtitle: $0.authority, url: $0.officialURL) } } }
    }
}

struct HelpView: View {
    var body: some View {
        List {
            item("Can FinScout tell me I may keep a fish?", "It can tell you that a fish meets the rules it checked. It does not check your license, and it says so when a rule, a place or a measurement is missing.")
            item("Why does it say Cannot verify?", "Something is not confirmed: the species, the water, a measurement, your bag count, or the rule data itself. The screen lists the reasons.")
            item("Why must I use a ruler?", "A camera estimate can be off by an inch or more. That is too much near a size limit.")
            item("Is the activity rating a prediction?", "No. It is a simple rule of thumb from light, cloud and wind, marked as an experiment.")
            item("What works without a connection?", "The journal, species guide, saved places, official rule rows and any forecast you already loaded.")
            item("How should I handle a fish I release?", "Wet your hands, keep it in the water as much as you can, support its body, and let it swim off on its own.")
            item("In an emergency", "Call 911. FinScout is not an emergency service.")
        }
        .scrollContentBackground(.hidden).screenBackground().navigationTitle("Help and limits").navigationBarTitleDisplayMode(.inline)
    }
    private func item(_ q: String, _ a: String) -> some View { VStack(alignment: .leading, spacing: 6) { Text(q).font(.headline); Text(a).font(.subheadline).foregroundStyle(Palette.muted) }.padding(.vertical, 4).listRowBackground(Palette.raised) }
}
