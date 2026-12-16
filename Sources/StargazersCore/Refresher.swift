import Foundation

/// Fetches the current state from GitHub and merges it into the local archive.
public struct Refresher: Sendable {
    public struct Options: Sendable {
        /// Also list own repositories that have no stars.
        public var includeStarless: Bool
        /// Additional "owner/name" repositories to watch.
        public var customRepositories: [String]

        public init(includeStarless: Bool = false, customRepositories: [String] = []) {
            self.includeStarless = includeStarless
            self.customRepositories = customRepositories
        }
    }

    public struct Result: Sendable {
        public let state: TrackerState
        public let changes: [RepositoryChange]
        /// Custom repositories that do not exist or are not accessible.
        public let unavailable: [String]
    }

    /// Slightly more than the longest period.
    private static let depth: TimeInterval = 366 * 86_400
    /// Upper bound of extra stargazer pages (100 each) per repository and refresh.
    private static let maximumPages = 30

    private let client: GitHubClient

    public init(client: GitHubClient) {
        self.client = client
    }

    public func refresh(_ previous: TrackerState, options: Options, now: Date = .now) async throws -> Result {
        var owned: [GitHubClient.FetchedRepository] = []
        var login = ""
        var cursor: String?
        var isCompleteListing = false
        repeat {
            let page = try await client.ownedRepositories(after: cursor)
            login = page.login
            owned += page.snapshots
            cursor = page.nextCursor
            isCompleteListing = cursor == nil
            // The listing is sorted by stars, so everything after a zero is zero as well.
            if !options.includeStarless, page.snapshots.last?.snapshot.repository.stars == 0 { break }
        } while cursor != nil

        let isSameAccount = previous.accountLogin == login
        let known = previous.histories.filter { isSameAccount || $0.value.customName != nil }
        let previousRefresh = isSameAccount ? previous.lastRefresh : nil

        var histories: [String: RepositoryHistory] = [:]
        var changes: [RepositoryChange] = []

        func record(_ fetched: GitHubClient.FetchedRepository, customName: String?) async throws {
            let id = fetched.snapshot.repository.id
            guard histories[id] == nil else { return }
            let snapshot = try await deepen(fetched, history: known[id], now: now)
            if var history = known[id] {
                if let change = history.merge(snapshot, now: now) { changes.append(change) }
                history.customName = customName
                histories[id] = history
            } else {
                histories[id] = RepositoryHistory(snapshot: snapshot, customName: customName, now: now)
                // An own repository showing up for the first time may just have got its first star.
                if customName == nil, let previousRefresh {
                    let gained = snapshot.events.filter { $0.date > previousRefresh }
                    if !gained.isEmpty {
                        changes.append(.init(repository: snapshot.repository, gained: gained, lost: 0))
                    }
                }
            }
        }

        for repository in owned { try await record(repository, customName: nil) }

        // Own repositories beyond the point where the listing stopped.
        if !isCompleteListing {
            for (id, history) in known where history.customName == nil && histories[id] == nil {
                guard history.repository.stars > 0 else {
                    histories[id] = history
                    continue
                }
                do {
                    let fetched = try await client.repository(id: id)
                    if fetched.snapshot.repository.owner == login {
                        try await record(fetched, customName: nil)
                    }
                } catch GitHubError.notFound {
                    continue  // Deleted in the meantime.
                }
            }
        }

        var unavailable: [String] = []
        for name in options.customRepositories {
            do {
                let fetched = try await client.repository(named: name)
                let id = fetched.snapshot.repository.id
                if histories[id] != nil {
                    // An own repository that the user also added by hand.
                    histories[id]?.customName = name
                } else {
                    try await record(fetched, customName: name)
                }
            } catch GitHubError.notFound {
                unavailable.append(name)
            }
        }

        return Result(
            state: TrackerState(accountLogin: login, lastRefresh: now, histories: histories),
            changes: changes,
            unavailable: unavailable)
    }

    /// Loads older stargazer pages until the snapshot connects to the archive
    /// or covers the longest period.
    private func deepen(
        _ fetched: GitHubClient.FetchedRepository, history: RepositoryHistory?, now: Date
    ) async throws -> RepositorySnapshot {
        let start = now.addingTimeInterval(-Self.depth)
        var target = history?.events.first?.date ?? start
        // Complete an archive that does not cover the longest period yet, unless the
        // repository is so popular that the page limit was the reason.
        if let history, let coverage = history.coverageStart, coverage > start,
            history.events.count < Self.maximumPages * 100
        {
            target = min(target, start)
        }
        var snapshot = fetched.snapshot
        var cursor = fetched.nextCursor
        var pages = 0
        while let current = cursor, pages < Self.maximumPages,
            let oldest = snapshot.events.last?.date, oldest > target
        {
            let next = try await client.repository(id: snapshot.repository.id, after: current)
            // Pages shift when someone stars the repository in between.
            let known = Set(snapshot.events.map(\.id))
            snapshot.events += next.snapshot.events.filter { !known.contains($0.id) }
            cursor = next.nextCursor
            pages += 1
        }
        snapshot.hasOlderEvents = cursor != nil
        return snapshot
    }
}
