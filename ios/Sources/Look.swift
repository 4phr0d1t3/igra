import SwiftUI

/// How things look.
enum Look {
    /// The app's colors to choose from (0xRRGGBB), as in Tally. The settings
    /// store a position in this list: never reorder it; only append.
    static let colors: [UInt32] = [
        0x636366, 0xE05A5A, 0xF0A04B, 0xE5B93C, 0x4FC785,
        0x42BDB3, 0x5E9FF0, 0x7B7FF0, 0xA98CF0, 0xE88CC4,
        0x8E8E93, 0xAC8E68, 0x4CB8E8, 0x9CC244,
    ]

    /// The tip jar's: the system's pink reads as red, more so under glass.
    static let pink = Color(hex: 0xFF6EB4)

    /// Black or white, the one with more contrast (WCAG) over 0xRRGGBB.
    static func ink(over rgb: UInt32) -> Color {
        func linear(_ shift: UInt32) -> Double {
            let c = Double((rgb >> shift) & 0xFF) / 255
            return c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        let light = 0.2126 * linear(16) + 0.7152 * linear(8) + 0.0722 * linear(0)
        return (light + 0.05) / 0.05 >= 1.05 / (light + 0.05) ? .black : .white
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255)
    }
}

extension View {
    /// The text of a button with a background, in the ink that reads best on
    /// it. The system writes in white on a filled one, and in the app's color
    /// on a tinted one, which on light can't be read. Disabled, it is gray.
    func onFill(_ ink: Color) -> some View { modifier(OnFill(ink: ink)) }
}

private struct OnFill: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    let ink: Color

    func body(content: Content) -> some View { content.foregroundStyle(enabled ? ink : Color.secondary) }
}

/// An SF Symbol fitted in a square that is a fixed part of its circle, so
/// every icon looks the same size in every circle of the app (badges,
/// pickers, buttons), whatever the symbol's shape.
struct Glyph: View {
    static let ratio: CGFloat = 0.46

    let name: String
    let size: CGFloat

    var body: some View {
        Image(systemName: name)
            .resizable()
            .scaledToFit()
            .fontWeight(.semibold)
            .frame(width: size * Self.ratio, height: size * Self.ratio)
    }
}
