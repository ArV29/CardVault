import SwiftUI
import UIKit

/// Default artwork for Indian issuers that aren't in cards.json, in each bank's own colours.
enum IssuerDesigns {
    private static let table: [(match: [String], design: CardDesign)] = [
        (["hdfc"], CardDesign(from: "#0B2A5B", to: "#1E5AA8", ink: "#FFFFFF", pattern: .lines)),
        (["icici"], CardDesign(from: "#7A1F12", to: "#E0612A", ink: "#FFFFFF", pattern: .waves)),
        (["sbi"], CardDesign(from: "#0B3D91", to: "#2A7DE1", ink: "#FFFFFF", pattern: .hex)),
        (["axis"], CardDesign(from: "#5E0F2B", to: "#A5224F", ink: "#FFFFFF", pattern: .lines)),
        (["kotak"], CardDesign(from: "#B2001E", to: "#EF3E36", ink: "#FFFFFF", pattern: .dots)),
        (["indusind"], CardDesign(from: "#4A1C10", to: "#9C3B1B", ink: "#FFF4E8", pattern: .brushed)),
        (["yes"], CardDesign(from: "#00285F", to: "#0067B1", ink: "#FFFFFF", pattern: .waves)),
        (["idfc"], CardDesign(from: "#5C1018", to: "#9D1D27", ink: "#FFFFFF", pattern: .hex)),
        (["rbl"], CardDesign(from: "#1B1464", to: "#3B5BDB", ink: "#FFFFFF", pattern: .lines)),
        (["standard chartered", "sc "], CardDesign(from: "#0B3B7A", to: "#38A538", ink: "#FFFFFF", pattern: .waves)),
        (["american express", "amex"], CardDesign(from: "#8A8F99", to: "#D7DBE2", ink: "#16181D", pattern: .brushed)),
        (["au "], CardDesign(from: "#4B1E6D", to: "#E8618C", ink: "#FFFFFF", pattern: .dots)),
        (["federal"], CardDesign(from: "#0A2C6B", to: "#F2B705", ink: "#FFFFFF", pattern: .lines)),
        (["bob", "bank of baroda", "onecard"], CardDesign(from: "#1A1A1A", to: "#3A3A3A", ink: "#F5F6FA", pattern: .brushed)),
        (["citi"], CardDesign(from: "#003B70", to: "#0A7CC1", ink: "#FFFFFF", pattern: .waves)),
        (["hsbc"], CardDesign(from: "#DB0011", to: "#6B0008", ink: "#FFFFFF", pattern: .hex)),
        (["scapia"], CardDesign(from: "#2E1065", to: "#7C3AED", ink: "#FFFFFF", pattern: .dots)),
        (["tata", "neu"], CardDesign(from: "#2A0F4F", to: "#6E2BB8", ink: "#FFFFFF", pattern: .waves)),
    ]

    /// The bank's default look, matched on the issuer name; nil when the bank is unknown.
    static func design(forIssuer issuer: String) -> CardDesign? {
        let name = issuer.lowercased() + " "
        return table.first { entry in entry.match.contains { name.hasPrefix($0) || name.contains(" " + $0) } }?.design
    }
}

extension CardDesign {
    /// A design from two colours, with the text colour chosen for contrast.
    static func custom(from: Color, to: Color, pattern: CardPattern) -> CardDesign {
        let start = from.hexString
        let end = to.hexString
        let luminance = (Color(hex: start).luminance + Color(hex: end).luminance) / 2
        return CardDesign(from: start, to: end, ink: luminance > 0.6 ? "#16181D" : "#FFFFFF", pattern: pattern)
    }
}

extension CardPattern {
    var label: String { rawValue.capitalized }
}

extension Color {
    /// "#RRGGBB" in sRGB.
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
    }

    /// Relative luminance from 0 (black) to 1 (white).
    var luminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
}
