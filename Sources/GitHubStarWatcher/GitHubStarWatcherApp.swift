import SwiftUI

@main
struct GitHubStarWatcherApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        #if DEBUG
            if let path = ProcessInfo.processInfo.environment["GSW_SCREENSHOT"] {
                DemoData.renderScreenshots(to: URL(filePath: path), model: model)
                return
            }
        #endif
        model.start()
    }

    var body: some Scene {
        MenuBarExtra {
            PanelView()
                .environment(model)
        } label: {
            MenuBarLabel(model: model)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
        }
    }
}

private struct MenuBarLabel: View {
    let model: AppModel

    var body: some View {
        Image(systemName: model.lastError == nil ? "star.fill" : "star.slash")
            .accessibilityLabel("GitHub Star Watcher")
        if let text = model.menuBarText {
            Text(text)
        }
    }
}
