#if DEBUG
    import AppKit
    import StargazersCore
    import SwiftUI

    /// Fictional data for README screenshots.
    @MainActor
    enum DemoData {
        static func state(now: Date) -> TrackerState {
            let projects: [(name: String, stars: Int, language: String, color: String, monthly: Int)] = [
                ("aurora", 2_418, "Swift", "#F05138", 64),
                ("tinyproxy-ng", 987, "Go", "#00ADD8", 31),
                ("dotfiles", 412, "Shell", "#89e051", 12),
                ("pixelgrid", 356, "TypeScript", "#3178c6", 18),
                ("logsieve", 203, "Rust", "#dea584", 9),
                ("netprobe", 148, "Python", "#3572A5", 5),
                ("ansible-base", 77, "Jinja", "#a52a22", 2),
                ("keymap-tools", 41, "C", "#555555", 1),
                ("old-weather", 18, "Ruby", "#701516", 0),
            ]
            let users = ["ada", "linus", "grace", "dennis", "margaret", "ken", "barbara", "alan"]
            // Deterministic pseudo random numbers keep screenshots reproducible.
            var seed: UInt64 = 42
            func random() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 33) / Double(1 << 31)
            }
            var histories: [String: RepositoryHistory] = [:]
            for project in projects {
                let events = (0..<project.monthly).map { index in
                    StarEvent(
                        userID: "\(project.name)\(index)",
                        login: "demo-\(users[Int(random() * 8) % 8])",
                        date: now.addingTimeInterval(-pow(random(), 1.4) * 30 * 86_400))
                }
                histories[project.name] = RepositoryHistory(
                    repository: Repository(
                        id: project.name, nameWithOwner: "demo/\(project.name)",
                        url: URL(string: "https://github.com/demo/\(project.name)")!,
                        stars: project.stars, languageName: project.language,
                        languageColor: project.color),
                    events: events,
                    losses: project.name == "netprobe"
                        ? [StarLoss(count: 2, date: now.addingTimeInterval(-90_000))] : [])
            }
            return TrackerState(accountLogin: "demo", lastRefresh: now, histories: histories)
        }

        /// Renders the panel into PNG files without needing screen recording permission.
        static func renderScreenshots(to directory: URL, model: AppModel) {
            Task {
                let now = Date.now
                let keys = [
                    "authMethod", "period", "sortOrder", "showSources", "showForks", "showPublic",
                    "showPrivate", "showArchived", "showStarless",
                ]
                let saved = keys.map { UserDefaults.standard.object(forKey: $0) }
                model.loadDemo(state(now: now))
                let shots: [(String, NSAppearance.Name, AnyView)] = [
                    ("projects-dark", .darkAqua, AnyView(PanelView(tab: .projects, fixedDate: now))),
                    ("projects-light", .aqua, AnyView(PanelView(tab: .projects, fixedDate: now))),
                    ("activity-dark", .darkAqua, AnyView(PanelView(tab: .activity, fixedDate: now))),
                    ("settings", .aqua, AnyView(SettingsView())),
                    ("connect", .aqua, AnyView(ConnectView().frame(width: 380, height: 540))),
                ]
                for (name, appearance, view) in shots {
                    await render(view.environment(model), appearance, to: directory.appending(path: "\(name).png"))
                }
                for (key, value) in zip(keys, saved) { UserDefaults.standard.set(value, forKey: key) }
                NSApp.terminate(nil)
            }
        }

        private static func render(_ view: some View, _ appearance: NSAppearance.Name, to url: URL) async {
            let window = NSWindow(contentViewController: NSHostingController(rootView: view
                .background(Color(nsColor: .windowBackgroundColor))))
            window.styleMask = [.borderless]
            window.appearance = NSAppearance(named: appearance)
            window.orderFrontRegardless()
            try? await Task.sleep(for: .seconds(1.5))
            guard let content = window.contentView,
                let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds)
            else { return }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
            window.orderOut(nil)
        }
    }
#endif
