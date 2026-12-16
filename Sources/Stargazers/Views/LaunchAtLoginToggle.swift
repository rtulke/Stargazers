import ServiceManagement
import SwiftUI

/// Registers the app as a login item. The state lives in the system, not in the preferences.
struct LaunchAtLoginToggle: View {
    @State private var isEnabled = false
    @State private var message: String?

    var body: some View {
        Toggle("Launch at login", isOn: Binding(get: { isEnabled }, set: { setEnabled($0) }))
            .onAppear { isEnabled = SMAppService.mainApp.status == .enabled }
        if let message {
            Text(message)
                .font(.caption)
                .foregroundStyle(.red)
        }
    }

    private func setEnabled(_ enabled: Bool) {
        let service = SMAppService.mainApp
        message = nil
        do {
            if enabled { try service.register() } else { try service.unregister() }
        } catch {
            message = error.localizedDescription
        }
        if enabled, service.status == .requiresApproval {
            message = String(localized: "Please allow Stargazers under Login Items in System Settings.")
            SMAppService.openSystemSettingsLoginItems()
        }
        isEnabled = service.status == .enabled
    }
}
