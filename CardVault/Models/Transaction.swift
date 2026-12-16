import SwiftUI

/// One card transaction. Spends are positive, refunds and payments negative.
/// The merchant text is sealed with your data key like the other card secrets.
struct Transaction: Codable, Sendable, Identifiable, Hashable {
    enum Source: String, Codable, Sendable {
        case manual, csv, email, sms
    }

    var id = UUID()
    var cardID: UUID
    var date: Date
    var amount: Double
    var category: SpendCategory
    var sealedMerchant: Data
    var source: Source = .manual
    /// Stable fingerprint of date + amount + merchant, so the same row is never imported twice.
    var dedupeKey: String?
    var createdAt = Date.now
    var updatedAt: Date?
}

enum SpendCategory: String, Codable, Sendable, CaseIterable, Identifiable {
    case food, groceries, shopping, travel, fuel, bills, entertainment, health, education, emi, cash, payment, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .food: "Food and dining"
        case .groceries: "Groceries"
        case .shopping: "Shopping"
        case .travel: "Travel"
        case .fuel: "Fuel"
        case .bills: "Bills and utilities"
        case .entertainment: "Entertainment"
        case .health: "Health"
        case .education: "Education"
        case .emi: "EMI"
        case .cash: "Cash"
        case .payment: "Card payment"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .food: "fork.knife"
        case .groceries: "cart.fill"
        case .shopping: "bag.fill"
        case .travel: "airplane"
        case .fuel: "fuelpump.fill"
        case .bills: "bolt.fill"
        case .entertainment: "film.fill"
        case .health: "cross.case.fill"
        case .education: "graduationcap.fill"
        case .emi: "calendar.badge.clock"
        case .cash: "banknote.fill"
        case .payment: "checkmark.seal.fill"
        case .other: "square.grid.2x2.fill"
        }
    }

    var color: Color {
        switch self {
        case .food: Color(hex: "#FF6A3D")
        case .groceries: Color(hex: "#34C759")
        case .shopping: Color(hex: "#AF52DE")
        case .travel: Color(hex: "#0A84FF")
        case .fuel: Color(hex: "#FF9F0A")
        case .bills: Color(hex: "#FFD60A")
        case .entertainment: Color(hex: "#FF375F")
        case .health: Color(hex: "#30D158")
        case .education: Color(hex: "#64D2FF")
        case .emi: Color(hex: "#5E5CE6")
        case .cash: Color(hex: "#8E8E93")
        case .payment: Color(hex: "#13B39A")
        case .other: Color(hex: "#98989D")
        }
    }

    /// Counted as spending in charts (payments and refunds are not).
    var isSpend: Bool { self != .payment }
}
