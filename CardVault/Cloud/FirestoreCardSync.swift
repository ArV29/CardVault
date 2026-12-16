@preconcurrency import FirebaseFirestore
import Foundation

/// Mirrors users/{uid}/cards. Firestore's offline cache keeps it working without a network,
/// and writes made offline go up as soon as the phone is back online.
@MainActor
final class FirestoreCardSync: CardSyncing {
    private let collection: CollectionReference
    private var listener: ListenerRegistration?
    private weak var store: CardStore?
    private var didFirstMerge = false
    private(set) var lastError: String?
    var onStatus: ((SyncStatus) -> Void)?

    init(uid: String, store: CardStore) {
        collection = Firestore.firestore().collection("users").document(uid).collection("cards")
        self.store = store
    }

    func start() {
        listener?.remove()
        didFirstMerge = false
        listener = collection.addSnapshotListener(includeMetadataChanges: true) { [weak self] snapshot, error in
            MainActor.assumeIsolated {
                self?.received(snapshot, error)
            }
        }
    }

    func stop() {
        listener?.remove()
        listener = nil
    }

    private func received(_ snapshot: QuerySnapshot?, _ error: Error?) {
        guard let store else { return }
        if let error {
            onStatus?(.failed(error.localizedDescription))
            return
        }
        guard let snapshot else { return }
        let remote = snapshot.documents.compactMap { try? $0.data(as: Card.self) }

        if !didFirstMerge {
            didFirstMerge = true
            // First sign-in on this phone: upload cards that only exist locally.
            let remoteIDs = Set(remote.map(\.id))
            let localOnly = store.cards.filter { !remoteIDs.contains($0.id) }
            if !localOnly.isEmpty {
                upsert(localOnly)
                store.applyRemote(remote + localOnly)
                return
            }
        }
        store.applyRemote(remote)
        onStatus?(snapshot.metadata.hasPendingWrites ? .uploading : (snapshot.metadata.isFromCache ? .offline : .synced(.now)))
    }

    func upsert(_ cards: [Card]) {
        let batch = Firestore.firestore().batch()
        for card in cards {
            do {
                try batch.setData(from: card, forDocument: collection.document(card.id.uuidString))
            } catch {
                onStatus?(.failed("Couldn't encode \(card.displayName)"))
            }
        }
        batch.commit { [weak self] error in
            guard let error else { return }
            let message = error.localizedDescription
            Task { @MainActor in self?.onStatus?(.failed(message)) }
        }
    }

    func delete(_ id: Card.ID) {
        collection.document(id.uuidString).delete()
    }
}

enum SyncStatus: Equatable, Sendable {
    case off
    case offline
    case uploading
    case synced(Date)
    case failed(String)

    var label: String {
        switch self {
        case .off: "Not signed in"
        case .offline: "Offline, changes are saved and will sync"
        case .uploading: "Syncing\u{2026}"
        case .synced(let date): "Synced \(date.formatted(.relative(presentation: .named)))"
        case .failed(let message): "Sync problem: \(message)"
        }
    }
}
