// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Stargazers",
    defaultLocalization: "en",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.0")
    ],
    targets: [
        .target(name: "StargazersCore"),
        .executableTarget(
            name: "Stargazers",
            dependencies: ["StargazersCore", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [
                // The app bundle carries Sparkle.framework in Contents/Frameworks.
                .unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])
            ]
        ),
        .testTarget(
            name: "StargazersCoreTests",
            dependencies: ["StargazersCore"]
        ),
    ]
)
