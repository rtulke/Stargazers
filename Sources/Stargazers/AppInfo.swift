import Foundation

enum AppInfo {
    static let name = "Stargazers"
    static let author = "Robert Tulke"
    static let email = "rt@debian.sh"
    static let projectURL = URL(string: "https://github.com/rtulke/Stargazers")!
    static let repository = "rtulke/Stargazers"
    static let latestReleaseURL = projectURL.appending(path: "releases/latest")
    static let emailURL = URL(string: "mailto:rt@debian.sh")!
    static let createTokenURL = URL(
        string: "https://github.com/settings/tokens/new?description=Stargazers&scopes=")!

    static var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev"
    }
}
