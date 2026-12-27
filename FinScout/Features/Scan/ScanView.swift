@preconcurrency import AVFoundation
import FinScoutCore
import PhotosUI
import SwiftUI

struct ScanView: View {
    var onClose: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var engine = CameraEngine()
    @State private var camera: CameraState = .starting
    @State private var torch = false
    @State private var zoom = 1.0
    @State private var isBusy = false
    @State private var item: PhotosPickerItem?
    @State private var session: CatchSession?
    @State private var picksSpecies = false
    @State private var showsHelp = false
    @State private var picksPhoto = false
    @State private var shots = 0
    @State private var problem: String?

    enum CameraState: Equatable { case starting, needsPermission, denied, unavailable, ready(hasTorch: Bool, zooms: [Double]), demo }

    var body: some View {
        ZStack {
            backdrop.ignoresSafeArea()
            VStack(spacing: 0) {
                topBar
                viewfinder
                bottomPanel
            }
        }
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
        .task(id: isActive) { if isActive { await start() } else { engine.stop(); torch = false } }
        .task(id: item) { await importPhoto() }
        .alert("Photo problem", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) { Button("OK") {} } message: { Text(problem ?? "") }
        .fullScreenCover(item: $session) { s in CatchFlow(session: s, start: s.newPhotos.isEmpty ? .check : .photo) }
        .sensoryFeedback(.impact, trigger: shots)
        .sensoryFeedback(.selection, trigger: zoom)
        .photosPicker(isPresented: $picksPhoto, selection: $item, matching: .images)
        .sheet(isPresented: $showsHelp) { ScanHelp() }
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

    /// What the camera sees fills the whole screen, behind the controls.
    @ViewBuilder private var backdrop: some View {
        switch camera {
        case .ready: CameraPreview(engine: engine).overlay(scrim)
        #if DEBUG
        case .demo: GeometryReader { g in
            if let i = Demo.photo(Demo.scanPhoto) {
                let w = g.size.width * 1.12
                ZStack {
                    Image(uiImage: i).resizable().scaledToFill().frame(width: g.size.width, height: g.size.height).blur(radius: 38, opaque: true)
                    Image(uiImage: i).resizable().scaledToFit().frame(width: w)
                        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.16), .init(color: .black, location: 0.84), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                        .offset(y: -g.size.height * 0.05)
                }
                .frame(width: g.size.width, height: g.size.height).clipped()
            }
        }
        .overlay(scrim)
        #endif
        default: SceneImage(scene: .shore).overlay(Palette.night.opacity(0.72))
        }
    }
    private var scrim: some View {
        LinearGradient(stops: [.init(color: .black.opacity(0.7), location: 0), .init(color: .black.opacity(0), location: 0.3), .init(color: .black.opacity(0), location: 0.7), .init(color: .black.opacity(0.4), location: 1)], startPoint: .top, endPoint: .bottom).allowsHitTesting(false)
    }

    private var topBar: some View {
        VStack(spacing: 6) {
            HStack {
                Button(action: onClose) { circle("xmark") }.accessibilityLabel("Close the camera").accessibilityIdentifier("closeScan")
                Spacer()
                Text("Scan a Fish").font(.title2.weight(.heavy)).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { showsHelp = true } label: { circle("questionmark") }.accessibilityLabel("How to take a good photo")
            }
            if canAim {
                Text("Take a clear photo of the whole fish\n(side view works best).").font(.subheadline.weight(.medium)).multilineTextAlignment(.center)
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 5)
        .padding(.horizontal, Space.gutter).padding(.top, 6)
    }
    private func circle(_ icon: String) -> some View {
        Image(systemName: icon).font(.headline).frame(width: 46, height: 46).background(.black.opacity(0.45), in: .circle).foregroundStyle(.white)
    }
    private var canAim: Bool { switch camera { case .ready, .demo: true; default: false } }

    @ViewBuilder private var viewfinder: some View {
        ZStack {
            switch camera {
            case .ready(_, let zooms):
                aim
                VStack { Spacer(); if zooms.count > 1 { zoomControl(zooms) } }.padding(.bottom, 16)
            case .demo:
                aim
                VStack {
                    Spacer()
                    PictureLabel(text: "Demo photo, not a live camera")
                }
                .padding(.bottom, 16)
            case .starting: ProgressView().tint(.white)
            case .needsPermission:
                message("camera", "Take a photo of your fish", "FinScout looks at the photo on this iPhone. It is not uploaded.") { Button("Allow the camera") { Task { await askForCamera() } }.buttonStyle(.action) }
            case .denied:
                message("camera.badge.ellipsis", "The camera is turned off", "Turn it on in Settings, or choose a photo you already have.") { Button("Open Settings") { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }.buttonStyle(.secondary) }
            case .unavailable:
                message("camera.fill", "No camera here", "Choose a photo you already have, or search for the species.") { EmptyView() }
            }
            if isBusy { ProgressView("Preparing the photo").tint(.white).padding(20).background(.black.opacity(0.7), in: .rect(cornerRadius: 16)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private var aim: some View {
        Corners().stroke(.white, style: .init(lineWidth: 4, lineCap: .round, lineJoin: .round))
            .aspectRatio(1.36, contentMode: .fit).padding(.horizontal, 24)
            .shadow(color: .black.opacity(0.4), radius: 4).allowsHitTesting(false).accessibilityHidden(true)
    }
    private func zoomControl(_ zooms: [Double]) -> some View {
        HStack(spacing: 4) {
            ForEach(zooms, id: \.self) { z in
                Button { zoom = z; engine.setZoom(z) } label: {
                    Text(z == 0.5 ? "0.5×" : "\(Int(z))×").font(.subheadline.weight(.bold)).frame(width: 58, height: 44)
                        .background(zoom == z ? Color(red: 0.98, green: 0.96, blue: 0.91) : .clear, in: .capsule).foregroundStyle(zoom == z ? .black : .white)
                }
                .accessibilityLabel("Zoom \(z.formatted())")
                .accessibilityAddTraits(zoom == z ? .isSelected : [])
            }
        }
        .padding(4).background(.black.opacity(0.6), in: .capsule)
    }
    private func message<V: View>(_ icon: String, _ title: String, _ text: String, @ViewBuilder action: () -> V) -> some View {
        ScrollView { StateMessage(icon: icon, title: title, message: text, actions: action).padding(.top, 40) }.scrollBounceBehavior(.basedOnSize)
    }

    private var bottomPanel: some View {
        VStack(spacing: 14) {
            HStack(alignment: .top) {
                Button { picksPhoto = true } label: { control("photo.on.rectangle.angled", "Gallery") }
                    .accessibilityLabel("Choose a photo").accessibilityIdentifier("choosePhoto")
                Button { Task { await shoot() } } label: {
                    Circle().fill(Color(red: 0.98, green: 0.96, blue: 0.91)).frame(width: 70, height: 70).padding(6).overlay(Circle().strokeBorder(Color(red: 0.98, green: 0.96, blue: 0.91), lineWidth: 4))
                }
                .disabled(!canShoot).opacity(canShoot ? 1 : 0.35)
                .frame(maxWidth: .infinity)
                .accessibilityLabel("Take photo").accessibilityIdentifier("shutter")
                Button { torch.toggle(); engine.setTorch(torch) } label: { control(torch ? "flashlight.on.fill" : "flashlight.off.fill", "Torch", isOn: torch) }
                    .disabled(!hasTorch).opacity(hasTorch ? 1 : 0.45)
                    .accessibilityLabel(torch ? "Turn light off" : "Turn light on")
            }
            (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 10))) {
                Button { picksSpecies = true } label: { Label("Search species", systemImage: "magnifyingglass").wideControl() }.accessibilityIdentifier("searchInstead")
                Button { session = CatchSession(new: model.newDraft()) } label: { Label("No photo", systemImage: "square.and.pencil").wideControl() }
                    .accessibilityLabel("Record a catch without a photo").accessibilityIdentifier("manualCatch")
            }
        }
        .padding(.horizontal, Space.gutter).padding(.top, 20).padding(.bottom, 8)
        .background(Palette.nightPanel.clipShape(.rect(topLeadingRadius: 26, topTrailingRadius: 26)).ignoresSafeArea(edges: .bottom))
    }
    private func control(_ icon: String, _ title: String, isOn: Bool = false) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.title3).frame(width: 52, height: 52).background(isOn ? AnyShapeStyle(Color.yellow) : AnyShapeStyle(.white.opacity(0.16)), in: .circle).foregroundStyle(isOn ? .black : .white)
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.white)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
    private var hasTorch: Bool { if case .ready(true, _) = camera { true } else { false } }
    private var canShoot: Bool { canAim && !isBusy }

    // MARK: Actions

    private func start() async {
        #if DEBUG
        if model.isDemo { camera = ProcessInfo.processInfo.arguments.contains("-cameraDenied") ? .denied : .demo; return }
        #endif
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
        shots += 1
        defer { isBusy = false }
        #if DEBUG
        if camera == .demo { await use(Demo.photo(Demo.scanPhoto)?.jpegData(compressionQuality: 0.9) ?? Data(), fromLibrary: false); return }
        #endif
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

private extension View {
    func wideControl() -> some View {
        font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 46).background(.white.opacity(0.12), in: .rect(cornerRadius: 13))
    }
}

private struct Corners: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let l: CGFloat = 46, c: CGFloat = 16
        for (x, y, dx, dy) in [(r.minX, r.minY, 1.0, 1.0), (r.maxX, r.minY, -1.0, 1.0), (r.minX, r.maxY, 1.0, -1.0), (r.maxX, r.maxY, -1.0, -1.0)] {
            p.move(to: CGPoint(x: x + dx * l, y: y))
            p.addLine(to: CGPoint(x: x + dx * c, y: y))
            p.addQuadCurve(to: CGPoint(x: x, y: y + dy * c), control: CGPoint(x: x, y: y))
            p.addLine(to: CGPoint(x: x, y: y + dy * l))
        }
        return p
    }
}

private struct ScanHelp: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Label("Lay the fish flat or hold it level, side on.", systemImage: "fish")
                Label("Show the whole fish, from the snout to the tail.", systemImage: "arrow.left.and.right")
                Label("Use soft light. Turn the fish away from glare.", systemImage: "sun.max")
                Label("Put a ruler beside it if you want a length estimate.", systemImage: "ruler")
                Label("Wet your hands first, and be quick if you plan to release it.", systemImage: "drop")
            }
            .scrollContentBackground(.hidden).screenBackground()
            .navigationTitle("A good photo").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}
