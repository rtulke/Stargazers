// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stargazers",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "StargazersCore"),
        .executableTarget(
            name: "Stargazers",
            dependencies: ["StargazersCore"]
        ),
        .testTarget(
            name: "StargazersCoreTests",
            dependencies: ["StargazersCore"]
        ),
    ]
)
