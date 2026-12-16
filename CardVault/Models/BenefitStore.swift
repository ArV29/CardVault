import Foundation

/// Your benefits per card: local file plus users/{uid}/benefits in Firestore.
@MainActor
@Observable
final class BenefitStore {
    private(set) var benefits: [Benefit] = []
    @ObservationIgnored weak var sync: (any BenefitSyncing)?
    private let fileURL: URL

    init(fileURL: URL = BenefitStore.defaultURL) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Benefit].self, from: data) {
            benefits = saved
        }
    }

    nonisolated static var defaultURL: URL {
        URL.applicationSupportDirectory.appending(path: "vault/benefits.json")
    }

    func benefits(for cardID: UUID) -> [Benefit] {
        benefits.filter { $0.cardID == cardID }
            .sorted { (Benefit.Kind.allCases.firstIndex(of: $0.kind) ?? 0, $0.title) < (Benefit.Kind.allCases.firstIndex(of: $1.kind) ?? 0, $1.title) }
    }

    func save(_ items: [Benefit]) {
        for var item in items {
            item.updatedAt = .now
            if let i = benefits.firstIndex(where: { $0.id == item.id }) {
                benefits[i] = item
            } else {
                benefits.append(item)
            }
        }
        persist()
        sync?.upsert(items)
    }

    func delete(_ id: UUID) {
        benefits.removeAll { $0.id == id }
        persist()
        sync?.delete(id)
    }

    func applyRemote(_ remote: [Benefit]) {
        benefits = remote
        persist()
    }

    func wipe() {
        benefits = []
        try? FileManager.default.removeItem(at: fileURL)
    }

    private func persist() {
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(benefits).write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
    }
}

@MainActor
protocol BenefitSyncing: AnyObject {
    func upsert(_ items: [Benefit])
    func delete(_ id: UUID)
}
