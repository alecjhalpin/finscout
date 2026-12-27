import SwiftUI
import UIKit

/// Colour tokens from the design specification. Each pair was checked for contrast by scripts/check_contrast.py.
enum Palette {
    static let surface = token(0xF7F5EE, 0x101B19)
    static let raised = token(0xFFFFFF, 0x1A2925)
    static let text = token(0x132D28, 0xF4F6EF)
    static let muted = token(0x52645D, 0xAABAB1)
    static let pine = token(0x174C3C, 0x86C7A6)
    static let teal = token(0x17665F, 0x8DD5CB)
    static let clay = token(0xA94D27, 0xF4A87A)
    static let border = token(0xCFD8D1, 0x344A40)
    static let positive = token(0x176342, 0x90DBAB)
    static let attention = token(0x795102, 0xF1C46A)
    static let failure = token(0xA73631, 0xFFABA4)
    /// Text on a filled brand or status colour: white in light mode, deep pine in dark mode.
    static let onFill = token(0xFFFFFF, 0x101B19)
    /// The camera screen stays dark in both modes.
    static let night = Color(red: 0x10 / 255, green: 0x1B / 255, blue: 0x19 / 255)

    private static func token(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? rgb(dark) : rgb(light) })
    }
    private static func rgb(_ v: UInt32) -> UIColor {
        UIColor(red: CGFloat(v >> 16 & 0xFF) / 255, green: CGFloat(v >> 8 & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

enum Space {
    static let xs: CGFloat = 4
    static let s: CGFloat = 8
    static let m: CGFloat = 16
    static let l: CGFloat = 24
    static let xl: CGFloat = 32
    static let gutter: CGFloat = 18
    static let corner: CGFloat = 16
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Palette.pine
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Space.m)
            .foregroundStyle(Palette.onFill)
            .background(tint, in: .rect(cornerRadius: 14))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .contentShape(.rect)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: 50)
            .padding(.horizontal, Space.m)
            .foregroundStyle(Palette.pine)
            .background(Palette.raised, in: .rect(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Palette.pine.opacity(0.45)))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    /// The one main action on a screen.
    static var action: PrimaryButtonStyle { PrimaryButtonStyle(tint: Palette.clay) }
}
extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

extension View {
    /// A raised panel: the only container style in the app.
    func panel(padding: CGFloat = Space.m) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.raised, in: .rect(cornerRadius: Space.corner))
            .overlay(RoundedRectangle(cornerRadius: Space.corner).strokeBorder(Palette.border.opacity(0.7)))
    }
    func screenBackground() -> some View { background(Palette.surface.ignoresSafeArea()) }
}
