import SwiftUI

/// Original drawn landscape for page headers. No photograph and no imported artwork.
struct RiverScene: View {
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        Canvas { context, size in
            let dark = scheme == .dark
            let w = size.width, h = size.height
            func c(_ light: (Double, Double, Double), _ night: (Double, Double, Double)) -> Color {
                let v = dark ? night : light
                return Color(red: v.0, green: v.1, blue: v.2)
            }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [c((0.80, 0.88, 0.84), (0.07, 0.14, 0.15)), c((0.98, 0.93, 0.84), (0.24, 0.38, 0.35))]),
                startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.7)))
            let sun = CGRect(x: w * 0.68, y: h * 0.16, width: 46, height: 46)
            context.fill(Path(ellipseIn: sun), with: .color(c((0.96, 0.75, 0.50), (0.80, 0.82, 0.74))))

            func ridge(_ base: Double, _ amplitude: Double, _ seed: Double, _ color: Color) {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: h))
                for x in stride(from: 0.0, through: w, by: 4) {
                    let t = x / 90 + seed
                    let y = h * base - amplitude * (0.55 * sin(t) + 0.3 * sin(t * 2.3 + 1.3) + 0.15 * sin(t * 4.1 + seed))
                    p.addLine(to: CGPoint(x: x, y: y))
                }
                p.addLine(to: CGPoint(x: w, y: h))
                p.closeSubpath()
                context.fill(p, with: .color(color))
            }
            ridge(0.52, 22, 0.4, c((0.62, 0.75, 0.70), (0.19, 0.33, 0.30)))
            ridge(0.62, 16, 3.1, c((0.40, 0.58, 0.52), (0.15, 0.28, 0.25)))

            func trees(_ base: Double, _ height: Double, _ step: Double, _ seed: Double, _ color: Color) {
                var p = Path()
                var x = -step
                var i = seed
                while x < w + step {
                    let wobble = 0.65 + 0.35 * abs(sin(i * 12.9898))
                    let th = height * wobble, half = step * 0.62, y = h * base
                    for tier in 0..<3 {
                        let k = Double(tier)
                        p.move(to: CGPoint(x: x, y: y - th + th * 0.2 * k))
                        p.addLine(to: CGPoint(x: x + half * (0.5 + 0.25 * k), y: y - th * (0.55 - 0.2 * k)))
                        p.addLine(to: CGPoint(x: x - half * (0.5 + 0.25 * k), y: y - th * (0.55 - 0.2 * k)))
                        p.closeSubpath()
                    }
                    x += step * (0.8 + 0.5 * abs(cos(i * 7.7)))
                    i += 1
                }
                p.addRect(CGRect(x: 0, y: h * base - height * 0.16, width: w, height: height * 0.2))
                context.fill(p, with: .color(color))
            }
            trees(0.76, 44, 13, 2, c((0.20, 0.40, 0.33), (0.10, 0.22, 0.18)))
            let water = CGRect(x: 0, y: h * 0.755, width: w, height: h * 0.25)
            context.fill(Path(water), with: .linearGradient(
                Gradient(colors: [c((0.42, 0.63, 0.60), (0.12, 0.25, 0.24)), c((0.20, 0.45, 0.42), (0.06, 0.13, 0.12))]),
                startPoint: CGPoint(x: 0, y: water.minY), endPoint: CGPoint(x: 0, y: h)))
            for i in 0..<9 {
                let k = Double(i)
                let y = water.minY + water.height * (0.12 + 0.1 * k)
                let x = w * (0.08 + 0.83 * abs(sin(k * 2.4)))
                var line = Path()
                line.move(to: CGPoint(x: x, y: y))
                line.addQuadCurve(to: CGPoint(x: x + 40 + 8 * k, y: y), control: CGPoint(x: x + 20 + 4 * k, y: y - 3))
                context.stroke(line, with: .color(.white.opacity(dark ? 0.12 : 0.35)), lineWidth: 1.4)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Large title over the landscape. The scrim keeps the text readable in both modes.
struct SceneHeader: View {
    var title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.largeTitle.weight(.bold)).foregroundStyle(Palette.text).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(.subheadline.weight(.medium)).foregroundStyle(Palette.text) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Space.gutter)
        .padding(.top, 84)
        .padding(.bottom, Space.m)
        .background {
            RiverScene()
                .overlay(LinearGradient(colors: [Palette.surface.opacity(0), Palette.surface.opacity(0.75), Palette.surface], startPoint: .top, endPoint: .bottom))
                .ignoresSafeArea(edges: .top)
        }
    }
}

/// Quiet map contour lines behind empty areas.
struct Contours: View {
    var body: some View {
        Canvas { context, size in
            for ring in 0..<9 {
                var p = Path()
                let r = 40 + Double(ring) * 34
                for a in stride(from: 0.0, through: 2 * Double.pi + 0.05, by: 0.05) {
                    let k = r * (1 + 0.12 * sin(a * 3 + Double(ring) * 0.25) + 0.06 * sin(a * 5))
                    let pt = CGPoint(x: size.width * 0.82 + k * cos(a), y: size.height * 0.25 + k * 0.8 * sin(a))
                    if a == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
                }
                context.stroke(p, with: .color(Palette.teal.opacity(0.13)), lineWidth: 1)
            }
        }
        .accessibilityHidden(true)
    }
}
