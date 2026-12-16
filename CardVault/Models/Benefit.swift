import Foundation

/// One perk of one of your cards, with where it came from and when.
struct Benefit: Codable, Sendable, Identifiable, Hashable {
    enum Kind: String, Codable, Sendable, CaseIterable, Identifiable {
        case rewards, cashback, lounge, travel, fuel, fees, milestone, insurance, dining, other
        var id: String { rawValue }

        var label: String {
            switch self {
            case .rewards: "Rewards"
            case .cashback: "Cashback"
            case .lounge: "Lounge access"
            case .travel: "Travel"
            case .fuel: "Fuel"
            case .fees: "Fees and waivers"
            case .milestone: "Milestones"
            case .insurance: "Insurance"
            case .dining: "Dining"
            case .other: "Other"
            }
        }

        var symbol: String {
            switch self {
            case .rewards: "star.circle.fill"
            case .cashback: "indianrupeesign.circle.fill"
            case .lounge: "sofa.fill"
            case .travel: "airplane.circle.fill"
            case .fuel: "fuelpump.circle.fill"
            case .fees: "tag.circle.fill"
            case .milestone: "flag.checkered.circle.fill"
            case .insurance: "shield.lefthalf.filled"
            case .dining: "fork.knife.circle.fill"
            case .other: "sparkles"
            }
        }

        /// Maps whatever word the model or a person used onto a kind.
        init(loose text: String) {
            let t = text.lowercased()
            self = Kind.allCases.first { t.contains($0.rawValue) }
                ?? (t.contains("reward") || t.contains("point") ? .rewards
                    : t.contains("fee") || t.contains("waiv") ? .fees
                    : t.contains("lounge") ? .lounge
                    : .other)
        }
    }

    enum Origin: String, Codable, Sendable {
        case manual, onDeviceAI, catalog
    }

    var id = UUID()
    var cardID: UUID
    var kind: Kind
    var title: String
    var detail: String
    var sourceURL: URL?
    var asOf: Date = .now
    var origin: Origin = .manual
    var updatedAt: Date?
}
