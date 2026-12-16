import AppKit
import Observation
import StargazersCore

enum AuthMethod: String {
    case none, githubCLI, personalToken
}

enum MenuBarDisplay: String, CaseIterable, Identifiable {
    case icon, growth, total
    var id: Self { self }
}

enum SortOrder: String, CaseIterable, Identifiable {
    case growth, stars, name
    var id: Self { self }
}

/// One line of the project list.
struct ProjectRow: Identifiable {
    let repository: Repository
    let growth: Growth
    var id: String { repository.id }
}

/// One line of the activity list.
struct ActivityEntry: Identifiable {
    enum Kind {
        case gained(StarEvent)
        case lost(Int)
    }

    let id: String
    let repository: Repository
    let date: Date
    let kind: Kind
}

@MainActor
@Observable
final class AppModel {
    private(set) var state: TrackerState
    private(set) var isRefreshing = false
    private(set) var lastError: String?
    private(set) var unavailableRepositories: [String] = []
    /// Version of a newer release, if there is one.
    private(set) var availableVersion: String?

    // MARK: Preferences

    private(set) var authMethod: AuthMethod { didSet { save(authMethod, "authMethod") } }
    var period: Period { didSet { save(period, "period") } }
    var sortOrder: SortOrder { didSet { save(sortOrder, "sortOrder") } }
    var menuBarDisplay: MenuBarDisplay { didSet { save(menuBarDisplay, "menuBarDisplay") } }
    var refreshMinutes: Int {
        didSet {
            defaults.set(refreshMinutes, forKey: "refreshMinutes")
            scheduleRefreshes()
        }
    }
    var filter: RepositoryFilter {
        didSet {
            for (key, path) in Self.filterKeys { defaults.set(filter[keyPath: path], forKey: key) }
            // Starless repositories are only fetched on demand.
            if filter.starless, !oldValue.starless { refreshNow() }
        }
    }
    var notificationsEnabled: Bool {
        didSet {
            defaults.set(notificationsEnabled, forKey: "notificationsEnabled")
            if notificationsEnabled { notifier.requestPermission() }
        }
    }
    var checksForUpdates: Bool {
        didSet {
            defaults.set(checksForUpdates, forKey: "checksForUpdates")
            if checksForUpdates {
                scheduleRefreshes()
            } else {
                updateTask?.cancel()
                lastUpdateCheck = nil
                availableVersion = nil
            }
        }
    }
    private(set) var customRepositories: [String] {
        didSet { defaults.set(customRepositories, forKey: "customRepositories") }
    }

    private static let filterKeys: [(String, WritableKeyPath<RepositoryFilter, Bool> & Sendable)] = [
        ("showSources", \.sources),
        ("showForks", \.forks),
        ("showPublic", \.publicRepositories),
        ("showPrivate", \.privateRepositories),
        ("showArchived", \.archived),
        ("showStarless", \.starless),
    ]

    private let defaults = UserDefaults.standard
    private let storage = HistoryStorage.standard
    private let notifier = Notifier()
    private var schedule: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    /// Last successful check; failed ones are repeated with the next refresh.
    private var lastUpdateCheck: Date?
    private var updateTask: Task<Void, Never>?
    private var wakeObserver: (any NSObjectProtocol)?

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            "refreshMinutes": 30, "notificationsEnabled": true, "checksForUpdates": true,
        ])
        authMethod = Self.load("authMethod", .none)
        period = Self.load("period", .week)
        sortOrder = Self.load("sortOrder", .growth)
        menuBarDisplay = Self.load("menuBarDisplay", .growth)
        refreshMinutes = max(5, defaults.integer(forKey: "refreshMinutes"))
        var filter = RepositoryFilter()
        for (key, path) in Self.filterKeys where defaults.object(forKey: key) != nil {
            filter[keyPath: path] = defaults.bool(forKey: key)
        }
        self.filter = filter
        notificationsEnabled = defaults.bool(forKey: "notificationsEnabled")
        checksForUpdates = defaults.bool(forKey: "checksForUpdates")
        customRepositories = defaults.stringArray(forKey: "customRepositories") ?? []
        state = TrackerState()
    }

    private static func load<T: RawRepresentable<String> & Sendable>(_ key: String, _ fallback: T) -> T {
        UserDefaults.standard.string(forKey: key).flatMap { T(rawValue: $0) } ?? fallback
    }

    private func save(_ value: some RawRepresentable<String>, _ key: String) {
        defaults.set(value.rawValue, forKey: key)
    }

    // MARK: Derived data

    var isConnected: Bool { authMethod != .none }

    private var visibleHistories: [RepositoryHistory] {
        state.histories.values.filter(filter.includes)
    }

    /// True when there is something to show that the filter hides.
    var isFilterHidingEverything: Bool {
        guard !filter.includesAllKinds else { return false }
        var unfiltered = filter
        unfiltered.selectAllKinds()
        return visibleHistories.isEmpty && state.histories.values.contains(where: unfiltered.includes)
    }

    func totalGrowth(now: Date) -> Growth {
        Growth(histories: visibleHistories, period: period, now: now)
    }

    /// `search` matches the repository name or its language.
    func projectRows(now: Date, search: String = "") -> [ProjectRow] {
        let rows = visibleHistories.filter { $0.repository.matches(search, account: state.accountLogin) }.map {
            ProjectRow(repository: $0.repository, growth: Growth(histories: [$0], period: period, now: now))
        }
        func byName(_ a: ProjectRow, _ b: ProjectRow) -> Bool {
            a.repository.name.localizedStandardCompare(b.repository.name) == .orderedAscending
        }
        return rows.sorted { a, b in
            if sortOrder == .growth, a.growth.net != b.growth.net { return a.growth.net > b.growth.net }
            if sortOrder != .name, a.growth.stars != b.growth.stars { return a.growth.stars > b.growth.stars }
            return byName(a, b)
        }
    }

    /// `search` matches the repository or the user who starred it.
    func activity(search: String = "", limit: Int = 200) -> [ActivityEntry] {
        var entries: [ActivityEntry] = []
        for history in visibleHistories {
            let repository = history.repository
            let isMatch = repository.matches(search, account: state.accountLogin)
            let events = history.events.lazy.filter { isMatch || $0.login.localizedStandardContains(search) }
            entries += events.prefix(limit).map {
                ActivityEntry(
                    id: "\(repository.id)+\($0.userID)+\($0.date.timeIntervalSince1970)",
                    repository: repository, date: $0.date, kind: .gained($0))
            }
            entries += (isMatch ? history.losses : []).map {
                ActivityEntry(
                    id: "\(repository.id)-\($0.date.timeIntervalSince1970)",
                    repository: repository, date: $0.date, kind: .lost($0.count))
            }
        }
        return Array(entries.sorted { $0.date > $1.date }.prefix(limit))
    }

    var menuBarText: String? {
        guard isConnected, state.lastRefresh != nil else { return nil }
        let growth = totalGrowth(now: .now)
        switch menuBarDisplay {
        case .icon: return nil
        case .growth: return growth.net == 0 ? nil : growth.net.signed
        case .total: return growth.stars.formatted()
        }
    }

    // MARK: Account

    /// Verifies that the GitHub CLI is logged in and uses its account.
    func connectWithCLI() async -> Bool {
        guard await GitHubCLI.token() != nil else { return false }
        TokenKeychain.delete()
        connect(.githubCLI)
        return true
    }

    func connect(token: String) -> Bool {
        guard TokenKeychain.write(token.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        connect(.personalToken)
        return true
    }

    private func connect(_ method: AuthMethod) {
        authMethod = method
        lastError = nil
        if notificationsEnabled { notifier.requestPermission() }
        refreshNow()
    }

    /// Forgets the credentials. The star history is kept for the next login.
    func disconnect() {
        refreshTask?.cancel()
        TokenKeychain.delete()
        authMethod = .none
        lastError = nil
    }

    // MARK: Custom repositories

    /// Accepts "owner/name" as well as a GitHub URL. Returns false for anything else.
    func addRepository(_ input: String) -> Bool {
        var name = input.trimmingCharacters(in: .whitespacesAndNewlines)
        if let range = name.range(of: "github.com/") { name = String(name[range.upperBound...]) }
        let parts = name.split(separator: "/").prefix(2).map(String.init)
        guard parts.count == 2,
            parts.allSatisfy({ $0.wholeMatch(of: /[A-Za-z0-9._-]+/) != nil })
        else { return false }
        name = parts.joined(separator: "/")
        if name.hasSuffix(".git") { name.removeLast(4) }
        guard !customRepositories.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else {
            return true
        }
        customRepositories.append(name)
        refreshNow()
        return true
    }

    func removeRepository(_ name: String) {
        customRepositories.removeAll { $0 == name }
        unavailableRepositories.removeAll { $0 == name }
        for (id, history) in state.histories where history.customName == name {
            // Own repositories stay listed and must keep their history.
            if history.repository.owner == state.accountLogin {
                state.histories[id]?.customName = nil
            } else {
                state.histories[id] = nil
            }
        }
        persist()
        // A refresh in flight would bring the repository back.
        if isRefreshing { refreshNow() }
    }

    // MARK: Refreshing

    func start() {
        state = storage.load()
        notifier.activate()
        scheduleRefreshes()
        // The schedule is suspended during sleep, so catch up right after waking.
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(10))  // Let the network come up.
                self?.scheduleRefreshes()
            }
        }
    }

    /// Asks GitHub for a newer release.
    func checkForUpdates() async throws {
        let version = try await UpdateChecker(repository: AppInfo.repository)
            .newerVersion(than: AppInfo.version)
        try Task.checkCancellation()
        lastUpdateCheck = .now
        availableVersion = version
    }

    private func checkForUpdatesIfDue() {
        guard checksForUpdates, lastUpdateCheck.map({ Date.now.timeIntervalSince($0) > 86_400 }) ?? true
        else { return }
        updateTask?.cancel()
        // Being offline is no reason to bother the user.
        updateTask = Task { try? await checkForUpdates() }
    }

    /// Restarts the refresh timer, refreshing immediately if the data is due.
    private func scheduleRefreshes() {
        schedule?.cancel()
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.checkForUpdatesIfDue()
                let interval = TimeInterval(self.refreshMinutes * 60)
                let age = self.state.lastRefresh.map { Date.now.timeIntervalSince($0) } ?? .infinity
                var delay = interval - age
                if delay <= 0 {
                    self.refreshNow()
                    delay = interval
                }
                try? await Task.sleep(for: .seconds(max(delay, 60)))
            }
        }
    }

    func refreshNow() {
        guard isConnected else { return }
        // Settings may have changed mid-flight, so run once more after the current refresh.
        let running = refreshTask
        running?.cancel()
        refreshTask = Task {
            await running?.value
            guard !Task.isCancelled else { return }
            await refresh()
        }
    }

    private func refresh() async {
        isRefreshing = true
        defer { isRefreshing = false }

        let token = authMethod == .githubCLI ? await GitHubCLI.token() : TokenKeychain.read()
        guard let token else {
            lastError = String(localized: "No valid GitHub login found. Please reconnect in Settings.")
            return
        }
        do {
            let result = try await Refresher(client: GitHubClient(token: token)).refresh(
                state,
                options: .init(includeStarless: filter.starless, customRepositories: customRepositories))
            guard !Task.isCancelled else { return }
            state = result.state
            unavailableRepositories = result.unavailable
            lastError = nil
            persist()
            if notificationsEnabled {
                let visible = Set(visibleHistories.map(\.repository.id))
                notifier.post(result.changes.filter { visible.contains($0.repository.id) })
            }
        } catch {
            guard !Task.isCancelled else { return }
            lastError = Self.describe(error)
        }
    }

    private func persist() {
        do {
            try storage.save(state)
        } catch {
            lastError = String(localized: "The star history could not be saved: \(error.localizedDescription)")
        }
    }

    private static func describe(_ error: any Error) -> String {
        switch error {
        case GitHubError.unauthorized:
            String(localized: "GitHub rejected the login. Please reconnect in Settings.")
        case GitHubError.rateLimited:
            String(localized: "GitHub rate limit reached. Trying again later.")
        case GitHubError.notFound(let name):
            String(localized: "Not found: \(name)")
        case GitHubError.server(let message):
            String(localized: "GitHub reported an error: \(message)")
        default:
            error.localizedDescription
        }
    }

    #if DEBUG
        func loadDemo(_ state: TrackerState) {
            self.state = state
            authMethod = .githubCLI
            period = .week
            sortOrder = .growth
            filter = RepositoryFilter()
        }
    #endif
}

extension Int {
    /// "+3", "−1" or "0" in the current locale.
    var signed: String { formatted(.number.sign(strategy: .always(includingZero: false))) }
}
