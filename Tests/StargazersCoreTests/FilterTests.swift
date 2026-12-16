import Foundation
import Testing

@testable import StargazersCore

@Suite struct FilterTests {
    private func history(
        fork: Bool = false, isPrivate: Bool = false, archived: Bool = false, stars: Int = 1, custom: String? = nil
    ) -> RepositoryHistory {
        RepositoryHistory(
            repository: Repository(
                id: "R", nameWithOwner: "me/r", url: URL(string: "https://github.com/me/r")!, stars: stars,
                isFork: fork, isArchived: archived, isPrivate: isPrivate),
            customName: custom)
    }

    @Test func defaultShowsEverythingWithStars() {
        let filter = RepositoryFilter()
        #expect(filter.includesAllKinds && !filter.includesOnlySources)
        #expect(filter.includes(history(fork: true, isPrivate: true, archived: true)))
        #expect(!filter.includes(history(stars: 0)))
    }

    @Test func onlySources() {
        var filter = RepositoryFilter()
        filter.privateRepositories = false
        filter.selectOnlySources()
        #expect(filter.includesOnlySources && !filter.includesAllKinds)
        #expect(filter.includes(history()))
        #expect(filter.includes(history(isPrivate: true)))
        #expect(!filter.includes(history(fork: true)))
    }

    @Test func kindAndVisibilityMustBothMatch() {
        var filter = RepositoryFilter()
        filter.privateRepositories = false
        #expect(!filter.includes(history(isPrivate: true)))
        #expect(!filter.includes(history(fork: true, isPrivate: true)))
        #expect(filter.includes(history(fork: true)))
        filter.archived = false
        #expect(!filter.includes(history(archived: true)))
    }

    @Test func everythingOffKeepsOnlyCustomRepositories() {
        var filter = RepositoryFilter()
        filter.sources = false
        filter.forks = false
        #expect(!filter.includes(history()))
        #expect(!filter.includes(history(fork: true)))
        #expect(filter.includes(history(custom: "me/r")))
    }
}
