// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LearningsEngine",
    platforms: [.macOS(.v27)],
    products: [.library(name: "LearningsEngine", targets: ["LearningsEngine"])],
    dependencies: [.package(path: "../LearningsCore")],
    targets: [
        .target(name: "LearningsEngine", dependencies: ["LearningsCore"], resources: [.copy("Resources/Prompts"), .copy("Resources/Schemas")]),
        .testTarget(
            name: "LearningsEngineTests",
            dependencies: ["LearningsEngine", "LearningsCore", .product(name: "SampleTopic", package: "LearningsCore")],
            resources: [.copy("Fixtures")]),
    ]
)
