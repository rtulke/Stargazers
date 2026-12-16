import SwiftUI

@main
struct StargazersApp: App {
    @State private var model: AppModel

    init() {
        let model = AppModel()
        _model = State(initialValue: model)
        #if DEBUG
            if let path = ProcessInfo.processInfo.environment["STARGAZERS_SCREENSHOT"] {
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
            .accessibilityLabel("Stargazers")
        if let text = model.menuBarText {
            Text(text)
        }
    }
}
