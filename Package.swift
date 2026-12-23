// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "Codru",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CodruCore"),
        .executableTarget(name: "Codru", dependencies: ["CodruCore"]),
        .testTarget(name: "CodruCoreTests", dependencies: ["CodruCore"]),
    ],
    swiftLanguageModes: [.v5]
)
