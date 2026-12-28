import Charts
import FinScoutCore
import MapKit
import SwiftUI

struct JournalView: View {
    @Environment(AppModel.self) private var model
    @State private var section: Section = .catches
    @State private var query = CatchQuery()
    @State private var showsFilters = false
    @State private var showsMap = false
    @State private var showsExport = false
    @State private var editing: CatchSession?
    @State private var newTrip = false
    @State private var showsList = false
    @State private var searches = false
    @Environment(\.dynamicTypeSize) private var typeSize

    enum Section: String, CaseIterable { case catches = "Catches", trips = "Trips", stats = "Stats" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.m) {
                    SceneHeader(title: "Catch Journal", subtitle: "Your fishing log, photos and records, only on this iPhone.")
                    VStack(alignment: .leading, spacing: Space.m) {
                        if let p = model.journalProblem { Banner(kind: .failure, title: "Journal problem", message: p) }
                        Segments(options: Section.allCases.map { ($0, $0.rawValue, nil) }, selection: $section)
                        switch section {
                        case .catches: catches
                        case .trips: TripsSection(newTrip: $newTrip)
                        case .stats: StatsSection()
                        }
                    }
                    .padding(.horizontal, Space.gutter)
                }
                .padding(.bottom, Space.xl)
            }
            .safeAreaInset(edge: .bottom) { if section == .catches, !model.journal.catches.isEmpty, model.recentlyDeleted == nil { logButton } }
            .ignoresSafeArea(edges: .top)
            .compactBar("Catch Journal")
            .foregroundStyle(Palette.text)
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: CatchRecord.ID.self) { CatchDetailView(id: $0) }
            .navigationDestination(for: Trip.self) { TripView(id: $0.id) }
            .sheet(isPresented: $showsFilters) { CatchFilterView(query: $query) }
            .sheet(isPresented: $showsExport) { ExportView() }
            .navigationDestination(isPresented: $showsMap) { CatchMapView() }
            .fullScreenCover(item: $editing) { CatchFlow(session: $0, start: .details) }
        }
        .safeAreaInset(edge: .bottom) {
            if let gone = model.recentlyDeleted {
                HStack {
                    Text("Deleted \(gone.speciesName ?? "catch")").font(.subheadline)
                    Spacer()
                    Button("Undo") { model.undoDelete() }.font(.subheadline.weight(.bold))
                }
                .foregroundStyle(Palette.onFill)
                .padding(.horizontal, 16).frame(minHeight: 50).background(Palette.pineFill, in: .rect(cornerRadius: 14)).padding(12)
                .task(id: gone.id) { try? await Task.sleep(for: .seconds(8)); if !Task.isCancelled { model.discardDeleted() } }
            }
        }
    }

    @ViewBuilder private var catches: some View {
        if model.journal.catches.isEmpty {
            StateMessage(icon: "book.closed", title: "No catches yet", message: "Scan a fish or add one by hand. Photos, places and notes stay on this iPhone unless you share them.") {
                Button("Scan a fish") { model.tab = .scan }.buttonStyle(.action)
                Button("Add by hand") { editing = CatchSession(new: model.newDraft()) }.buttonStyle(.secondary)
            }
            .panel()
        } else {
            let found = query.apply(to: model.journal.catches)
            HStack(spacing: Space.s) {
                Text(count(found.count)).font(.title3.weight(.bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { withAnimation(.snappy) { searches.toggle(); if !searches { query.text = "" } } } label: { RoundIcon(name: "magnifyingglass", isOn: searches) }.accessibilityLabel("Search catches")
                Button { showsFilters = true } label: { RoundIcon(name: "line.3.horizontal.decrease", isOn: query.isActive) }.accessibilityLabel(query.isActive ? "Filters on" : "Filters")
                Menu {
                    Button { showsList.toggle() } label: { Label(showsList ? "Show as pictures" : "Show as a list", systemImage: showsList ? "square.grid.3x3" : "list.bullet") }
                    Button { showsMap = true } label: { Label("My private map", systemImage: "map") }
                    Button { showsExport = true } label: { Label("Export", systemImage: "square.and.arrow.up") }
                } label: { RoundIcon(name: "ellipsis") }
                .accessibilityLabel("More")
            }
            .buttonStyle(.plain)
            if searches { SearchField(prompt: "Species, place, bait or note", text: $query.text) }
            if found.isEmpty {
                StateMessage(icon: "magnifyingglass", title: "No matching catches", message: "Try another word or clear the filters.") { Button("Clear") { query = CatchQuery() }.buttonStyle(.secondary) }.panel()
            }
            if showsList {
                LazyVStack(spacing: 12) { ForEach(found) { c in NavigationLink(value: c.id) { CatchCard(record: c) }.buttonStyle(.plain) } }
            } else {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: typeSize.isAccessibilitySize ? 1 : typeSize > .xLarge ? 2 : 3), spacing: 18) {
                    ForEach(found) { c in NavigationLink(value: c.id) { CatchTile(record: c) }.buttonStyle(.plain) }
                }
            }
        }
    }
    private func count(_ shown: Int) -> String {
        let n = model.journal.catches.count
        return shown == n ? "\(n) \(n == 1 ? "Catch" : "Catches")" : "\(shown) of \(n) Catches"
    }
    private var logButton: some View {
        Menu {
            Button { model.tab = .scan } label: { Label("Scan a fish", systemImage: "camera") }
            Button { editing = CatchSession(new: model.newDraft()) } label: { Label("Add by hand", systemImage: "square.and.pencil") }
        } label: {
            Label("Log a Catch", systemImage: "plus").font(.headline).foregroundStyle(Palette.onFill)
                .padding(.horizontal, 30).frame(minHeight: 52).background(Palette.clayFill, in: .capsule)
                .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
        }
        .padding(.bottom, 10)
        .accessibilityIdentifier("logCatch")
    }
}

/// One square in the photo grid.
struct CatchTile: View {
    var record: CatchRecord
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Color.clear.aspectRatio(1.18, contentMode: .fit)
                .overlay { CatchPhoto(id: record.photoIDs.first, pixels: 500) }
                .clipShape(.rect(cornerRadius: 12))
                .padding(.bottom, 3)
            Text(record.speciesName ?? "Not identified").font(.subheadline.weight(.bold)).lineLimit(2)
            if let l = record.length { Text(Format.length(l)).font(.footnote.weight(.semibold)) }
            Text(record.caughtAt.formatted(record.style(.dateTime.month(.abbreviated).day().year()))).font(.footnote).foregroundStyle(Palette.muted)
        }
        .foregroundStyle(Palette.text)
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct CatchCard: View {
    @Environment(AppModel.self) private var model
    var record: CatchRecord
    var body: some View {
        HStack(spacing: 14) {
            CatchPhoto(id: record.photoIDs.first, pixels: 300).frame(width: 92, height: 92).clipShape(.rect(cornerRadius: 12))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.speciesName ?? "Not identified").font(.headline)
                Text(record.caughtAt.formatted(record.style(.dateTime.month(.abbreviated).day().year().hour().minute()))).font(.subheadline).foregroundStyle(Palette.muted)
                let size = [record.length.map(Format.length), record.weight.map(Format.weight)].compactMap { $0 }.joined(separator: ", ")
                if !size.isEmpty { Text(size).font(.subheadline.weight(.semibold)) }
                if let n = record.place.name { Label(n, systemImage: "mappin").font(.footnote).foregroundStyle(Palette.muted) }
                if record.disposition != .notRecorded { Label(record.disposition.title, systemImage: record.disposition == .kept ? "basket" : "arrow.uturn.left").font(.footnote.weight(.semibold)).foregroundStyle(Palette.teal) }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.text)
        .panel(padding: 12)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
extension CatchRecord {
    /// Dates read as they did where the fish was caught.
    func style(_ s: Date.FormatStyle) -> Date.FormatStyle { var s = s; s.timeZone = timeZone; return s }
}

struct CatchFilterView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Binding var query: CatchQuery
    var body: some View {
        let known = Dictionary(model.journal.catches.compactMap { c in c.taxonID.map { ($0, c.speciesName ?? $0) } }, uniquingKeysWith: { a, _ in a }).sorted { $0.value < $1.value }
        NavigationStack {
            Form {
                Picker("Species", selection: $query.taxonID) { Text("Any").tag(TaxonID?.none); ForEach(known, id: \.key) { Text($0.value).tag(TaxonID?.some($0.key)) } }
                Picker("Kept or released", selection: $query.disposition) { Text("Any").tag(Disposition?.none); ForEach(Disposition.allCases, id: \.self) { Text($0.title).tag(Disposition?.some($0)) } }
                day("From", $query.from)
                day("To", $query.to)
            }
            .scrollContentBackground(.hidden).screenBackground()
            .navigationTitle("Filter catches").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Reset") { let t = query.text; query = CatchQuery(); query.text = t } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
    @ViewBuilder private func day(_ title: String, _ value: Binding<CalendarDate?>) -> some View {
        Toggle(title, isOn: Binding(get: { value.wrappedValue != nil }, set: { value.wrappedValue = $0 ? model.today : nil }))
        if let v = value.wrappedValue {
            DatePicker("\(title) date", selection: Binding(get: { v.startOfDay(in: .current) }, set: { value.wrappedValue = CalendarDate($0, in: .current) }), displayedComponents: .date)
        }
    }
}

struct CatchDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var id: UUID
    @State private var editing: CatchSession?
    @State private var confirmsDelete = false
    @State private var shares = false

    var body: some View {
        if let c = model.journal.catches.first(where: { $0.id == id }) { content(c) } else { StateMessage(icon: "trash", title: "This catch was deleted", message: "Go back to your journal.").screenBackground() }
    }
    private func content(_ c: CatchRecord) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                TabView { ForEach(c.photoIDs.isEmpty ? [""] : c.photoIDs, id: \.self) { p in CatchPhoto(id: p.nilIfEmpty, pixels: 1_400, isWhole: true) } }
                    .tabViewStyle(.page).frame(height: 280).clipShape(.rect(cornerRadius: Space.corner))
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.speciesName ?? "Not identified").font(.title.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text(c.caughtAt.formatted(c.style(.dateTime.weekday(.wide).month(.wide).day().year().hour().minute()))).font(.subheadline).foregroundStyle(Palette.muted)
                }
                VStack(spacing: 10) {
                    FactRow(label: "Outcome", value: c.disposition.title)
                    FactRow(label: "Length", value: c.length.map { "\(Format.length($0)), \($0.method.title.lowercased())" } ?? "Not recorded", isUnknown: c.length == nil)
                    FactRow(label: "Weight", value: c.weight.map(Format.weight) ?? "Not recorded", isUnknown: c.weight == nil)
                    FactRow(label: "Where", value: c.place.summary(model.data))
                    if let b = c.bait { FactRow(label: "Bait or lure", value: b) }
                    if let t = c.technique { FactRow(label: "Technique", value: t) }
                    if let t = model.journal.trips.first(where: { $0.id == c.tripID }) { FactRow(label: "Trip", value: t.name) }
                }
                .panel()
                if let n = c.notes { Text(n).panel() }
                if let v = c.lastVerdict {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Rule check when saved").font(.footnote).foregroundStyle(Palette.muted)
                        Text(v.title).font(.headline)
                        Text("Rule data \(c.rulePackVersion ?? "unknown"). Rules change, so check again for a new catch.").font(.footnote).foregroundStyle(Palette.muted)
                    }
                    .panel()
                }
                if let f = c.place.fix {
                    Map(initialPosition: .region(.init(center: f.coordinate.clLocation, latitudinalMeters: 1_500, longitudinalMeters: 1_500)), interactionModes: []) { Marker("Catch", coordinate: f.coordinate.clLocation).tint(Palette.clayFill) }
                        .frame(height: 170).clipShape(.rect(cornerRadius: Space.corner))
                    Label("The position is private and is left out when you share.", systemImage: "lock.fill").font(.footnote).foregroundStyle(Palette.muted)
                }
                Button { shares = true } label: { Label("Share a catch card", systemImage: "square.and.arrow.up") }.buttonStyle(.secondary)
                if !c.corrections.isEmpty {
                    SectionTitle(text: "Changes")
                    VStack(alignment: .leading, spacing: 8) { ForEach(c.corrections, id: \.self) { Text("\($0.at.formatted(date: .abbreviated, time: .shortened)): \($0.summary)").font(.footnote) } }.panel()
                }
            }
            .foregroundStyle(Palette.text)
            .padding(Space.gutter)
        }
        .solidBar(c.speciesName ?? "Not identified")
        .screenBackground()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) { Button("Edit") { editing = CatchSession(editing: c) } }
            ToolbarItem(placement: .destructiveAction) { Button { confirmsDelete = true } label: { Image(systemName: "trash") }.accessibilityLabel("Delete catch") }
        }
        .confirmationDialog("Delete this catch and its photos?", isPresented: $confirmsDelete, titleVisibility: .visible) { Button("Delete", role: .destructive) { model.deleteCatch(id); dismiss() } }
        .fullScreenCover(item: $editing) { CatchFlow(session: $0, start: .details) }
        .sheet(isPresented: $shares) { ShareCardView(record: c) }
    }
}

struct CatchMapView: View {
    @Environment(AppModel.self) private var model
    @State private var selected: UUID?
    var body: some View {
        let placed = model.journal.catches.filter { $0.place.fix != nil }
        Group {
            if placed.isEmpty {
                ScrollView { StateMessage(icon: "map", title: "No positions saved", message: "Only catches where you chose to keep the exact position show here. You can choose that when you pick the place.") }
            } else {
                Map(selection: $selected) { ForEach(placed) { c in Marker(c.speciesName ?? "Not identified", systemImage: "fish", coordinate: c.place.fix!.coordinate.clLocation).tint(Palette.clayFill).tag(c.id) } }
                    .safeAreaInset(edge: .bottom) { if let id = selected, let c = placed.first(where: { $0.id == id }) { NavigationLink(value: c.id) { CatchCard(record: c) }.buttonStyle(.plain).padding(12) } }
            }
        }
        .screenBackground()
        .navigationTitle("My private map").navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Sharing

struct ExportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var includesLocation = false
    @State private var includesNotes = false
    @State private var file: URL?
    var body: some View {
        NavigationStack {
            Form {
                Section { Toggle("Include places and positions", isOn: $includesLocation) } footer: { Text(includesLocation ? "Anyone who gets this file can see where you fish." : "The file leaves out the place and position of each catch.") }
                Section { Toggle("Include notes", isOn: $includesNotes) } footer: { Text(includesNotes ? "Notes are included as you wrote them. Check them for the name of a spot." : "The file leaves out your notes, because they may name a spot. Bait and technique are included.") }
                Section { if let file { ShareLink(item: file) { Label("Export \(model.journal.catches.count) catches as CSV", systemImage: "square.and.arrow.up") } } } footer: { Text("Opens in Numbers, Excel and other spreadsheets. Photos are not included.") }
            }
            .scrollContentBackground(.hidden).screenBackground()
            .navigationTitle("Export journal").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: [includesLocation, includesNotes]) {
                let u = FileManager.default.temporaryDirectory.appending(path: "FinScout-journal.csv")
                file = nil
                if (try? CSVExport(includesLocation: includesLocation, includesNotes: includesNotes).csv(model.journal.catches).write(to: u, atomically: true, encoding: .utf8)) != nil { file = u }
            }
            .onDisappear { if let file { try? FileManager.default.removeItem(at: file) } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A picture made on the device. It never holds a place or a position.
struct ShareCardView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var record: CatchRecord
    @State private var showsSize = true
    @State private var image: Image?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Space.m) {
                    if let image { image.resizable().scaledToFit().clipShape(.rect(cornerRadius: 18)).accessibilityLabel("Catch card for \(record.speciesName ?? "a fish")") } else { ProgressView().frame(height: 300) }
                    Toggle("Show the size", isOn: $showsSize).panel(padding: 14)
                    Text("The card leaves out where you were.").font(.footnote).foregroundStyle(Palette.muted)
                    if let image { ShareLink(item: image, preview: SharePreview(record.speciesName ?? "My catch", image: image)) { Label("Share", systemImage: "square.and.arrow.up") }.buttonStyle(.action) }
                }
                .padding(Space.gutter)
            }
            .screenBackground()
            .navigationTitle("Catch card").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task(id: showsSize) {
                let photo = record.photoIDs.first.flatMap { model.photos.image($0, pixels: 1_200) }
                let r = ImageRenderer(content: CardArt(record: record, photo: photo, showsSize: showsSize).environment(\.colorScheme, .light))
                r.scale = 3
                image = r.uiImage.map(Image.init(uiImage:))
            }
        }
    }
}
private struct CardArt: View {
    var record: CatchRecord
    var photo: UIImage?
    var showsSize: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack { if let photo { Image(uiImage: photo).resizable().scaledToFill() } else { RiverScene() } }.frame(width: 360, height: 340).clipped()
            VStack(alignment: .leading, spacing: 6) {
                Text(record.speciesName ?? "My catch").font(.system(size: 28, weight: .bold))
                Text(record.caughtAt.formatted(record.style(.dateTime.month(.wide).day().year()))).font(.system(size: 15))
                if showsSize, let s = [record.length.map(Format.length), record.weight.map(Format.weight)].compactMap({ $0 }).joined(separator: ", ").nilIfEmpty { Text(s).font(.system(size: 18, weight: .semibold)) }
                BrandLogo(tint: .white, isWide: true).padding(.top, 10)
            }
            .foregroundStyle(.white).padding(22).frame(width: 360, alignment: .leading).background(Color(red: 0.09, green: 0.3, blue: 0.24))
        }
        .frame(width: 360)
    }
}

// MARK: Stats

private struct StatsSection: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        let s = JournalStatistics(model.journal.catches)
        if s.total == 0 { StateMessage(icon: "chart.bar", title: "Nothing to count yet", message: "Your numbers appear after your first catch.").panel() } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: 12)], spacing: 12) {
                StatTile(value: "\(s.total)", label: "Catches", icon: "fish")
                StatTile(value: "\(s.species)", label: "Species", icon: "square.grid.2x2")
                StatTile(value: "\(s.released)", label: "Released", icon: "arrow.uturn.left")
                StatTile(value: "\(s.kept)", label: "Kept", icon: "basket")
            }
            SectionTitle(text: "By month")
            Chart(s.months) { m in
                BarMark(x: .value("Month", date(m), unit: .month), y: .value("Catches", m.count)).foregroundStyle(Palette.teal).cornerRadius(4)
            }
            .chartYAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
            .frame(height: 180).panel()
            .accessibilityLabel("Catches by month")
            SectionTitle(text: "Personal bests")
            VStack(spacing: 14) {
                ForEach(s.bests) { b in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(b.speciesName).font(.headline)
                        FactRow(label: "Longest", value: b.longest?.length.map(Format.length) ?? "No ruler length", isUnknown: b.longest == nil)
                        FactRow(label: "Heaviest", value: b.heaviest?.weight.map(Format.weight) ?? "No scale weight", isUnknown: b.heaviest == nil)
                    }
                    if b.id != s.bests.last?.id { Divider() }
                }
                if s.bests.isEmpty { Text("Confirm a species to start a record.").font(.subheadline).foregroundStyle(Palette.muted) }
            }
            .panel()
            Text("Bests use total length from a ruler and weight from a scale. Estimates do not count.").font(.footnote).foregroundStyle(Palette.muted)
            if s.favouriteBait != nil || s.favouritePlace != nil {
                VStack(spacing: 10) {
                    if let b = s.favouriteBait { FactRow(label: "Most used bait", value: "\(b.name), \(b.count) catches") }
                    if let p = s.favouritePlace { FactRow(label: "Most visited", value: "\(p.name), \(p.count) catches") }
                }
                .panel()
            }
        }
    }
    private func date(_ m: JournalStatistics.Month) -> Date { Calendar.current.date(from: DateComponents(year: m.year, month: m.month, day: 1)) ?? .distantPast }
}
