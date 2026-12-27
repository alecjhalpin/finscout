import FinScoutCore
import MapKit
import SwiftUI

struct AccessDetailView: View {
    @Environment(AppModel.self) private var model
    var point: AccessPoint
    @State private var confirmsDirections = false
    @State private var scene: MKLookAroundScene?
    @State private var looksAround = false

    private var standing: AccessStanding { point.standing(on: model.today) }
    private var source: Source? { model.accessSource(point.sourceID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.m) {
                PlacePicture(point: point, size: CGSize(width: 400, height: 230)).frame(height: 230).clipShape(.rect(cornerRadius: Space.corner))
                    .overlay(alignment: .topTrailing) {
                        if scene != nil {
                            Button { looksAround = true } label: { Label("Look around", systemImage: "binoculars.fill").font(.footnote.weight(.bold)).foregroundStyle(Palette.onFill).padding(.horizontal, 12).frame(minHeight: 44).background(Palette.pineFill, in: .capsule) }
                                .buttonStyle(.plain).padding(10)
                        }
                    }
                if scene != nil { Text("Street-level pictures start at the nearest road Apple has driven, which may not be the entrance.").font(.footnote).foregroundStyle(Palette.muted) }
                VStack(alignment: .leading, spacing: 6) {
                    Text(point.name).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                    Text([point.waterbodyName, point.county.map { "\($0) County" }].compactMap { $0 }.joined(separator: ", ")).font(.subheadline).foregroundStyle(Palette.muted)
                    AccessBadge(standing: standing)
                }
                if !point.conditions.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Before you go").font(.headline)
                        PlaceConditions(point: point).font(.subheadline)
                    }
                    .panel()
                }
                if standing == .verifiedPublic && point.operation != .open {
                    Banner(kind: .attention, title: "Check for closures", message: "The agency lists this as public, but FinScout has not confirmed that it is open today.")
                } else if standing != .verifiedPublic {
                    Banner(kind: .attention, message: warning)
                }
                HStack(spacing: Space.s) {
                    Button { if standing == .verifiedPublic && point.coordinateQuality == .entrance { openDirections() } else { confirmsDirections = true } } label: {
                        Label("Directions", systemImage: "arrow.triangle.turn.up.right.diamond.fill")
                    }
                    .buttonStyle(.primary)
                    .disabled(standing == .closed || standing == .restricted)
                    Button { model.edit { $0.toggleSaved(point) } } label: {
                        Label(model.journal.isSaved(point.id) ? "Saved" : "Save", systemImage: model.journal.isSaved(point.id) ? "bookmark.fill" : "bookmark")
                    }
                    .buttonStyle(.secondary)
                }

                if standing != .closed && standing != .restricted {
                    Link(destination: point.googleMapsURL) { Label("Open in Google Maps", systemImage: "arrow.up.right.square") }.buttonStyle(.secondary)
                        .accessibilityIdentifier("googleMaps")
                    Text("Google Maps may show visitors' photos. It receives this public place's position, not yours from FinScout.").font(.footnote).foregroundStyle(Palette.muted)
                }
                Map(initialPosition: .region(.init(center: point.coordinate.clLocation, latitudinalMeters: 1_800, longitudinalMeters: 1_800)), interactionModes: []) {
                    Marker(point.name, systemImage: point.primaryKind.icon, coordinate: point.coordinate.clLocation).tint(Palette.pineFill)
                }
                .mapStyle(.hybrid(elevation: .realistic))
                .frame(height: 190)
                .clipShape(.rect(cornerRadius: Space.corner))
                .accessibilityLabel("Map of \(point.name)")

                SectionTitle(text: "What the agency says")
                VStack(spacing: 10) {
                    fact("Managed by", point.managingAgency)
                    fact("Access", point.kinds.map(\.title).joined(separator: ", ").nilIfEmpty)
                    fact("Entry fee", point.feeDescription ?? point.fee.text(yes: "Yes", no: "None"))
                    fact("Permit", point.permitDescription ?? point.permitRequired.text(yes: "Required", no: "Not required"))
                    fact("Hours", point.hours)
                    fact("Parking", point.amenities.parking.known)
                    fact("Restrooms", point.amenities.restrooms.known)
                    fact("Wheelchair access", point.amenities.wheelchairAccessible.known)
                    fact("Lighting", point.amenities.lighting.known)
                    fact("Position", point.coordinateQuality.title)
                    fact("Last checked", point.lastCheckedAt?.formatted(date: .abbreviated, time: .omitted))
                }
                .panel()
                if let notes = point.notes { Text(notes).font(.footnote).foregroundStyle(Palette.muted) }
                if let url = point.officialURL { OfficialLinkRow(title: "Agency page for this place", subtitle: "Closures, hours and rules", url: url).panel() }
                if let source { SectionTitle(text: "Source"); SourceStrip(source: source) }
                if let c = model.data.liveAccess?.closures, point.state == "GA" || point.id.hasPrefix("ga-") {
                    OfficialLinkRow(title: "Georgia DNR closures", subtitle: "FinScout last compared this page on \((model.closuresComparedAt ?? c.comparedAt).formatted(date: .abbreviated, time: .omitted)). Check it before you go.", url: c.url).panel()
                }
                rulesCard
                Button { UIPasteboard.general.string = "FinScout place report\nID: \(point.id)\nName: \(point.name)\nData version: \(model.data.access?.version ?? "unknown")\nWhat is wrong: " } label: {
                    Label("Copy a correction report", systemImage: "doc.on.clipboard")
                }
                .buttonStyle(.secondary)
                Text("Copies the place's ID so you can report a mistake to the agency or to FinScout. It holds nothing about you.").font(.footnote).foregroundStyle(Palette.muted)
            }
            .foregroundStyle(Palette.text)
            .padding(Space.gutter)
        }
        .solidBar(point.primaryKind.title)
        .screenBackground()
        .task { scene = await PlaceImagery.shared.scene(for: point) }
        .lookAroundViewer(isPresented: $looksAround, initialScene: scene)
        .navigationTitle(point.primaryKind.title)
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Check before you go", isPresented: $confirmsDirections, titleVisibility: .visible) {
            Button("Open in Apple Maps") { openDirections() }
        } message: { Text("\(point.coordinateQuality == .entrance ? "" : "The position may not be the entrance. ")Confirm that the place is open, and enter only where public access is posted.") }
    }

    private var rulesCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Fishing rules here", systemImage: "text.book.closed").font(.headline)
            Text("Access does not mean every species may be kept. Check the rules for the fish and the water.").font(.subheadline).foregroundStyle(Palette.muted)
            Button("Check a catch") { model.tab = .scan }.buttonStyle(.secondary)
        }
        .panel()
    }
    private var warning: String {
        switch standing {
        case .closed: "The agency lists this place as closed."
        case .restricted: "Access is restricted. Do not enter without permission."
        case .checkOverdue: "The last check is out of date. Confirm with the agency before you go."
        default: "FinScout has not confirmed that the public may enter here."
        }
    }
    private func fact(_ label: String, _ value: String?) -> FactRow { FactRow(label: label, value: value ?? "Not known", isUnknown: value == nil) }
    private func openDirections() { point.openDirections() }
}

extension AccessPoint {
    /// Google's documented Maps link: the app if it is installed, otherwise the website. Carries only this public point.
    var googleMapsURL: URL { URL(string: "https://www.google.com/maps/search/?api=1&query=\(latitude)%2C\(longitude)")! }
    @MainActor func openDirections() {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: coordinate.clLocation))
        item.name = name
        item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeDriving])
    }
    var coordinate: Coordinate { Coordinate(latitude: latitude, longitude: longitude) }
    var primaryKind: Kind { kinds.first ?? .other }
}
extension Coordinate { var clLocation: CLLocationCoordinate2D { .init(latitude: latitude, longitude: longitude) } }
extension AccessPoint.Kind {
    var icon: String {
        switch self {
        case .boatRamp: "sailboat.fill"
        case .carryInLaunch: "oar.2.crossed"
        case .pier, .dock: "water.waves"
        case .bank: "figure.fishing"
        case .other: "mappin"
        }
    }
}
extension AccessPoint.CoordinateQuality {
    var title: String { switch self { case .entrance: "Entrance"; case .facility: "The facility"; case .approximate: "Approximate"; case .centroid: "Center of the area" } }
}
extension TriState {
    func text(yes: String, no: String) -> String? { switch self { case .yes: yes; case .no: no; case .unknown: nil } }
}
extension Optional where Wrapped == TriState { var known: String? { self?.text(yes: "Yes", no: "No") } }

enum Format {
    static func distance(_ meters: Double, metric: Bool) -> String {
        let v = metric ? meters / 1_000 : meters / 1_609.344
        return "\(v.formatted(.number.precision(.fractionLength(v < 10 ? 1 : 0)))) \(metric ? "km" : "mi")"
    }
    static func temperature(fahrenheit f: Double, metric: Bool) -> String { metric ? "\(Int(((f - 32) * 5 / 9).rounded()))°C" : "\(Int(f.rounded()))°F" }
    static func temperature(celsius c: Double, metric: Bool) -> String { metric ? "\(Int(c.rounded()))°C" : "\(Int((c * 9 / 5 + 32).rounded()))°F" }
    static func length(_ l: LengthReading) -> String { "\(l.source == .physical ? "" : "about ")\(l.value) \(l.unit.rawValue)" }
    static func weight(_ w: WeightReading) -> String { "\(w.source == .physical ? "" : "about ")\(w.value) \(w.unit.rawValue)" }
}
