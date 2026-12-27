import FinScoutCore
import SwiftUI
import UIKit

/// The FinScout fish, drawn for this app.
struct FishMark: Shape {
    func path(in r: CGRect) -> Path {
        let k = min(r.width / 114, r.height / 54)
        let ox = r.midX - 57 * k, oy = r.midY - 27 * k
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + x * k, y: oy + y * k) }
        var b = Path()
        b.move(to: p(3, 33))
        b.addCurve(to: p(41, 10.5), control1: p(10, 22), control2: p(24, 13))
        b.addLine(to: p(47, 2.5))
        b.addCurve(to: p(60, 11), control1: p(52, 3), control2: p(57, 6))
        b.addCurve(to: p(90, 24.5), control1: p(72, 13), control2: p(82, 18))
        b.addCurve(to: p(113, 6), control1: p(97, 21), control2: p(105, 14))
        b.addCurve(to: p(104, 30), control1: p(112, 16), control2: p(109, 24))
        b.addCurve(to: p(110, 53), control1: p(108, 37), control2: p(110, 44))
        b.addCurve(to: p(87, 34.5), control1: p(102, 45), control2: p(95, 38))
        b.addCurve(to: p(63, 42.5), control1: p(78, 39), control2: p(70, 41.5))
        b.addLine(to: p(56, 50))
        b.addCurve(to: p(47.5, 43.5), control1: p(52, 48.5), control2: p(49, 46))
        b.addCurve(to: p(26, 42), control1: p(39, 44), control2: p(32, 43.3))
        b.addLine(to: p(22, 47))
        b.addCurve(to: p(17, 40), control1: p(19, 45.5), control2: p(17.5, 43))
        b.addCurve(to: p(3, 33), control1: p(11, 38.5), control2: p(6, 36))
        b.closeSubpath()
        b.addEllipse(in: CGRect(origin: p(15.4, 27), size: CGSize(width: 4.2 * k, height: 4.2 * k)))
        b.move(to: p(28, 19.5))
        b.addCurve(to: p(29.5, 38.5), control1: p(33, 25), control2: p(33.5, 32))
        b.addLine(to: p(31.3, 38.8))
        b.addCurve(to: p(30, 18.8), control1: p(36, 32), control2: p(35.5, 24.5))
        b.closeSubpath()
        b.move(to: p(42, 27.6))
        b.addCurve(to: p(85, 29.2), control1: p(56, 24.8), control2: p(72, 25.8))
        b.addLine(to: p(85, 30.4))
        b.addCurve(to: p(42, 29.4), control1: p(72, 27.6), control2: p(56, 26.8))
        b.closeSubpath()
        return b
    }
}

struct BrandLogo: View {
    var tint: Color = Palette.pine
    var isWide = false
    var body: some View {
        let layout = isWide ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(spacing: 1))
        layout {
            FishMark().fill(tint, style: FillStyle(eoFill: true)).frame(width: isWide ? 38 : 50, height: isWide ? 19 : 25)
            Text("FINSCOUT").font(.system(size: isWide ? 17 : 18, weight: .black)).tracking(1.6).foregroundStyle(tint)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("FinScout")
    }
}

// MARK: Scenery

/// Openly licensed landscape photos. They set a mood and never stand for a particular place.
enum Scenery: String, CaseIterable {
    case river = "scene-river.jpg", forest = "scene-forest.jpg", sunrise = "scene-sunrise.jpg", creek = "scene-creek.jpg", shore = "scene-shore.jpg"

    struct Credit: Codable, Hashable {
        var file: String; var caption: String?; var creator: String; var licence: String; var licenceURL: String?; var sourceURL: String?; var modifications: String?
    }
    static let credits: [Credit] = {
        guard let u = Bundle.main.url(forResource: "scenery", withExtension: "json"), let d = try? Data(contentsOf: u) else { return [] }
        return (try? JSONDecoder().decode([Credit].self, from: d)) ?? []
    }()
}

/// Bundled pictures, decoded once at the size they are shown.
@MainActor enum BundledImage {
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.totalCostLimit = 60_000_000; return c }()
    static func cached(_ file: String, pixels: Int) -> UIImage? { cache.object(forKey: "\(file)@\(pixels)" as NSString) }
    static func load(_ file: String, pixels: Int) async -> UIImage? {
        if let hit = cached(file, pixels: pixels) { return hit }
        let name = (file as NSString).lastPathComponent
        guard let u = Bundle.main.url(forResource: name, withExtension: nil) else { return nil }
        let made = await Task.detached { () -> UIImage? in
            guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let i = PhotoStore.downsample(s, to: pixels) else { return nil }
            return UIImage(cgImage: i)
        }.value
        if let made { cache.setObject(made, forKey: "\(file)@\(pixels)" as NSString, cost: Int(made.size.width * made.size.height * 4)) }
        return made
    }
}

struct SceneImage: View {
    var scene: Scenery
    var pixels = 1_600
    var alignment: Alignment = .center
    @State private var image: UIImage?
    var body: some View {
        Color.clear
            .overlay(alignment: alignment) {
                if let i = image ?? BundledImage.cached(scene.rawValue, pixels: pixels) { Image(uiImage: i).resizable().scaledToFill() } else { RiverScene() }
            }
            .clipped()
            // A filled photo is larger than its frame, and would swallow taps meant for the controls around it.
            .contentShape(.rect)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task(id: scene) { image = await BundledImage.load(scene.rawValue, pixels: pixels) }
    }
}

/// A page title over a landscape, drawn under the status bar. The scrim keeps the words readable whatever the photo.
struct SceneHeader<Accessory: View>: View {
    enum Style { case misty, dark }
    @Environment(\.colorScheme) private var scheme
    var title: String
    var subtitle: String?
    var scene: Scenery = .river
    var style: Style = .misty
    /// Pages with a navigation bar show their logo there.
    var showsLogo = true
    var height: CGFloat = 250
    @ViewBuilder var accessory: Accessory

    private var isDark: Bool { style == .dark || scheme == .dark }
    private var shown: Scenery { style == .misty && scheme == .dark ? .forest : scene }
    private var ink: Color { isDark ? .white : Palette.text }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsLogo { BrandLogo(tint: isDark ? .white : Palette.pine).frame(maxWidth: .infinity) }
            Spacer(minLength: Space.l)
            Text(title).font(.largeTitle.weight(.heavy)).foregroundStyle(ink).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(isDark ? .white.opacity(0.9) : Palette.text) }
            accessory
        }
        .shadow(color: isDark ? .black.opacity(0.45) : .clear, radius: 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.gutter)
        .padding(.top, 62)
        .padding(.bottom, style == .dark ? 42 : Space.m)
        .frame(minHeight: height)
        .background {
            SceneImage(scene: shown).overlay {
                if isDark {
                    LinearGradient(stops: [.init(color: .black.opacity(0.35), location: 0), .init(color: .black.opacity(0.12), location: 0.35), .init(color: Palette.night.opacity(style == .dark ? 0.7 : 0.75), location: 0.8), .init(color: style == .dark ? Palette.night.opacity(0.8) : Palette.surface, location: 1)], startPoint: .top, endPoint: .bottom)
                } else {
                    LinearGradient(stops: [.init(color: Palette.surface.opacity(0.35), location: 0), .init(color: Palette.surface.opacity(0.1), location: 0.4), .init(color: Palette.surface.opacity(0.74), location: 0.66), .init(color: Palette.surface.opacity(0.92), location: 0.82), .init(color: Palette.surface, location: 1)], startPoint: .top, endPoint: .bottom)
                }
            }
        }
    }
}
extension SceneHeader where Accessory == EmptyView {
    init(title: String, subtitle: String? = nil, scene: Scenery = .river, style: Style = .misty, showsLogo: Bool = true, height: CGFloat = 250) {
        self.init(title: title, subtitle: subtitle, scene: scene, style: style, showsLogo: showsLogo, height: height) { EmptyView() }
    }
}

extension View {
    /// The page body, rising over the lower edge of a dark photo header.
    func overlapsHeader() -> some View {
        padding(.top, Space.m)
            .background(Palette.surface, in: .rect(topLeadingRadius: 26, topTrailingRadius: 26))
            .padding(.top, -26)
    }
}

/// Balance scales, for the rules.
struct ScalesMark: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var b = Path()
        b.move(to: p(0.5, 0.04)); b.addLine(to: p(0.5, 0.94))
        b.move(to: p(0.28, 0.94)); b.addLine(to: p(0.72, 0.94))
        b.move(to: p(0.14, 0.2)); b.addLine(to: p(0.86, 0.2))
        for x in [0.18, 0.82] {
            b.move(to: p(x - 0.16, 0.62)); b.addLine(to: p(x, 0.2)); b.addLine(to: p(x + 0.16, 0.62))
            b.move(to: p(x - 0.18, 0.62)); b.addQuadCurve(to: p(x + 0.18, 0.62), control: p(x, 0.92)); b.closeSubpath()
        }
        return b
    }
}

// MARK: Controls

/// Two or three choices in the boards' green capsule style.
struct Segments<T: Hashable>: View {
    var options: [(value: T, title: String, icon: String?)]
    @Binding var selection: T
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.value) { o in
                Button { withAnimation(.snappy(duration: 0.2)) { selection = o.value } } label: {
                    HStack(spacing: 6) {
                        if let icon = o.icon { Image(systemName: icon).imageScale(.small) }
                        Text(o.title).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .foregroundStyle(selection == o.value ? Palette.onFill : Palette.text)
                    .background(selection == o.value ? Palette.pineFill : .clear, in: .rect(cornerRadius: 13))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == o.value ? .isSelected : [])
                .accessibilityIdentifier("segment-\(o.title)")
            }
        }
        .background(Palette.sand, in: .rect(cornerRadius: 13))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Palette.border))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// A white label on a picture that says what the picture is.
struct PictureLabel: View {
    var text: String
    var icon: String?
    var body: some View {
        HStack(spacing: 5) {
            if let icon { Image(systemName: icon).foregroundStyle(Color(red: 0.12, green: 0.38, blue: 0.22)) }
            Text(text)
        }
        .font(.caption.weight(.bold))
        .foregroundStyle(Color(red: 0.08, green: 0.19, blue: 0.12))
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Color(red: 0.98, green: 0.96, blue: 0.91).opacity(0.94), in: .capsule)
    }
}

struct SearchField: View {
    var prompt: String
    @Binding var text: String
    var id = "searchField"
    var body: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(Palette.muted).accessibilityHidden(true)
            TextField(prompt, text: $text).submitLabel(.search).autocorrectionDisabled().accessibilityIdentifier(id)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").frame(width: 32, height: 44) }.foregroundStyle(Palette.muted).accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 48)
        .background(Palette.sand, in: .rect(cornerRadius: 14))
    }
}

struct RoundIcon: View {
    var name: String
    var isOn = false
    var body: some View {
        Image(systemName: name).font(.headline).frame(width: 44, height: 44)
            .foregroundStyle(isOn ? Palette.onFill : Palette.pine)
            .background(isOn ? Palette.pineFill : Palette.raised, in: .circle)
            .overlay(Circle().strokeBorder(isOn ? .clear : Palette.border))
            .contentShape(.circle)
    }
}

// MARK: Tab bar

/// A solid bar, so page text never shows through it.
struct MainTabBar: View {
    @Binding var selection: AppTab
    var body: some View {
        HStack(spacing: 2) {
            ForEach(AppTab.allCases, id: \.self) { t in
                Button { selection = t } label: {
                    VStack(spacing: 3) {
                        Group {
                            if t == .scan { FishMark().stroke(style: .init(lineWidth: selection == t ? 2 : 1.6, lineJoin: .round)).frame(width: 33, height: 20) } else { Image(systemName: selection == t ? t.icon + ".fill" : t.icon).font(.system(size: 20)) }
                        }
                        .frame(height: 24)
                        Text(t.title).font(.system(size: 11, weight: selection == t ? .bold : .medium)).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .foregroundStyle(selection == t ? Palette.pine : Palette.text)
                    .background(selection == t ? Palette.sage : .clear, in: .rect(cornerRadius: 12))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.title)
                .accessibilityAddTraits(selection == t ? .isSelected : [])
                .accessibilityIdentifier("tab-\(t.title)")
                .accessibilityShowsLargeContentViewer { Label(t.title, systemImage: t.icon) }
            }
        }
        .padding(.horizontal, 8).padding(.top, 6).padding(.bottom, 2)
        .background(Palette.surface.ignoresSafeArea(edges: .bottom))
        .overlay(alignment: .top) { Rectangle().fill(Palette.border).frame(height: 1) }
        .sensoryFeedback(.selection, trigger: selection)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

/// Every demo screen carries this, so an invented place or rule is never taken for a real one.
struct DemoStrip: View {
    var body: some View {
        Text("DEMO: invented places, rules and catches")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity).padding(.vertical, 3)
            .background(Color(red: 0.62, green: 0.2, blue: 0.17), ignoresSafeAreaEdges: [])
    }
}

// MARK: Scrolling

/// Keeps page text from running under the clock. Once the photo header scrolls away, a solid bar with the page's name takes its place.
struct CompactBar: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var title: String
    /// Pages with a navigation bar show the name there, beside its buttons.
    var hasNavigationBar = false
    var after: CGFloat = 150
    @State private var isShown = false
    func body(content: Content) -> some View {
        ZStack(alignment: .top) {
            content.onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > after } action: { _, new in
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.18)) { isShown = new }
            }
            if isShown {
                VStack(spacing: 0) {
                    if hasNavigationBar { Color.clear.frame(height: 1) } else {
                        Text(title).font(.headline).foregroundStyle(Palette.text).lineLimit(1).padding(.horizontal, Space.gutter).frame(maxWidth: .infinity, minHeight: 40)
                    }
                    Rectangle().fill(Palette.border).frame(height: 1)
                }
                .background(Palette.surface, ignoresSafeAreaEdges: .top)
                .accessibilityHidden(true)
                .transition(.opacity)
            }
        }
        .toolbar { if hasNavigationBar { ToolbarItem(placement: .principal) { Text(isShown || after < 0 ? title : "").font(.headline).foregroundStyle(Palette.text).lineLimit(1).accessibilityHidden(!isShown && after >= 0) } } }
    }
}
extension View {
    func compactBar(_ title: String, hasNavigationBar: Bool = false) -> some View { modifier(CompactBar(title: title, hasNavigationBar: hasNavigationBar)) }
    /// For pages that start under the navigation bar: solid as soon as anything scrolls behind it. At rest the offset is minus the bar's height.
    func solidBar(_ title: String) -> some View { modifier(CompactBar(title: title, hasNavigationBar: true, after: -80)) }
}

// MARK: Photos and labels

/// A photo at its own shape, so no part of the fish is cut off. Very tall or wide photos sit on a soft copy of themselves.
struct WholePhoto: View {
    var image: UIImage
    var body: some View {
        let ratio = image.size.width / max(1, image.size.height)
        Color.clear.aspectRatio(min(1.9, max(0.95, ratio)), contentMode: .fit)
            .overlay { Image(uiImage: image).resizable().scaledToFill().blur(radius: 30, opaque: true) }
            .overlay { Image(uiImage: image).resizable().scaledToFit() }
            .clipShape(.rect(cornerRadius: Space.corner))
    }
}

/// Says where a number comes from, so a reading is never taken for a forecast.
struct DataKind: View {
    enum Kind: String { case measured = "Measured", forecast = "Forecast", calculated = "Calculated", experiment = "Experiment" }
    var kind: Kind
    var body: some View {
        let (icon, tint): (String, Color) = switch kind {
        case .measured: ("sensor", Palette.positive)
        case .forecast: ("clock.arrow.circlepath", Palette.teal)
        case .calculated: ("function", Palette.muted)
        case .experiment: ("flask", Palette.clay)
        }
        HStack(spacing: 4) { Image(systemName: icon).imageScale(.small); Text(kind.rawValue) }
            .font(.caption.weight(.bold)).foregroundStyle(tint)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .overlay(Capsule().strokeBorder(tint.opacity(0.6)))
            .fixedSize()
    }
}
