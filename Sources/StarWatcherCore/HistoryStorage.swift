import Foundation

/// Persists the tracker state as JSON.
public struct HistoryStorage: Sendable {
    private let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    public static var standard: HistoryStorage {
        HistoryStorage(
            fileURL: URL.applicationSupportDirectory.appending(path: "GitHubStarWatcher/history.json"))
    }

    /// Returns an empty state if nothing was stored yet. An unreadable file is
    /// moved aside instead of being overwritten by the next save.
    public func load() -> TrackerState {
        guard let data = try? Data(contentsOf: fileURL) else { return TrackerState() }
        do {
            return try JSONDecoder().decode(TrackerState.self, from: data)
        } catch {
            let backup = fileURL.appendingPathExtension("corrupt")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.moveItem(at: fileURL, to: backup)
            return TrackerState()
        }
    }

    public func save(_ state: TrackerState) throws {
        try FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(state).write(to: fileURL, options: .atomic)
    }
}
