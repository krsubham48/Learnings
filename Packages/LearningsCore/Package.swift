// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LearningsCore",
    platforms: [.macOS(.v27), .iOS("26.5")],
    products: [
        .library(name: "LearningsCore", targets: ["LearningsCore"]),
        .library(name: "SampleTopic", targets: ["SampleTopic"]),
    ],
    targets: [
        .target(name: "LearningsCore"),
        .target(name: "SampleTopic", resources: [.copy("Resources/sample")]),
        .testTarget(name: "LearningsCoreTests", dependencies: ["LearningsCore", "SampleTopic"]),
    ]
)
