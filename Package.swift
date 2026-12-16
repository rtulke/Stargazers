// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GitHubStarWatcher",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StarWatcherCore"),
        .executableTarget(
            name: "GitHubStarWatcher",
            dependencies: ["StarWatcherCore"]
        ),
        .testTarget(
            name: "StarWatcherCoreTests",
            dependencies: ["StarWatcherCore"]
        ),
    ]
)
