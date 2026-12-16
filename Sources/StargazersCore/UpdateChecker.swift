import Foundation

/// Looks up the latest published release of the app.
public struct UpdateChecker: Sendable {
    private let endpoint: URL
    private let transport: GitHubClient.Transport

    public init(
        repository: String,
        transport: @escaping GitHubClient.Transport = { try await URLSession.shared.data(for: $0) }
    ) {
        endpoint = URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
        self.transport = transport
    }

    /// Returns the version of the latest release if it is newer than `current`.
    public func newerVersion(than current: String) async throws -> String? {
        struct Release: Decodable {
            let tag_name: String
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 20)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Stargazers", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await transport(request)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200: break
        case 404: return nil  // Nothing released yet.
        case 403, 429: throw GitHubError.rateLimited
        case let status: throw GitHubError.server("HTTP \(status)")
        }
        let tag = try JSONDecoder().decode(Release.self, from: data).tag_name
        let version = tag.hasPrefix("v") ? String(tag.dropFirst()) : tag
        return Self.isVersion(version, newerThan: current) ? version : nil
    }

    /// Compares dotted version numbers; anything else is never considered newer.
    static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        func numbers(_ version: String) -> [Int]? {
            let parts = version.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
            return parts.contains(nil) ? nil : parts.compactMap(\.self)
        }
        guard var new = numbers(candidate), var old = numbers(current) else { return false }
        let count = max(new.count, old.count)
        new += Array(repeating: 0, count: count - new.count)
        old += Array(repeating: 0, count: count - old.count)
        return old.lexicographicallyPrecedes(new)
    }
}
