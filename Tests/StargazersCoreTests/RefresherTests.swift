import Foundation
import Testing

@testable import StargazersCore

private func repositoryJSON(_ id: String, _ name: String, stars: Int, starredAt: [String] = [], cursor: String? = nil) -> String {
    let edges = starredAt.enumerated().map {
        #"{"starredAt":"\#($1)","node":{"id":"\#(id)-\#($1)","login":"user\#($0)","avatarUrl":null}}"#
    }.joined(separator: ",")
    return """
        {"id":"\(id)","nameWithOwner":"\(name)","url":"https://github.com/\(name)","stargazerCount":\(stars),
        "isFork":false,"isArchived":false,"isPrivate":false,"primaryLanguage":null,
        "stargazers":{"pageInfo":{"hasNextPage":\(cursor != nil),"endCursor":\(cursor.map { "\"\($0)\"" } ?? "null")},"edges":[\(edges)]}}
        """
}

private func listing(_ repositories: [String], more: Bool = false) -> String {
    """
    {"data":{"viewer":{"login":"me","repositories":{"pageInfo":{"hasNextPage":\(more),"endCursor":"next"},
    "nodes":[\(repositories.joined(separator: ","))]}}}}
    """
}

private func client(status: Int = 200, _ respond: @escaping @Sendable (String) -> String) -> GitHubClient {
    GitHubClient(token: "t") { request in
        let body = String(decoding: request.httpBody ?? Data(), as: UTF8.self)
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        return (Data(respond(body).utf8), response)
    }
}

@Suite struct RefresherTests {
    let date = ISO8601DateFormatter().date(from: "2026-12-16T12:00:00Z")!

    @Test func firstRefreshIsABaselineAndFirstStarsAreReportedLater() async throws {
        let first = client { _ in listing([repositoryJSON("A", "me/a", stars: 1, starredAt: ["2026-12-16T10:00:00Z"])]) }
        let baseline = try await Refresher(client: first).refresh(.init(), options: .init(), now: date)
        #expect(baseline.changes.isEmpty)
        #expect(baseline.state.accountLogin == "me")

        let second = client { _ in
            listing([
                repositoryJSON("A", "me/a", stars: 1, starredAt: ["2026-12-16T10:00:00Z"]),
                repositoryJSON("B", "me/b", stars: 1, starredAt: ["2026-12-16T12:30:00Z"]),
            ])
        }
        let next = try await Refresher(client: second)
            .refresh(baseline.state, options: .init(), now: date.addingTimeInterval(3_600))
        #expect(next.changes.map(\.repository.id) == ["B"])
    }

    @Test func followsStargazerPagesUntilThePeriodIsCovered() async throws {
        let client = client { body in
            body.contains("node(id") 
                ? #"{"data":{"node":\#(repositoryJSON("A", "me/a", stars: 3, starredAt: ["2026-12-10T10:00:00Z", "2025-12-10T10:00:00Z"], cursor: "p3"))}}"#
                : listing([repositoryJSON("A", "me/a", stars: 3, starredAt: ["2026-12-16T10:00:00Z"], cursor: "p2")])
        }
        let result = try await Refresher(client: client).refresh(.init(), options: .init(), now: date)
        let history = try #require(result.state.histories["A"])
        #expect(history.events.count == 3)
        #expect(!Growth(histories: [history], period: .year, now: date).isPartial)
    }

    @Test func existingArchiveIsCompletedForTheYear() async throws {
        let recent = "2026-12-16T10:00:00Z"
        let client = client { body in
            body.contains("node(id")
                ? #"{"data":{"node":\#(repositoryJSON("A", "me/a", stars: 3, starredAt: [recent, "2026-03-01T10:00:00Z", "2025-01-01T10:00:00Z"]))}}"#
                : listing([repositoryJSON("A", "me/a", stars: 3, starredAt: [recent], cursor: "p2")])
        }
        let short = RepositorySnapshot(
            repository: Repository(id: "A", nameWithOwner: "me/a", url: URL(string: "https://github.com/me/a")!, stars: 3),
            events: [StarEvent(userID: "A-\(recent)", login: "user0", date: ISO8601DateFormatter().date(from: recent)!)],
            hasOlderEvents: true)
        let previous = TrackerState(
            accountLogin: "me", lastRefresh: date, histories: ["A": RepositoryHistory(snapshot: short, now: date)])
        let result = try await Refresher(client: client).refresh(previous, options: .init(), now: date)
        #expect(result.changes.isEmpty)
        let growth = Growth(histories: result.state.histories.values, period: .year, now: date)
        #expect(growth.gained == 2 && growth.lost == 0 && !growth.isPartial)
    }

    @Test func repositoryDroppingToZeroBehindTheListingIsALoss() async throws {
        let first = client { _ in listing([repositoryJSON("A", "me/a", stars: 1, starredAt: ["2026-12-16T10:00:00Z"])]) }
        let baseline = try await Refresher(client: first).refresh(.init(), options: .init(), now: date)
        let second = client { body in
            body.contains("node(id")
                ? #"{"data":{"node":\#(repositoryJSON("A", "me/a", stars: 0))}}"#
                : listing([repositoryJSON("Z", "me/z", stars: 0)], more: true)
        }
        let next = try await Refresher(client: second).refresh(baseline.state, options: .init(), now: date)
        #expect(next.changes.map(\.lost) == [1])
    }

    @Test func missingCustomRepositoryDoesNotFailTheRefresh() async throws {
        let client = client { body in
            body.contains("repository(owner")
                ? #"{"data":{"repository":null},"errors":[{"type":"NOT_FOUND","message":"nope"}]}"#
                : listing([])
        }
        let result = try await Refresher(client: client)
            .refresh(.init(), options: .init(customRepositories: ["x/y"]), now: date)
        #expect(result.unavailable == ["x/y"])
    }

    @Test func ownRepositoryAddedByHandIsExemptFromTheFilter() async throws {
        let client = client { body in
            let repository = repositoryJSON("A", "me/a", stars: 1, starredAt: ["2026-12-16T10:00:00Z"])
            return body.contains("repository(owner")
                ? #"{"data":{"repository":\#(repository)}}"# : listing([repository])
        }
        let refresher = Refresher(client: client)
        let added = try await refresher
            .refresh(.init(), options: .init(customRepositories: ["me/a"]), now: date)
        var filter = RepositoryFilter()
        filter.sources = false
        #expect(filter.includes(try #require(added.state.histories["A"])))

        let removed = try await refresher.refresh(added.state, options: .init(), now: date)
        #expect(!filter.includes(try #require(removed.state.histories["A"])))
    }

    @Test func mapsUnauthorized() async {
        let client = client(status: 401) { _ in "{}" }
        await #expect(throws: GitHubError.unauthorized) {
            try await client.ownedRepositories(after: nil)
        }
    }

    @Test func storageRoundTripAndCorruptFile() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appending(path: "history.json")
        let storage = HistoryStorage(fileURL: file)
        try storage.save(TrackerState(accountLogin: "me", lastRefresh: date))
        #expect(storage.load().accountLogin == "me")
        try Data("garbage".utf8).write(to: file)
        #expect(storage.load().accountLogin == nil)
        #expect(FileManager.default.fileExists(atPath: file.path + ".corrupt"))
    }
}
