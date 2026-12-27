import FinScoutCore
import MapKit
import SwiftUI

/// Street-level imagery where Apple has it, otherwise a satellite view. Each says what it is; neither poses as a photo of the ramp.
@MainActor final class PlaceImagery {
    struct Picture { var image: UIImage; var isStreetLevel: Bool }
    static let shared = PlaceImagery()
    private var found: [String: Picture] = [:]
    private var order: [String] = []

    func cached(_ id: String) -> Picture? { found[id] }
    func scene(for p: AccessPoint) async -> MKLookAroundScene? { try? await MKLookAroundSceneRequest(coordinate: p.coordinate.clLocation).scene }

    func picture(for p: AccessPoint, size: CGSize) async -> Picture? {
        if let hit = found[p.id] { return hit }
        var made: Picture?
        if let street = await streetLevel(p.coordinate.clLocation, size) { made = Picture(image: street, isStreetLevel: true) }
        else if !Task.isCancelled, let above = await satellite(p.coordinate.clLocation, size) { made = Picture(image: above, isStreetLevel: false) }
        guard let made else { return nil }
        found[p.id] = made
        order.append(p.id)
        if order.count > 60 { found[order.removeFirst()] = nil }
        return made
    }

    private func streetLevel(_ c: CLLocationCoordinate2D, _ size: CGSize) async -> UIImage? {
        guard let scene = try? await MKLookAroundSceneRequest(coordinate: c).scene else { return nil }
        let o = MKLookAroundSnapshotter.Options()
        o.size = size
        return try? await MKLookAroundSnapshotter(scene: scene, options: o).snapshot.image
    }

    private func satellite(_ c: CLLocationCoordinate2D, _ size: CGSize) async -> UIImage? {
        let o = MKMapSnapshotter.Options()
        o.region = MKCoordinateRegion(center: c, latitudinalMeters: 420, longitudinalMeters: 420)
        o.size = size
        o.preferredConfiguration = MKImageryMapConfiguration()
        let s = MKMapSnapshotter(options: o)
        let image = await withCheckedContinuation { done in s.start { shot, _ in done.resume(returning: shot?.image) } }
        withExtendedLifetime(s) {}
        return image
    }
}

struct PlacePicture: View {
    @Environment(AppModel.self) private var model
    var point: AccessPoint
    var size: CGSize
    var isLabelled = true
    @State private var picture: PlaceImagery.Picture?
    @State private var failed = false
    var body: some View {
        let shown = picture ?? PlaceImagery.shared.cached(point.id)
        Color.clear
            .overlay {
                if let shown { Image(uiImage: shown.image).resizable().scaledToFill() } else {
                    ZStack {
                        Palette.sage
                        if failed { Image(systemName: point.primaryKind.icon).font(.largeTitle).foregroundStyle(Palette.pine) } else { ProgressView() }
                    }
                }
            }
            .clipped().contentShape(.rect)
            .overlay(alignment: .bottomTrailing) {
                if let shown, isLabelled || shown.isStreetLevel { PictureLabel(text: shown.isStreetLevel ? "Street view nearby, Apple" : "Satellite view, Apple").padding(10) }
            }
            .task(id: point.id) {
                failed = false
                picture = await PlaceImagery.shared.picture(for: point, size: size)
                failed = picture == nil
            }
            .accessibilityElement()
            .accessibilityLabel(shown.map { $0.isStreetLevel ? "Street-level picture near \(point.name)" : "Satellite view of \(point.name)" } ?? "No picture of \(point.name)")
    }
}

struct MapPin: View {
    var icon: String
    var isSelected: Bool
    var standing: AccessStanding
    private var fill: Color {
        switch standing {
        case .verifiedPublic: Color(red: 0.12, green: 0.30, blue: 0.20)
        case .checkOverdue, .unverified: Color(red: 0.55, green: 0.36, blue: 0.04)
        case .closed, .restricted: Color(red: 0.62, green: 0.17, blue: 0.14)
        }
    }
    /// The symbol changes too, so color is never the only sign.
    private var symbol: String {
        switch standing { case .verifiedPublic: icon; case .checkOverdue: "clock"; case .unverified: "questionmark"; case .closed: "xmark"; case .restricted: "lock.fill" }
    }
    var body: some View {
        let width: CGFloat = isSelected ? 48 : 36
        ZStack(alignment: .top) {
            PinShape().fill(isSelected && standing == .verifiedPublic ? Palette.clayFill : fill)
            PinShape().stroke(.white, lineWidth: 2.5)
            Image(systemName: symbol).font(.system(size: width * 0.42, weight: .bold)).foregroundStyle(.white).frame(width: width, height: width)
        }
        .frame(width: width, height: width * 1.32)
        .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        .contentShape(.rect)
        .animation(.snappy, value: isSelected)
    }
}
/// Several places too close to draw apart.
struct ClusterPin: View {
    var count: Int
    var body: some View {
        Text("\(count)").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(.white)
            .frame(width: count > 99 ? 50 : 42, height: count > 99 ? 50 : 42)
            .background(Color(red: 0.12, green: 0.30, blue: 0.20), in: .circle)
            .overlay(Circle().strokeBorder(.white, lineWidth: 2.5))
            .padding(4).background(Color(red: 0.12, green: 0.30, blue: 0.20).opacity(0.25), in: .circle)
            .contentShape(.circle)
    }
}
private struct PinShape: Shape {
    func path(in r: CGRect) -> Path {
        let radius = r.width / 2, c = CGPoint(x: r.midX, y: r.minY + radius)
        var p = Path()
        p.addArc(center: c, radius: radius, startAngle: .degrees(145), endAngle: .degrees(35), clockwise: false)
        p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// The chosen place, over the map.
struct PlaceCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    var point: AccessPoint
    var meters: Double?
    var onClose: () -> Void
    var onDetails: () -> Void
    private var standing: AccessStanding { point.standing(on: model.today) }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button(action: onDetails) {
                VStack(alignment: .leading, spacing: 8) {
                    PlacePicture(point: point, size: CGSize(width: 400, height: 170))
                        .frame(height: typeSize.isAccessibilitySize ? 100 : 150).clipShape(.rect(cornerRadius: Space.corner))
                        .overlay(alignment: .topLeading) { if !typeSize.isAccessibilitySize { AccessBadge(standing: standing).background(Palette.surface, in: .capsule).padding(10) } }
                    if typeSize.isAccessibilitySize { AccessBadge(standing: standing) }
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(point.name).font(.title3.weight(.heavy))
                            Text([point.kinds.map(\.title).joined(separator: ", ").nilIfEmpty, point.waterbodyName].compactMap { $0 }.joined(separator: " • ")).font(.subheadline).foregroundStyle(Palette.muted)
                            if let meters { Label("\(Format.distance(meters, metric: model.preferences.usesMetric)) away in a straight line", systemImage: "mappin.circle.fill").font(.subheadline) }
                            PlaceConditions(point: point).font(.footnote)
                            if let f = point.quickFacts { Text(f).font(.footnote).foregroundStyle(Palette.muted) }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right").font(.headline).foregroundStyle(Palette.muted).padding(.top, 6)
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the details")
            .accessibilityIdentifier("placeCard")
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))) {
                Button {
                    // Anything short of a verified entrance is explained on the details page first.
                    if standing == .verifiedPublic && point.coordinateQuality == .entrance { point.openDirections() } else { onDetails() }
                } label: { Label("Directions", systemImage: "location").lineLimit(1).minimumScaleFactor(0.7) }
                    .buttonStyle(.primary)
                Button { model.edit { $0.toggleSaved(point) } } label: {
                    Label(model.journal.isSaved(point.id) ? "Saved" : "Save", systemImage: model.journal.isSaved(point.id) ? "bookmark.fill" : "bookmark").lineLimit(1).minimumScaleFactor(0.7)
                }
                .buttonStyle(.secondary).frame(maxWidth: typeSize.isAccessibilitySize ? .infinity : 140)
            }
            if standing != .closed && standing != .restricted {
                Link(destination: point.googleMapsURL) { Label("Open in Google Maps", systemImage: "arrow.up.right.square").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32) }
                    .foregroundStyle(Palette.pine)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button(action: onClose) { Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 32, height: 32).background(Palette.surface.opacity(0.94), in: .circle).frame(width: 44, height: 44) }
                .foregroundStyle(Palette.text).padding(4).accessibilityLabel("Close")
        }
    }
}

/// Hours and passes in full. They can be real limits, such as a pond that opens three days a week, so they are never cut short.
struct PlaceConditions: View {
    var point: AccessPoint
    var body: some View {
        if !point.conditions.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(point.conditions, id: \.text) { c in Label { Text(c.text) } icon: { Image(systemName: c.icon).foregroundStyle(Palette.attention) } }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct SmallPlaceCard: View {
    @Environment(AppModel.self) private var model
    var point: AccessPoint
    var meters: Double?
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            PlacePicture(point: point, size: CGSize(width: 400, height: 230), isLabelled: false).frame(width: 190, height: 104).clipShape(.rect(cornerRadius: 14))
            Text(point.name).font(.subheadline.weight(.bold)).lineLimit(2)
            Text([point.primaryKind.title, meters.map { Format.distance($0, metric: model.preferences.usesMetric) }].compactMap { $0 }.joined(separator: " • ")).font(.footnote).foregroundStyle(Palette.muted).lineLimit(1)
        }
        .multilineTextAlignment(.leading)
        .frame(width: 190, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension AccessPoint {
    var conditions: [(icon: String, text: String)] {
        [hours.map { ("clock", $0) }, (permitDescription ?? (permitRequired == .yes ? "Pass or permit required" : nil)).map { ("ticket", $0) }].compactMap { $0 }
    }
    /// What the agency states about the place, leaving out everything unknown.
    var quickFacts: String? {
        [feeDescription ?? fee.text(yes: "Entry fee", no: "No entry fee"), amenities.parking == .yes ? "Parking" : nil, amenities.restrooms == .yes ? "Restrooms" : nil,
         amenities.wheelchairAccessible == .yes ? "Wheelchair access" : nil, lastCheckedAt.map { "Checked \($0.formatted(date: .abbreviated, time: .omitted))" }]
            .compactMap { $0 }.joined(separator: " • ").nilIfEmpty
    }
}
extension AccessPoint.Kind {
    var chip: String { switch self { case .boatRamp: "Ramps"; case .bank: "Shore Access"; case .pier: "Piers"; case .carryInLaunch: "Carry-in"; default: title } }
}
