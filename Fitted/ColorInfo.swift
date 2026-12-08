import UIKit

enum ColorInfo {
    static let names = ["Black", "White", "Gray", "Beige", "Brown", "Red", "Orange",
                        "Yellow", "Green", "Blue", "Purple", "Pink"]

    static func uiColor(_ hex: String) -> UIColor {
        let v = UInt32(hex.dropFirst(), radix: 16) ?? 0x808080
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255,
                       green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }

    static func hex(_ color: UIColor) -> String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let c = [r, g, b].map { Int((min(max($0, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c[0], c[1], c[2])
    }

    private static func hsb(_ hex: String) -> (h: Double, s: Double, b: Double) {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        uiColor(hex).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return (h * 360, s, b)
    }

    /// Coarse color family, used for the closet color filter.
    static func name(_ hex: String) -> String {
        let (h, s, b) = hsb(hex)
        if b < 0.2 { return "Black" }
        if s < 0.15 { return b > 0.85 ? "White" : "Gray" }
        switch h {
        case 15..<45:
            if s < 0.6 && b > 0.7 { return "Beige" }
            return b < 0.6 ? "Brown" : "Orange"
        case 45..<70: return "Yellow"
        case 70..<170: return "Green"
        case 170..<260: return "Blue"
        case 260..<300: return "Purple"
        case 300..<345: return "Pink"
        default: return (s < 0.5 && b > 0.8) ? "Pink" : "Red"
        }
    }

    /// Initial guess only; the user can flip it per item (e.g. olive or burgundy as neutrals).
    static func guessNeutral(_ hex: String) -> Bool {
        let n = name(hex)
        return ["Black", "White", "Gray", "Beige", "Brown"].contains(n) || (n == "Blue" && hsb(hex).b < 0.4) // navy
    }
}
