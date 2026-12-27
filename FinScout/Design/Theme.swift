import SwiftUI
import UIKit

/// Colour tokens from the design specification. Each pair was checked for contrast by scripts/check_contrast.py.
enum Palette {
    static let surface = token(0xFBF6EA, 0x0E1914)
    static let raised = token(0xFFFCF4, 0x18271F)
    static let sand = token(0xEFE8D7, 0x24362C)
    static let text = token(0x14301F, 0xF4F3E8)
    static let muted = token(0x575E52, 0xA9B5A9, strong: (0x353C32, 0xD6DED3))
    static let pine = token(0x1F4D33, 0x9CCBA4)
    static let teal = token(0x1C5A4C, 0x9AD3BE)
    static let clay = token(0xA9450F, 0xF58A4B)
    static let border = token(0xDDD5C1, 0x33463A, strong: (0x6F7466, 0x8CA294))
    static let positive = token(0x1B6138, 0x97D9A2)
    static let attention = token(0x7A4A05, 0xF2C063)
    static let failure = token(0xA73631, 0xFFABA4)
    /// Filled buttons, selected chips and the camera panel. Always with onFill text.
    static let pineFill = token(0x1F4D33, 0x2F6E49)
    static let clayFill = token(0xBC4F17, 0xBC4F17)
    static let onFill = token(0xFFFFFF, 0xFFFFFF)
    /// Quiet highlight behind a rating or the selected tab.
    static let sage = token(0xDDE8C6, 0x2C4A35)
    static let peach = token(0xFBE0C6, 0x3A2A1C)
    static let positiveSwitch = token(0x2B7A47, 0x3F9A5C)
    /// Sun symbols only, never text.
    static let sun = token(0xD9701B, 0xF7A85B)
    /// The camera screen stays dark in both modes.
    static let night = Color(red: 0x0E / 255, green: 0x19 / 255, blue: 0x14 / 255)
    static let nightPanel = Color(red: 0x1B / 255, green: 0x36 / 255, blue: 0x27 / 255)

    /// `strong` is used when Increase Contrast is on, which also helps in bright sun.
    private static func token(_ light: UInt32, _ dark: UInt32, strong: (light: UInt32, dark: UInt32)? = nil) -> Color {
        Color(uiColor: UIColor {
            let isDark = $0.userInterfaceStyle == .dark
            if let strong, $0.accessibilityContrast == .high { return rgb(isDark ? strong.dark : strong.light) }
            return rgb(isDark ? dark : light)
        })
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
    var tint: Color = Palette.pineFill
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
            .background(Palette.sand, in: .rect(cornerRadius: 14))
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.45)
            .contentShape(.rect)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
    /// The one main action on a screen.
    static var action: PrimaryButtonStyle { PrimaryButtonStyle(tint: Palette.clayFill) }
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
