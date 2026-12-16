import AppKit
import Observation
import StarWatcherCore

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
    var showStarless: Bool {
        didSet {
            defaults.set(showStarless, forKey: "showStarless")
            if showStarless { refreshNow() }
        }
    }
    var showForks: Bool { didSet { defaults.set(showForks, forKey: "showForks") } }
    var showArchived: Bool { didSet { defaults.set(showArchived, forKey: "showArchived") } }
    var notificationsEnabled: Bool {
        didSet {
            defaults.set(notificationsEnabled, forKey: "notificationsEnabled")
            if notificationsEnabled { notifier.requestPermission() }
        }
    }
    private(set) var customRepositories: [String] {
        didSet { defaults.set(customRepositories, forKey: "customRepositories") }
    }

    private let defaults = UserDefaults.standard
    private let storage = HistoryStorage.standard
    private let notifier = Notifier()
    private var schedule: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?
    private var wakeObserver: (any NSObjectProtocol)?

    init() {
        let defaults = UserDefaults.standard
        defaults.register(defaults: [
            "refreshMinutes": 30, "showForks": true, "showArchived": true, "notificationsEnabled": true,
        ])
        authMethod = Self.load("authMethod", .none)
        period = Self.load("period", .week)
        sortOrder = Self.load("sortOrder", .growth)
        menuBarDisplay = Self.load("menuBarDisplay", .growth)
        refreshMinutes = max(5, defaults.integer(forKey: "refreshMinutes"))
        showStarless = defaults.bool(forKey: "showStarless")
        showForks = defaults.bool(forKey: "showForks")
        showArchived = defaults.bool(forKey: "showArchived")
        notificationsEnabled = defaults.bool(forKey: "notificationsEnabled")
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
        state.histories.values.filter { history in
            if history.customName != nil { return true }
            let repository = history.repository
            return (showStarless || repository.stars > 0 || !history.losses.isEmpty)
                && (showForks || !repository.isFork)
                && (showArchived || !repository.isArchived)
        }
    }

    func totalGrowth(now: Date) -> Growth {
        Growth(histories: visibleHistories, period: period, now: now)
    }

    func projectRows(now: Date) -> [ProjectRow] {
        let rows = visibleHistories.map {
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

    func activity(limit: Int = 200) -> [ActivityEntry] {
        var entries: [ActivityEntry] = []
        for history in visibleHistories {
            let repository = history.repository
            entries += history.events.prefix(limit).map {
                ActivityEntry(
                    id: "\(repository.id)+\($0.userID)+\($0.date.timeIntervalSince1970)",
                    repository: repository, date: $0.date, kind: .gained($0))
            }
            entries += history.losses.map {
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
        state.histories = state.histories.filter { $0.value.customName != name }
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

    /// Restarts the refresh timer, refreshing immediately if the data is due.
    private func scheduleRefreshes() {
        schedule?.cancel()
        schedule = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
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
                options: .init(includeStarless: showStarless, customRepositories: customRepositories))
            guard !Task.isCancelled else { return }
            state = result.state
            unavailableRepositories = result.unavailable
            lastError = nil
            persist()
            if notificationsEnabled { notifier.post(result.changes) }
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
        }
    #endif
}

extension Int {
    /// "+3", "−1" or "0" in the current locale.
    var signed: String { formatted(.number.sign(strategy: .always(includingZero: false))) }
}
