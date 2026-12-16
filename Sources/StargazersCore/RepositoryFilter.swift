import Foundation

/// Decides which of the account's own repositories are listed and counted.
public struct RepositoryFilter: Equatable, Sendable {
    /// Repositories that are not forks.
    public var sources = true
    public var forks = true
    public var publicRepositories = true
    public var privateRepositories = true
    public var archived = true
    public var starless = false

    public init() {}

    /// True when no kind of repository is excluded. Starless ones never affect the figures.
    public var includesAllKinds: Bool {
        sources && forks && publicRepositories && privateRepositories && archived
    }

    public var includesOnlySources: Bool {
        var expected = self
        expected.selectOnlySources()
        return self == expected
    }

    public mutating func selectAllKinds() {
        sources = true
        forks = true
        publicRepositories = true
        privateRepositories = true
        archived = true
    }

    public mutating func selectOnlySources() {
        selectAllKinds()
        forks = false
    }

    public func includes(_ history: RepositoryHistory) -> Bool {
        // Added by hand, so the filter for own repositories does not apply.
        if history.customName != nil { return true }
        let repository = history.repository
        return (repository.isFork ? forks : sources)
            && (repository.isPrivate ? privateRepositories : publicRepositories)
            && (archived || !repository.isArchived)
            && (starless || repository.stars > 0 || !history.losses.isEmpty)
    }
}
