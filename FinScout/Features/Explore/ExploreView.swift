import FinScoutCore
import MapKit
import SwiftUI

struct ExploreView: View {
    @Environment(AppModel.self) private var model
    @State private var filter = AccessFilter()
    @State private var showsList = false
    @State private var searches = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showsFilters = false
    @State private var selectedID: String?
    @State private var detail: AccessPoint?
    @State private var camera: MapCameraPosition = .region(ExploreView.georgia)
    @State private var visible: MKCoordinateRegion = ExploreView.georgia
    @State private var origin: Coordinate?
    @State private var locationNote: String?
    @State private var hasPlacedCamera = false
    @State private var cardHeight: CGFloat = 330

    static let georgia = MKCoordinateRegion(center: .init(latitude: 32.9, longitude: -83.4), span: .init(latitudeDelta: 5.4, longitudeDelta: 5.0))

    private var points: [AccessPoint] {
        var all = model.accessPoints
        let known = Set(all.map(\.id))
        all += model.journal.savedAccess.filter { !known.contains($0.id) }
        return all
    }
    private var results: [(point: AccessPoint, meters: Double?)] {
        filter.apply(to: points, from: origin, saved: Set(model.journal.savedAccess.map(\.id)), today: model.today)
    }
    /// Matches the filter holds back because their access is not verified. A search must not claim a known place does not exist.
    private var heldBack: Int {
        guard !filter.includeUnverified, !filter.text.isEmpty else { return 0 }
        var wide = filter
        wide.includeUnverified = true
        return wide.apply(to: points, from: origin, saved: Set(model.journal.savedAccess.map(\.id)), today: model.today).count - results.count
    }
    @ViewBuilder private var heldBackButton: some View {
        let n = heldBack
        if n > 0 {
            Button { filter.includeUnverified = true } label: {
                Label(n == 1 ? "Show 1 match without verified access" : "Show \(n) matches without verified access", systemImage: "questionmark.circle")
            }
            .buttonStyle(.secondary).accessibilityIdentifier("showUnverified")
        }
    }
    /// Places in view as pins and groups. The chosen place keeps its own pin and is drawn last, on top.
    private func clusters(_ r: [(point: AccessPoint, meters: Double?)]) -> [PlaceCluster] {
        let c = visible.center, s = visible.span
        let inside = r.map(\.point).filter { $0.id == selectedID || abs($0.latitude - c.latitude) < s.latitudeDelta * 0.7 && abs($0.longitude - c.longitude) < s.longitudeDelta * 0.7 }
        return PlaceCluster.group(inside, latitudeSpan: s.latitudeDelta, selected: selectedID)
    }
    /// The places worth showing first: verified before the rest, then the nearest to the angler or to the middle of the map.
    private func nearby(_ r: [(point: AccessPoint, meters: Double?)]) -> [(point: AccessPoint, meters: Double?)] {
        let from = origin ?? Coordinate(latitude: visible.center.latitude, longitude: visible.center.longitude)
        func rank(_ p: AccessPoint) -> Int { p.standing(on: model.today) == .verifiedPublic ? 0 : 1 }
        let order = r.map { ($0, rank($0.point), from.meters(to: $0.point.coordinate)) }.sorted { ($0.1, $0.2) < ($1.1, $1.2) }
        return order.prefix(10).map(\.0)
    }

    var body: some View {
        let results = results
        NavigationStack {
            // The reader's size is what the screen offers. Measuring the map itself would feed the card's height back into itself.
            GeometryReader { screen in
                VStack(spacing: 0) {
                    header
                    liveStatus
                    if points.isEmpty {
                        ScrollView { NoAccessData() }
                    } else if showsList {
                        list(results)
                    } else {
                        map(results, cardLimit: max(200, screen.size.height * 0.52))
                    }
                }
                .frame(width: screen.size.width, height: screen.size.height, alignment: .top)
            }
            .screenBackground()
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $detail) { AccessDetailView(point: $0) }
            .task { await placeCamera(); await model.loadLiveAccess() }
            .sheet(isPresented: $showsFilters) { AccessFilterView(filter: $filter, hasOrigin: origin != nil) }
        }
        .onChange(of: selectedID) {
            guard let p = results.first(where: { $0.point.id == selectedID })?.point else { return }
            // Close enough to see the water's edge, unless the angler is already closer.
            let span = min(visible.span.latitudeDelta, 0.06)
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.6)) { camera = .region(.init(center: p.coordinate.clLocation, span: .init(latitudeDelta: span, longitudeDelta: span))) }
        }
        .sensoryFeedback(.selection, trigger: selectedID)
        .onChange(of: filter) { if let id = selectedID, !self.results.contains(where: { $0.point.id == id }) { selectedID = nil } }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                BrandLogo(isWide: true)
                Spacer()
                Button { withAnimation(.snappy) { searches.toggle(); if !searches { filter.text = "" } } } label: { RoundIcon(name: "magnifyingglass", isOn: searches) }
                    .accessibilityLabel("Search places").accessibilityIdentifier("searchPlaces")
                Button { withAnimation(.snappy) { showsList.toggle() } } label: { RoundIcon(name: showsList ? "map" : "list.bullet") }
                    .accessibilityLabel(showsList ? "Show the map" : "Show the list").accessibilityIdentifier("toggleList")
            }
            VStack(alignment: .leading, spacing: 2) {
                Text("Explore").font(.largeTitle.weight(.heavy)).accessibilityAddTraits(.isHeader)
                if !typeSize.isAccessibilitySize { Text("Find public access, plan a trip, and fish smarter.").font(.subheadline).foregroundStyle(Palette.muted) }
            }
            if searches { SearchField(prompt: "Find a lake, river or pier", text: $filter.text).onSubmit { let found = self.results.map(\.point); if !found.isEmpty { zoom(to: PlaceCluster(points: found)) } } }
            HStack(spacing: Space.s) {
                ScrollView(.horizontal) {
                    HStack(spacing: Space.s) {
                        Chip(title: "Access (\(results.count))", icon: "mappin.and.ellipse", isOn: filter.kinds.isEmpty && !filter.savedOnly) { filter.kinds = []; filter.savedOnly = false }
                        ForEach([AccessPoint.Kind.boatRamp, .bank, .pier, .carryInLaunch], id: \.self) { k in
                            Chip(title: k.chip, icon: nil, isOn: filter.kinds.contains(k)) {
                                if filter.kinds.remove(k) == nil { filter.kinds.insert(k) }
                            }
                        }
                        Chip(title: "Saved", icon: "bookmark", isOn: filter.savedOnly) { filter.savedOnly.toggle() }
                    }
                    .padding(.vertical, 1)
                }
                .scrollIndicators(.hidden)
                Button { showsFilters = true } label: { RoundIcon(name: "slider.horizontal.3", isOn: filter.activeCount > 0) }
                    .accessibilityLabel(filter.activeCount > 0 ? "Filters, \(filter.activeCount) on" : "Filters")
                    .accessibilityIdentifier("filters")
            }
        }
        .foregroundStyle(Palette.text)
        .padding(.horizontal, Space.gutter)
        .padding(.vertical, 10)
    }

    /// A failed load must never look like an empty map.
    @ViewBuilder private var liveStatus: some View {
        switch model.liveAccess {
        case .loading:
            HStack(spacing: 8) { ProgressView(); Text("Loading Georgia DNR places").font(.footnote) }.padding(.bottom, 8)
        case .failed(let e, let last):
            VStack(alignment: .leading, spacing: 6) {
                Banner(kind: .attention, title: last == nil ? "Georgia DNR places can't be loaded right now" : "Showing DNR places saved \(last!.fetchedAt.formatted(date: .abbreviated, time: .omitted))", message: "\(e.message) This map is not complete.")
                HStack {
                    Button("Try again") { Task { await model.loadLiveAccess(force: true) } }
                    Spacer()
                    if let u = model.data.liveAccess.flatMap({ URL(string: $0.source.officialURL) }) { Link("DNR map", destination: u) }
                }
                .font(.subheadline.weight(.semibold)).foregroundStyle(Palette.teal).frame(minHeight: 44)
            }
            .padding(.horizontal, Space.gutter)
        case .unavailable(let m): Banner(message: m).padding(.horizontal, Space.gutter)
        default: EmptyView()
        }
    }

    private func map(_ results: [(point: AccessPoint, meters: Double?)], cardLimit: CGFloat) -> some View {
        Map(position: $camera, selection: $selectedID) {
            UserAnnotation()
            ForEach(clusters(results)) { group in
                if group.points.count > 1 {
                    Annotation("", coordinate: group.center.clLocation) {
                        Button { zoom(to: group) } label: { ClusterPin(count: group.points.count) }.buttonStyle(.plain)
                            .accessibilityLabel("\(group.points.count) places close together").accessibilityHint("Zooms in")
                    }
                } else if let p = group.points.first {
                    Annotation(p.name, coordinate: p.coordinate.clLocation, anchor: .bottom) {
                        MapPin(icon: p.primaryKind.icon, isSelected: p.id == selectedID, standing: p.standing(on: model.today))
                            .accessibilityLabel("\(p.name), \(p.standing(on: model.today).title)")
                    }
                    // Only the chosen place is named while a card is open, so the name and the card always agree.
                    .annotationTitles(selectedID == nil || p.id == selectedID ? .automatic : .hidden)
                    .tag(p.id)
                }
            }
        }
        .mapStyle(.standard(elevation: .realistic, pointsOfInterest: .excludingAll))
        .onMapCameraChange(frequency: .onEnd) { visible = $0.region }
        .overlay(alignment: .topTrailing) {
            Button { Task { await recenter() } } label: {
                Image(systemName: model.location.isLocating ? "ellipsis" : "location.fill").font(.headline).frame(width: 48, height: 48)
                    .background(Palette.raised, in: .circle).overlay(Circle().strokeBorder(Palette.border))
            }
            .foregroundStyle(Palette.pine)
            .padding(12)
            .accessibilityLabel("Show my location")
        }
        .overlay(alignment: .top) {
            if let locationNote {
                VStack(alignment: .leading, spacing: 0) {
                    Banner(kind: .attention, message: locationNote)
                    if model.location.problem == .denied, let u = URL(string: UIApplication.openSettingsURLString) { Link("Open Settings", destination: u).font(.subheadline.weight(.bold)).foregroundStyle(Palette.pine).padding(.horizontal, 12).frame(minHeight: 44) }
                }
                .background(Palette.surface, in: .rect(cornerRadius: 12))
                    .padding(12).padding(.trailing, 56)
                    .onTapGesture { self.locationNote = nil }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: 12) {
                Capsule().fill(Palette.muted.opacity(0.45)).frame(width: 44, height: 5).accessibilityHidden(true)
                mapPanel(results, cardLimit: cardLimit)
            }
            .foregroundStyle(Palette.text)
            .padding(.top, 10).padding(.bottom, 12)
            .background(Palette.surface, in: .rect(topLeadingRadius: 26, topTrailingRadius: 26))
            .animation(.snappy, value: selectedID)
        }
    }

    @ViewBuilder private func mapPanel(_ results: [(point: AccessPoint, meters: Double?)], cardLimit: CGFloat) -> some View {
        if let hit = results.first(where: { $0.point.id == selectedID }) {
            // Long hours or permit limits, or large text, can make the card taller than the map. It scrolls then, and nothing is cut.
            ScrollView {
                PlaceCard(point: hit.point, meters: hit.meters, onClose: { selectedID = nil }) { detail = hit.point }
                    .padding(.horizontal, Space.gutter)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { cardHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .frame(height: min(cardHeight, cardLimit))
        } else if results.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("No places match").font(.headline)
                Text("Try fewer filters or another name.").font(.subheadline).foregroundStyle(Palette.muted)
                heldBackButton
                Button("Clear filters") { filter = AccessFilter() }.buttonStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.gutter)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(results.count == 1 ? "1 place" : "\(results.count) places").font(.title3.weight(.bold))
                    Spacer()
                    if origin == nil {
                        Button { Task { await recenter() } } label: { Label("Near me", systemImage: "location").font(.subheadline.weight(.bold)).frame(minHeight: 44).contentShape(.rect) }
                            .buttonStyle(.plain).foregroundStyle(Palette.pine).accessibilityIdentifier("nearMe")
                    } else { Text("Nearest first").font(.subheadline).foregroundStyle(Palette.muted) }
                }
                .padding(.horizontal, Space.gutter)
                heldBackButton.padding(.horizontal, Space.gutter)
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(nearby(results), id: \.point.id) { r in
                            Button { selectedID = r.point.id } label: { SmallPlaceCard(point: r.point, meters: r.meters) }.buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Space.gutter)
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Listed as public by the agencies. A missing place does not mean there is no access.")
                    if case .loaded(let f, _) = model.liveAccess, let s = model.data.liveAccess?.source {
                        Text("Access data: \(s.authority), read \(f.fetchedAt.formatted(date: .abbreviated, time: .omitted)), and US federal agencies. Coastal spots: Georgia DNR, Coastal Resources Division.")
                    }
                }
                .font(.caption).foregroundStyle(Palette.muted).padding(.horizontal, Space.gutter)
            }
        }
    }

    private func list(_ results: [(point: AccessPoint, meters: Double?)]) -> some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                if results.isEmpty {
                    StateMessage(icon: "line.3.horizontal.decrease.circle", title: "No places match", message: "Try fewer filters or another name.") {
                        Button("Clear filters") { filter = AccessFilter() }.buttonStyle(.secondary)
                    }
                }
                heldBackButton
                ForEach(results, id: \.point.id) { r in
                    Button { detail = r.point } label: { AccessSummary(point: r.point, meters: r.meters).panel() }.buttonStyle(.plain)
                }
            }
            .padding(Space.gutter)
        }
        .refreshable { await Task { await model.loadLiveAccess(force: true) }.value }
    }

    /// Opens where the angler is when location is already allowed, else at their forecast place, else on the state. Never prompts by itself.
    private func placeCamera() async {
        guard !hasPlacedCamera else { return }
        hasPlacedCamera = true
        if !model.isDemo, model.location.isAllowed { await recenter(); return }
        if let p = model.preferences.forecastPlace { camera = .region(.init(center: p.coordinate.clLocation, latitudinalMeters: 60_000, longitudinalMeters: 60_000)) }
    }
    private func zoom(to group: PlaceCluster) {
        let lat = group.points.map(\.latitude), lon = group.points.map(\.longitude)
        // One place needs its surroundings. A group needs only enough room to pull its pins apart.
        let least = group.points.count == 1 ? 0.05 : 0.0015
        let span = MKCoordinateSpan(latitudeDelta: max(least, (lat.max()! - lat.min()!) * 1.7), longitudeDelta: max(least, (lon.max()! - lon.min()!) * 1.7))
        let middle = CLLocationCoordinate2D(latitude: (lat.max()! + lat.min()!) / 2, longitude: (lon.max()! + lon.min()!) / 2)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.5)) { camera = .region(.init(center: middle, span: span)) }
    }

    private func recenter() async {
        locationNote = nil
        if let f = await model.location.locate() {
            origin = f.coordinate
            withAnimation { camera = .region(.init(center: f.coordinate.clLocation, latitudinalMeters: 60_000, longitudinalMeters: 60_000)) }
        } else { locationNote = model.location.problem?.message }
    }
}

private struct NoAccessData: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        StateMessage(icon: "mappin.slash", title: "No access list yet", message: model.data.problems[AppData.accessFile] ?? "This version of FinScout has no reviewed public access places.") {
            if let s = model.data.directory?.states.first(where: { $0.jurisdictionID == (model.preferences.homeJurisdictionID ?? "us-ga") }) {
                OfficialLinkRow(title: s.agency, subtitle: "Official fishing page for \(s.name)", url: s.regulationsURL).panel()
            }
        }
    }
}

struct AccessSummary: View {
    @Environment(AppModel.self) private var model
    var point: AccessPoint
    var meters: Double?
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: point.primaryKind.icon).font(.title3).frame(width: 44, height: 44)
                .foregroundStyle(Palette.onFill).background(Palette.pineFill, in: .rect(cornerRadius: 12)).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(point.name).font(.headline).multilineTextAlignment(.leading)
                Text([point.kinds.map(\.title).joined(separator: ", "), point.waterbodyName].compactMap { $0?.nilIfEmpty }.joined(separator: " on "))
                    .font(.subheadline).foregroundStyle(Palette.muted).multilineTextAlignment(.leading)
                AccessBadge(standing: point.standing(on: model.today))
                if let meters { Text("\(Format.distance(meters, metric: model.preferences.usesMetric)) in a straight line").font(.footnote).foregroundStyle(Palette.muted) }
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Palette.text)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct AccessBadge: View {
    var standing: AccessStanding
    var body: some View {
        switch standing {
        case .verifiedPublic: StatusBadge(icon: "checkmark.seal.fill", text: standing.title, tint: Palette.positive)
        case .checkOverdue: StatusBadge(icon: "clock.badge.exclamationmark", text: standing.title, tint: Palette.attention)
        case .closed: StatusBadge(icon: "xmark.octagon.fill", text: standing.title, tint: Palette.failure)
        case .restricted: StatusBadge(icon: "lock.fill", text: standing.title, tint: Palette.failure)
        case .unverified: StatusBadge(icon: "questionmark.circle.fill", text: standing.title, tint: Palette.attention)
        }
    }
}

struct AccessFilterView: View {
    @Binding var filter: AccessFilter
    var hasOrigin: Bool
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section("Water") {
                    Picker("Type", selection: $filter.water) {
                        Text("Any").tag(WaterClass?.none)
                        ForEach(WaterClass.allCases, id: \.self) { Text($0.title).tag(WaterClass?.some($0)) }
                    }
                }
                Section {
                    Toggle("Wheelchair accessible", isOn: $filter.wheelchairAccessible)
                    Toggle("No entry fee", isOn: $filter.noFee)
                } header: { Text("Facilities") } footer: { Text("Only places whose agency states this are shown. Unknown is not treated as yes.") }
                Section {
                    Picker("Distance", selection: $filter.withinMeters) {
                        Text("Any").tag(Double?.none)
                        ForEach([10.0, 25, 50, 100], id: \.self) { Text("\(Int($0)) miles").tag(Double?.some($0 * 1_609.344)) }
                    }
                    .disabled(!hasOrigin)
                } footer: { if !hasOrigin { Text("Tap the location button on the map first.") } }
                Section {
                    Toggle("Include places not verified", isOn: $filter.includeUnverified)
                } footer: { Text("Also shows closed, restricted and unconfirmed places, each labeled. Do not assume you may enter them.") }
            }
            .scrollContentBackground(.hidden)
            .screenBackground()
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Reset") { let t = filter.text; filter = AccessFilter(); filter.text = t } }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
        .presentationDetents([.large])
    }
}
