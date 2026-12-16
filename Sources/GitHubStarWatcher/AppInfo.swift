import Foundation

enum AppInfo {
    static let name = "GitHub Star Watcher"
    static let author = "Robert Tulke"
    static let email = "rt@debian.sh"
    static let projectURL = URL(string: "https://github.com/rtulke/GithubStarWatcher")!
    static let emailURL = URL(string: "mailto:rt@debian.sh")!
    static let createTokenURL = URL(
        string: "https://github.com/settings/tokens/new?description=GitHub%20Star%20Watcher&scopes=")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
