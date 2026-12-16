import Foundation

public enum GitHubError: Error, Equatable {
    case unauthorized
    case rateLimited
    case notFound(String)
    case server(String)
}

/// Minimal GitHub GraphQL client for repositories and their stargazers.
public struct GitHubClient: Sendable {
    public typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)

    public struct RepositoryPage: Sendable {
        public let login: String
        public let snapshots: [FetchedRepository]
        public let nextCursor: String?
    }

    public struct FetchedRepository: Sendable {
        public var snapshot: RepositorySnapshot
        public var nextCursor: String?
    }

    private static let endpoint = URL(string: "https://api.github.com/graphql")!
    private static let repositoryFields = """
        id nameWithOwner url stargazerCount isFork isArchived isPrivate
        primaryLanguage { name color }
        """
    private static let stargazerFields = """
        pageInfo { hasNextPage endCursor }
        edges { starredAt node { id login avatarUrl(size: 64) } }
        """

    private let token: String
    private let transport: Transport

    public init(
        token: String,
        transport: @escaping Transport = { try await URLSession.shared.data(for: $0) }
    ) {
        self.token = token
        self.transport = transport
    }

    /// Repositories owned by the authenticated user, most starred first.
    public func ownedRepositories(after cursor: String?) async throws -> RepositoryPage {
        struct Response: Decodable {
            struct Viewer: Decodable {
                let login: String
                let repositories: Repositories
            }
            struct Repositories: Decodable {
                let pageInfo: PageInfo
                let nodes: [RepositoryNode?]
            }
            let viewer: Viewer
        }
        let query = """
            query($cursor: String) {
              viewer {
                login
                repositories(first: 100, after: $cursor, ownerAffiliations: OWNER,
                             orderBy: {field: STARGAZERS, direction: DESC}) {
                  pageInfo { hasNextPage endCursor }
                  nodes {
                    \(Self.repositoryFields)
                    stargazers(first: 30, orderBy: {field: STARRED_AT, direction: DESC}) {
                      \(Self.stargazerFields)
                    }
                  }
                }
              }
            }
            """
        let response: Response = try await send(query, ["cursor": cursor])
        let repositories = response.viewer.repositories
        return RepositoryPage(
            login: response.viewer.login,
            snapshots: repositories.nodes.compactMap { $0?.fetched },
            nextCursor: repositories.pageInfo.next
        )
    }

    public func repository(named nameWithOwner: String) async throws -> FetchedRepository {
        struct Response: Decodable { let repository: RepositoryNode? }
        let parts = nameWithOwner.split(separator: "/", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { throw GitHubError.notFound(nameWithOwner) }
        let query = """
            query($owner: String!, $name: String!) {
              repository(owner: $owner, name: $name) {
                \(Self.repositoryFields)
                stargazers(first: 100, orderBy: {field: STARRED_AT, direction: DESC}) {
                  \(Self.stargazerFields)
                }
              }
            }
            """
        let response: Response = try await send(
            query, ["owner": parts[0], "name": parts[1]], subject: nameWithOwner)
        guard let node = response.repository else { throw GitHubError.notFound(nameWithOwner) }
        return node.fetched
    }

    /// Looks a repository up by node id, or fetches its next page of stargazers.
    public func repository(id: String, after cursor: String? = nil) async throws -> FetchedRepository {
        struct Response: Decodable { let node: RepositoryNode? }
        let query = """
            query($id: ID!, $cursor: String) {
              node(id: $id) {
                ... on Repository {
                  \(Self.repositoryFields)
                  stargazers(first: 100, after: $cursor, orderBy: {field: STARRED_AT, direction: DESC}) {
                    \(Self.stargazerFields)
                  }
                }
              }
            }
            """
        let response: Response = try await send(query, ["id": id, "cursor": cursor], subject: id)
        guard let node = response.node else { throw GitHubError.notFound(id) }
        return node.fetched
    }

    private func send<T: Decodable>(
        _ query: String, _ variables: [String: String?], subject: String = ""
    ) async throws -> T {
        var request = URLRequest(url: Self.endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("GitHubStarWatcher", forHTTPHeaderField: "User-Agent")
        request.httpBody = try JSONEncoder().encode(RequestBody(query: query, variables: variables))

        let (data, response) = try await transport(request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 401: throw GitHubError.unauthorized
        case 403, 429: throw GitHubError.rateLimited
        case let status: throw GitHubError.server("HTTP \(status)")
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        // Check errors first: `data` can be null or partial when they are present.
        if let failure = try decoder.decode(Envelope<Ignored>.self, from: data).errors?.first {
            switch failure.type {
            case "NOT_FOUND": throw GitHubError.notFound(subject)
            case "RATE_LIMITED", "RATE_LIMIT": throw GitHubError.rateLimited
            default: throw GitHubError.server(failure.message)
            }
        }
        guard let value = try decoder.decode(Envelope<T>.self, from: data).data else {
            throw GitHubError.server("Empty response")
        }
        return value
    }
}

private struct RequestBody: Encodable {
    let query: String
    let variables: [String: String?]
}

private struct Envelope<Value: Decodable>: Decodable {
    let data: Value?
    let errors: [ResponseFailure]?
}

private struct ResponseFailure: Decodable {
    let type: String?
    let message: String
}

private struct Ignored: Decodable {
    init(from decoder: any Decoder) throws {}
}

private struct PageInfo: Decodable {
    let hasNextPage: Bool
    let endCursor: String?
    var next: String? { hasNextPage ? endCursor : nil }
}

private struct RepositoryNode: Decodable {
    struct Language: Decodable {
        let name: String
        let color: String?
    }
    struct Stargazers: Decodable {
        let pageInfo: PageInfo
        let edges: [Edge]
    }
    struct Edge: Decodable {
        let starredAt: Date
        let node: User
    }
    struct User: Decodable {
        let id: String
        let login: String
        let avatarUrl: URL?
    }

    let id: String
    let nameWithOwner: String
    let url: URL
    let stargazerCount: Int
    let isFork: Bool
    let isArchived: Bool
    let isPrivate: Bool
    let primaryLanguage: Language?
    let stargazers: Stargazers

    var fetched: GitHubClient.FetchedRepository {
        let repository = Repository(
            id: id, nameWithOwner: nameWithOwner, url: url, stars: stargazerCount,
            isFork: isFork, isArchived: isArchived, isPrivate: isPrivate,
            languageName: primaryLanguage?.name, languageColor: primaryLanguage?.color)
        let events = stargazers.edges.map {
            StarEvent(
                userID: $0.node.id, login: $0.node.login,
                avatarURL: $0.node.avatarUrl, date: $0.starredAt)
        }
        return .init(
            snapshot: RepositorySnapshot(
                repository: repository, events: events,
                hasOlderEvents: stargazers.pageInfo.hasNextPage),
            nextCursor: stargazers.pageInfo.next)
    }
}
