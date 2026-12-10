import SwiftUI

/// A kit colour from the server's `#RRGGBB` (projectZ#750), and the text that
/// reads on it. An unreadable value is the brand's own.
struct LineupKit: Equatable {
    let red: Double
    let green: Double
    let blue: Double

    init(_ hex: String) {
        let digits = hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        let value = UInt32(digits, radix: 16) ?? 0x6D3FE8
        red = Double((value >> 16) & 0xFF) / 255
        green = Double((value >> 8) & 0xFF) / 255
        blue = Double(value & 0xFF) / 255
    }

    var colour: Color { Color(red: red, green: green, blue: blue) }

    /// White on a dark shirt, near-black on a light one (relative luminance).
    var ink: Color {
        let lum = 0.2126 * red + 0.7152 * green + 0.0722 * blue
        return lum > 0.6 ? Color(hex: 0x101016) : .white
    }

    /// `#RRGGBB`, as the server takes it.
    static func hex(_ colour: Color) -> String {
        let ui = UIColor(colour)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        let clamp = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }
}
