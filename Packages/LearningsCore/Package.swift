// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LearningsCore",
    platforms: [.macOS(.v27), .iOS("26.5")],
    products: [
        .library(name: "LearningsCore", targets: ["LearningsCore"]),
    ],
    targets: [
        .target(name: "LearningsCore"),
        .testTarget(name: "LearningsCoreTests", dependencies: ["LearningsCore"]),
    ]
)
