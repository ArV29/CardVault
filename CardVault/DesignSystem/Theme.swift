import SwiftUI
import UIKit

/// Colour and type tokens taken from the approved Liquid Glass prototype.
enum Theme {
    static let background = Color.dynamic(light: "#EDF0F5", dark: "#05060A")
    static let ink = Color.dynamic(light: "#0B0C10", dark: "#F5F6FA")
    static let ink2 = Color.dynamic(light: "#545B6B", dark: "#A9AFBE")
    static let ink3 = Color.dynamic(light: "#6B7282", dark: "#7D8394")
    static let accent = Color.dynamic(light: "#5B47F5", dark: "#8E7BFF")
    static let accentInk = Color.dynamic(light: "#FFFFFF", dark: "#0B0A14")
    static let positive = Color.dynamic(light: "#0B8F71", dark: "#4FE3C1")
    static let warning = Color.dynamic(light: "#A66A00", dark: "#FFC145")
    static let due = Color.dynamic(light: "#D24A26", dark: "#FF7A59")
    static let separator = Color.dynamic(light: "#0F142814", dark: "#FFFFFF12")

    /// Ambient colour blobs that the glass refracts.
    static let ambientViolet = Color(hex: "#5B3DF5")
    static let ambientTeal = Color(hex: "#13B39A")
    static let ambientOrange = Color(hex: "#FF6A3D")

    static let panelRadius: CGFloat = 26
    static let cardRadius: CGFloat = 20
    static let screenPadding: CGFloat = 20
}

extension Font {
    static let screenTitle = Font.system(size: 34, weight: .bold)
    static let sectionTitle = Font.system(size: 19, weight: .semibold)
    static func amount(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .rounded).monospacedDigit()
    }
    static let cardNumber = Font.system(size: 19, weight: .medium, design: .monospaced)
}

extension UIColor {
    /// Accepts "#RRGGBB" or "#RRGGBBAA".
    convenience init(hex: String) {
        var text = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("#") { text.removeFirst() }
        var value: UInt64 = 0
        Scanner(string: text).scanHexInt64(&value)
        let hasAlpha = text.count == 8
        let r = CGFloat((value >> (hasAlpha ? 24 : 16)) & 0xFF) / 255
        let g = CGFloat((value >> (hasAlpha ? 16 : 8)) & 0xFF) / 255
        let b = CGFloat((value >> (hasAlpha ? 8 : 0)) & 0xFF) / 255
        let a = hasAlpha ? CGFloat(value & 0xFF) / 255 : 1
        self.init(red: r, green: g, blue: b, alpha: a)
    }
}

extension Color {
    init(hex: String) {
        self.init(uiColor: UIColor(hex: hex))
    }

    static func dynamic(light: String, dark: String) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light)
        })
    }
}
