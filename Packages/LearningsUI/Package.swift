// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "LearningsUI",
    platforms: [.macOS(.v27), .iOS("26.5")],
    products: [
        .library(name: "LearningsUI", targets: ["LearningsUI"]),
    ],
    dependencies: [
        .package(path: "../LearningsCore"),
    ],
    targets: [
        .target(name: "LearningsUI", dependencies: ["LearningsCore"]),
        .testTarget(name: "LearningsUITests", dependencies: [
            "LearningsUI", .product(name: "SampleTopic", package: "LearningsCore"),
        ]),
    ]
)
