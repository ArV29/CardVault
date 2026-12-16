@preconcurrency import FirebaseFirestore
import Foundation

/// Mirrors users/{uid}/transactions, the same way FirestoreCardSync mirrors cards.
@MainActor
final class FirestoreTransactionSync: TransactionSyncing {
    private let collection: CollectionReference
    private var listener: ListenerRegistration?
    private weak var store: TransactionStore?
    private var didFirstMerge = false

    init(uid: String, store: TransactionStore) {
        collection = Firestore.firestore().collection("users").document(uid).collection("transactions")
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
        let remote = snapshot.documents.compactMap { try? $0.data(as: Transaction.self) }
        if !didFirstMerge {
            didFirstMerge = true
            let ids = Set(remote.map(\.id))
            let localOnly = store.transactions.filter { !ids.contains($0.id) }
            if !localOnly.isEmpty {
                upsert(localOnly)
                store.applyRemote(remote + localOnly)
                return
            }
        }
        store.applyRemote(remote)
    }

    func upsert(_ txns: [Transaction]) {
        // Firestore batches hold at most 500 writes.
        for chunk in stride(from: 0, to: txns.count, by: 400).map({ Array(txns[$0..<min($0 + 400, txns.count)]) }) {
            let batch = Firestore.firestore().batch()
            for txn in chunk {
                try? batch.setData(from: txn, forDocument: collection.document(txn.id.uuidString))
            }
            batch.commit()
        }
    }

    func delete(_ id: UUID) {
        collection.document(id.uuidString).delete()
    }
}
