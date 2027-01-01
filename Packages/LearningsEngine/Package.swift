// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LearningsEngine",
    platforms: [.macOS(.v27)],
    products: [.library(name: "LearningsEngine", targets: ["LearningsEngine"])],
    dependencies: [.package(path: "../LearningsCore")],
    targets: [
        .target(name: "LearningsEngine", dependencies: ["LearningsCore", .product(name: "SampleTopic", package: "LearningsCore")], resources: [.copy("Resources/Prompts"), .copy("Resources/Schemas")]),
        // For trying a step from the terminal: swift run learn syllabus Docker
        .executableTarget(name: "learn", dependencies: ["LearningsEngine", "LearningsCore"]),
        .testTarget(
            name: "LearningsEngineTests",
            dependencies: ["LearningsEngine", "LearningsCore", .product(name: "SampleTopic", package: "LearningsCore")],
            resources: [.copy("Fixtures")]),
    ]
)
