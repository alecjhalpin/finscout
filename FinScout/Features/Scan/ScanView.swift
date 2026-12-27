@preconcurrency import AVFoundation
import FinScoutCore
import PhotosUI
import SwiftUI

struct ScanView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @State private var engine = CameraEngine()
    @State private var camera: CameraState = .starting
    @State private var torch = false
    @State private var zoom = 1.0
    @State private var isBusy = false
    @State private var item: PhotosPickerItem?
    @State private var session: CatchSession?
    @State private var picksSpecies = false
    @State private var problem: String?

    enum CameraState: Equatable { case starting, needsPermission, denied, unavailable, ready(hasTorch: Bool, zooms: [Double]) }

    var body: some View {
        ZStack {
            Palette.night.ignoresSafeArea()
            VStack(spacing: Space.m) {
                topBar
                viewfinder
                controls
                Button { picksSpecies = true } label: { Label("Search species instead", systemImage: "magnifyingglass").font(.headline).frame(maxWidth: .infinity, minHeight: 48) }
                    .foregroundStyle(.white)
                    .background(.white.opacity(0.14), in: .rect(cornerRadius: 14))
                    .accessibilityIdentifier("searchInstead")
            }
            .padding(.horizontal, Space.gutter)
            .padding(.bottom, 12)
        }
        .environment(\.colorScheme, .dark)
        .task(id: isActive) { if isActive { await start() } else { engine.stop(); torch = false } }
        .task(id: item) { await importPhoto() }
        .alert("Photo problem", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
        .fullScreenCover(item: $session) { s in CatchFlow(session: s, start: s.newPhotos.isEmpty ? .check : .photo) }
        .sheet(isPresented: $picksSpecies) {
            SpeciesPicker(water: nil) { t in
                var d = model.newDraft()
                d.confirmSpecies(t)
                let s = CatchSession(new: d)
                // Wait for the sheet to leave before the next screen is presented.
                Task { try? await Task.sleep(for: .milliseconds(450)); session = s }
            }
        }
    }

    private var isActive: Bool { model.tab == .scan && phase == .active && session == nil }

    private var topBar: some View {
        HStack {
            Text("Scan").font(.title.weight(.bold)).foregroundStyle(.white).accessibilityAddTraits(.isHeader)
            Spacer()
            if case .ready(true, _) = camera {
                Button { torch.toggle(); engine.setTorch(torch) } label: { Image(systemName: torch ? "bolt.fill" : "bolt.slash").font(.headline).frame(width: 48, height: 48).background(.white.opacity(0.14), in: .circle) }
                    .foregroundStyle(torch ? Color.yellow : .white)
                    .accessibilityLabel(torch ? "Turn light off" : "Turn light on")
            }
        }
        .padding(.top, 8)
    }

    @ViewBuilder private var viewfinder: some View {
        ZStack {
            switch camera {
            case .ready(_, let zooms):
                CameraPreview(engine: engine)
                Corners().stroke(.white.opacity(0.9), style: .init(lineWidth: 3, lineCap: .round)).padding(22).allowsHitTesting(false)
                VStack {
                    Text("Show the whole fish from the side").font(.subheadline.weight(.semibold)).padding(.horizontal, 14).padding(.vertical, 8).background(.black.opacity(0.55), in: .capsule).foregroundStyle(.white)
                    Spacer()
                    if zooms.count > 1 {
                        HStack(spacing: 6) {
                            ForEach(zooms, id: \.self) { z in
                                Button { zoom = z; engine.setZoom(z) } label: {
                                    Text(z == 0.5 ? "0.5×" : "\(Int(z))×").font(.footnote.weight(.bold)).frame(width: 44, height: 44).background(zoom == z ? .white : .black.opacity(0.5), in: .circle).foregroundStyle(zoom == z ? .black : .white)
                                }
                                .accessibilityLabel("Zoom \(z.formatted())")
                                .accessibilityAddTraits(zoom == z ? .isSelected : [])
                            }
                        }
                    }
                }
                .padding(.vertical, 34)
            case .starting: ProgressView().tint(.white)
            case .needsPermission:
                message("camera", "Take a photo of your fish", "FinScout looks at the photo on this iPhone. It is not uploaded.") { Button("Allow the camera") { Task { await askForCamera() } }.buttonStyle(.action) }
            case .denied:
                message("camera.badge.ellipsis", "The camera is turned off", "Turn it on in Settings, or choose a photo you already have.") { Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.secondary) }
            case .unavailable:
                message("camera.fill", "No camera here", "Choose a photo you already have, or search for the species.") {
                    #if DEBUG
                    if model.isDemo { Button("Use the demo photo") { Task { await use(Demo.picture().jpegData(compressionQuality: 0.9) ?? Data(), fromLibrary: false) } }.buttonStyle(.action).accessibilityIdentifier("demoPhoto") }
                    #endif
                }
            }
            if isBusy { Color.black.opacity(0.45); ProgressView("Preparing the photo").tint(.white).foregroundStyle(.white) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.white.opacity(0.06))
        .clipShape(.rect(cornerRadius: 24))
    }
    private func message<V: View>(_ icon: String, _ title: String, _ text: String, @ViewBuilder action: () -> V) -> some View {
        ScrollView { StateMessage(icon: icon, title: title, message: text, actions: action).padding(.top, 40) }.scrollBounceBehavior(.basedOnSize)
    }

    private var controls: some View {
        HStack {
            PhotosPicker(selection: $item, matching: .images) { Image(systemName: "photo.on.rectangle").font(.title3).frame(width: 56, height: 56).background(.white.opacity(0.14), in: .circle) }
                .foregroundStyle(.white).accessibilityLabel("Choose a photo").accessibilityIdentifier("choosePhoto")
            Spacer()
            Button { Task { await shoot() } } label: {
                Circle().fill(.white).frame(width: 66, height: 66).padding(6).overlay(Circle().strokeBorder(.white, lineWidth: 4))
            }
            .disabled(!canShoot).opacity(canShoot ? 1 : 0.35)
            .accessibilityLabel("Take photo")
            Spacer()
            Button { session = CatchSession(new: model.newDraft()) } label: { Image(systemName: "square.and.pencil").font(.title3).frame(width: 56, height: 56).background(.white.opacity(0.14), in: .circle) }
                .foregroundStyle(.white).accessibilityLabel("Record a catch without a photo").accessibilityIdentifier("manualCatch")
        }
    }
    private var canShoot: Bool { if case .ready = camera { !isBusy } else { false } }

    // MARK: Actions

    private func start() async {
        guard !model.isDemo else { camera = .unavailable; return }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            if let c = await engine.start() { camera = .ready(hasTorch: c.hasTorch, zooms: c.zooms); engine.setZoom(zoom) } else { camera = .unavailable }
        case .notDetermined: camera = AVCaptureDevice.default(for: .video) == nil ? .unavailable : .needsPermission
        default: camera = .denied
        }
    }
    private func askForCamera() async {
        _ = await AVCaptureDevice.requestAccess(for: .video)
        await start()
    }
    private func shoot() async {
        isBusy = true
        defer { isBusy = false }
        guard let d = await engine.capture() else { problem = "The photo could not be taken. Try again."; return }
        await use(d, fromLibrary: false)
    }
    private func importPhoto() async {
        guard let item else { return }
        isBusy = true
        defer { isBusy = false; self.item = nil }
        guard let d = try? await item.loadTransferable(type: Data.self) else { problem = "That photo could not be read. It may still be in iCloud."; return }
        await use(d, fromLibrary: true)
    }
    private func use(_ data: Data, fromLibrary: Bool) async {
        guard let p = await Task.detached(operation: { try? PhotoStore.prepare(data) }).value else { problem = "That photo could not be read."; return }
        let s = CatchSession(new: model.newDraft())
        s.add(p, fromLibrary: fromLibrary, now: model.now())
        session = s
    }
}

private struct Corners: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let l: CGFloat = 34
        for (x, y, dx, dy) in [(r.minX, r.minY, l, l), (r.maxX, r.minY, -l, l), (r.minX, r.maxY, l, -l), (r.maxX, r.maxY, -l, -l)] {
            p.move(to: CGPoint(x: x + dx, y: y)); p.addLine(to: CGPoint(x: x, y: y)); p.addLine(to: CGPoint(x: x, y: y + dy))
        }
        return p
    }
}
