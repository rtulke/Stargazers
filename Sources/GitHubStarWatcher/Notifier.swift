import AppKit
import StarWatcherCore
import UserNotifications

/// Posts star changes to Notification Center.
@MainActor
final class Notifier: NSObject, UNUserNotificationCenterDelegate {
    /// `nil` when running outside an app bundle, where notifications are unavailable.
    private var center: UNUserNotificationCenter? {
        Bundle.main.bundleIdentifier == nil ? nil : .current()
    }

    func activate() {
        center?.delegate = self
    }

    func requestPermission() {
        guard let center else { return }
        Task { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
    }

    func post(_ changes: [RepositoryChange]) {
        guard !changes.isEmpty else { return }
        if changes.count > 3 {
            let gained = changes.reduce(0) { $0 + $1.gained.count }
            let lost = changes.reduce(0) { $0 + $1.lost }
            send(
                id: "summary",
                title: String(localized: "Changes in \(changes.count) projects"),
                body: summary(gained: gained, lost: lost), url: nil)
            return
        }
        for change in changes {
            var body = summary(gained: change.gained.count, lost: change.lost)
            if !change.gained.isEmpty {
                body += "\n" + change.gained.prefix(3).map(\.login).joined(separator: ", ")
                if change.gained.count > 3 { body += " …" }
            }
            send(
                id: change.repository.id, title: change.repository.nameWithOwner,
                body: body, url: change.repository.stargazersURL)
        }
    }

    private func summary(gained: Int, lost: Int) -> String {
        [
            gained > 0 ? "★ \(gained.signed)" : nil,
            lost > 0 ? "☆ \((-lost).signed)" : nil,
        ].compactMap(\.self).joined(separator: "   ")
    }

    private func send(id: String, title: String, body: String, url: URL?) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        if let url { content.userInfo = ["url": url.absoluteString] }
        center?.add(UNNotificationRequest(identifier: id, content: content, trigger: nil))
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let string = response.notification.request.content.userInfo["url"] as? String,
            let url = URL(string: string)
        else { return }
        _ = await MainActor.run { NSWorkspace.shared.open(url) }
    }
}
