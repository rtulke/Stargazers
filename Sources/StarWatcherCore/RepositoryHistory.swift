import Foundation

/// Locally archived star history of one repository.
public struct RepositoryHistory: Codable, Sendable {
    public static let retention: TimeInterval = 400 * 86_400

    public var repository: Repository
    /// Newest first.
    public private(set) var events: [StarEvent]
    public private(set) var losses: [StarLoss]
    /// Events older than this date may be missing. `nil` means the archive is complete.
    public private(set) var coverageStart: Date?
    /// The "owner/name" entry the user added, or `nil` for the account's own repositories.
    public var customName: String?

    public init(
        repository: Repository, events: [StarEvent] = [], losses: [StarLoss] = [],
        coverageStart: Date? = nil, customName: String? = nil
    ) {
        self.repository = repository
        self.events = events.sorted { $0.date > $1.date }
        self.losses = losses
        self.coverageStart = coverageStart
        self.customName = customName
    }

    /// Creates the baseline from a first snapshot.
    public init(snapshot: RepositorySnapshot, customName: String? = nil, now: Date) {
        self.init(
            repository: snapshot.repository,
            events: snapshot.events,
            coverageStart: snapshot.hasOlderEvents ? snapshot.events.last?.date ?? now : nil,
            customName: customName
        )
        prune(now: now)
    }

    /// Merges a newer snapshot and returns what changed, or `nil` if nothing did.
    public mutating func merge(_ snapshot: RepositorySnapshot, now: Date) -> RepositoryChange? {
        let known = Set(events.map(\.id))
        let unknown = snapshot.events.filter { !known.contains($0.id) }
        // Unknown events from before the covered range are backfill, not new stars.
        let gained = unknown.filter { event in coverageStart.map { event.date > $0 } ?? true }

        let oldestFetched = snapshot.events.last?.date
        let isConnected: Bool
        if !snapshot.hasOlderEvents {
            isConnected = true
        } else if let oldestFetched, let newestKnown = events.first?.date {
            isConnected = oldestFetched <= newestKnown
        } else {
            isConnected = false
        }

        // Whatever the new stars do not explain must have been removed.
        var lost = 0
        if isConnected {
            let difference = repository.stars + gained.count - snapshot.repository.stars
            if difference > 0 {
                lost = difference
                losses.append(StarLoss(count: difference, date: now))
            } else if difference < 0 {
                retractLosses(-difference, now: now)
            }
        }

        if !snapshot.hasOlderEvents {
            coverageStart = nil
        } else if isConnected {
            if let start = coverageStart, let oldestFetched { coverageStart = min(start, oldestFetched) }
        } else {
            coverageStart = oldestFetched ?? now
        }

        repository = snapshot.repository
        events = (events + unknown).sorted { $0.date > $1.date }
        prune(now: now)

        guard !gained.isEmpty || lost > 0 else { return nil }
        return RepositoryChange(repository: repository, gained: gained, lost: lost)
    }

    /// GitHub's counter can lag behind the stargazer list, which looks like a loss
    /// until the counter catches up. Undo such recent phantom losses.
    private mutating func retractLosses(_ count: Int, now: Date) {
        var remaining = count
        for index in losses.indices.reversed() where remaining > 0 {
            guard now.timeIntervalSince(losses[index].date) < 86_400 else { break }
            let retracted = min(remaining, losses[index].count)
            losses[index].count -= retracted
            remaining -= retracted
        }
        losses.removeAll { $0.count == 0 }
    }

    private mutating func prune(now: Date) {
        let cutoff = now.addingTimeInterval(-Self.retention)
        losses.removeAll { $0.date < cutoff }
        guard let oldest = events.last, oldest.date < cutoff else { return }
        events.removeAll { $0.date < cutoff }
        coverageStart = max(coverageStart ?? cutoff, cutoff)
    }
}
