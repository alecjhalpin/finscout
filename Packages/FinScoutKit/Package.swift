// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FinScoutKit",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "FinScoutCore", targets: ["FinScoutCore"]),
        // Synthetic data for tests, previews and the DEBUG-only demo mode. Release builds must not link behaviour to it.
        .library(name: "FinScoutFixtures", targets: ["FinScoutFixtures"]),
        .executable(name: "packcheck", targets: ["packcheck"]),
    ],
    targets: [
        .target(name: "FinScoutCore"),
        .target(name: "FinScoutFixtures", dependencies: ["FinScoutCore"], resources: [.process("Resources")]),
        .executableTarget(name: "packcheck", dependencies: ["FinScoutCore"]),
        .testTarget(name: "FinScoutCoreTests", dependencies: ["FinScoutCore", "FinScoutFixtures"]),
    ],
    swiftLanguageModes: [.v6]
)
