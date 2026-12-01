// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Metrics",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "Metrics",
            path: "Sources/Metrics",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
