@preconcurrency import FirebaseFirestore
import Foundation

/// Mirrors users/{uid}/benefits.
@MainActor
final class FirestoreBenefitSync: BenefitSyncing {
    private let collection: CollectionReference
    private var listener: ListenerRegistration?
    private weak var store: BenefitStore?
    private var didFirstMerge = false

    init(uid: String, store: BenefitStore) {
        collection = Firestore.firestore().collection("users").document(uid).collection("benefits")
        self.store = store
    }

    func start() {
        listener?.remove()
        didFirstMerge = false
        listener = collection.addSnapshotListener { [weak self] snapshot, _ in
            MainActor.assumeIsolated { self?.received(snapshot) }
        }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    private func received(_ snapshot: QuerySnapshot?) {
        guard let store, let snapshot else { return }
        let remote = snapshot.documents.compactMap { try? $0.data(as: Benefit.self) }
        if !didFirstMerge {
            didFirstMerge = true
            let ids = Set(remote.map(\.id))
            let localOnly = store.benefits.filter { !ids.contains($0.id) }
            if !localOnly.isEmpty {
                upsert(localOnly)
                store.applyRemote(remote + localOnly)
                return
            }
        }
        store.applyRemote(remote)
    }

    func upsert(_ items: [Benefit]) {
        let batch = Firestore.firestore().batch()
        for item in items {
            try? batch.setData(from: item, forDocument: collection.document(item.id.uuidString))
        }
        batch.commit()
    }

    func delete(_ id: UUID) {
        collection.document(id.uuidString).delete()
    }
}
