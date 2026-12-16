import Foundation

/// Repository metadata as last reported by GitHub.
public struct Repository: Codable, Identifiable, Hashable, Sendable {
    /// GraphQL node id; stays stable when a repository is renamed.
    public let id: String
    public var nameWithOwner: String
    public var url: URL
    public var stars: Int
    public var isFork: Bool
    public var isArchived: Bool
    public var isPrivate: Bool
    public var languageName: String?
    public var languageColor: String?

    public init(
        id: String, nameWithOwner: String, url: URL, stars: Int,
        isFork: Bool = false, isArchived: Bool = false, isPrivate: Bool = false,
        languageName: String? = nil, languageColor: String? = nil
    ) {
        self.id = id
        self.nameWithOwner = nameWithOwner
        self.url = url
        self.stars = stars
        self.isFork = isFork
        self.isArchived = isArchived
        self.isPrivate = isPrivate
        self.languageName = languageName
        self.languageColor = languageColor
    }

    public var owner: String { String(nameWithOwner.prefix { $0 != "/" }) }
    public var name: String { String(nameWithOwner.drop { $0 != "/" }.dropFirst()) }
    public var stargazersURL: URL { url.appending(path: "stargazers") }

    /// The name as listed for `account`: the owner is only spelled out for repositories of others.
    public func displayName(for account: String?) -> String {
        owner == account ? name : nameWithOwner
    }

    /// Matches the displayed name or the language, so the account's own login finds nothing.
    public func matches(_ search: String, account: String?) -> Bool {
        search.isEmpty || displayName(for: account).localizedStandardContains(search)
            || languageName?.localizedStandardContains(search) == true
    }
}

/// A single user starring a repository.
public struct StarEvent: Codable, Sendable, Identifiable {
    public struct ID: Hashable, Sendable {
        let userID: String
        let date: Date
    }

    public let userID: String
    public let login: String
    public let avatarURL: URL?
    public let date: Date

    /// The login is left out on purpose: users can rename themselves.
    public var id: ID { ID(userID: userID, date: date) }

    public init(userID: String, login: String, avatarURL: URL? = nil, date: Date) {
        self.userID = userID
        self.login = login
        self.avatarURL = avatarURL
        self.date = date
    }
}

/// Stars that disappeared between two refreshes. GitHub does not report who removed them.
public struct StarLoss: Codable, Hashable, Sendable {
    public var count: Int
    public let date: Date

    public init(count: Int, date: Date) {
        self.count = count
        self.date = date
    }
}

/// Result of one fetch: current metadata plus the most recent stars, newest first.
public struct RepositorySnapshot: Sendable {
    public var repository: Repository
    public var events: [StarEvent]
    /// True when older stars exist that were not fetched.
    public var hasOlderEvents: Bool

    public init(repository: Repository, events: [StarEvent], hasOlderEvents: Bool) {
        self.repository = repository
        self.events = events
        self.hasOlderEvents = hasOlderEvents
    }
}

/// What changed for one repository between two refreshes.
public struct RepositoryChange: Sendable {
    public let repository: Repository
    public let gained: [StarEvent]
    public let lost: Int

    public init(repository: Repository, gained: [StarEvent], lost: Int) {
        self.repository = repository
        self.gained = gained
        self.lost = lost
    }
}

/// Everything that is persisted between launches.
public struct TrackerState: Codable, Sendable {
    public var accountLogin: String?
    public var lastRefresh: Date?
    public var histories: [String: RepositoryHistory]

    public init(
        accountLogin: String? = nil, lastRefresh: Date? = nil,
        histories: [String: RepositoryHistory] = [:]
    ) {
        self.accountLogin = accountLogin
        self.lastRefresh = lastRefresh
        self.histories = histories
    }
}
