import Foundation

/// A short on-device history of what the app did (sync, Gmail, errors), for Settings → Diagnostics.
/// Only plain status text goes in: never card numbers, CVVs, PINs, merchants or secrets.
@MainActor
@Observable
final class DebugLog {
    enum Area: String, Codable, Sendable, CaseIterable {
        case app, lock, sync, gmail, error
    }

    struct Entry: Codable, Sendable, Identifiable, Equatable {
        var id = UUID()
        var date = Date.now
        var area: Area
        var message: String
    }

    static let shared = DebugLog()
    static let capacity = 500

    private(set) var entries: [Entry] = []
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(fileURL: URL = URL.applicationSupportDirectory.appending(path: "vault/debug-log.json")) {
        self.fileURL = fileURL
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode([Entry].self, from: data) {
            entries = saved
        }
    }

    func add(_ area: Area, _ message: String) {
        entries.append(Entry(area: area, message: String(message.prefix(300))))
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
        scheduleSave()
    }

    func clear() {
        entries = []
        saveNow()
    }

    /// Plain text for Copy / Share, newest last.
    var text: String {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        return entries.map { "\(formatter.string(from: $0.date)) [\($0.area.rawValue)] \($0.message)" }
            .joined(separator: "\n")
    }

    // Writes are batched a second apart so a burst of events is one disk write.
    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        do {
            try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try JSONEncoder().encode(entries).write(to: fileURL, options: [.atomic, .completeFileProtectionUnlessOpen])
        } catch {
            // Nothing sensible to do: the log is best-effort.
        }
    }
}

/// Shorthand: `debugLog(.gmail, "3 new transactions")`.
@MainActor
func debugLog(_ area: DebugLog.Area, _ message: String) {
    DebugLog.shared.add(area, message)
}
