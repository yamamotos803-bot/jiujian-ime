// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "T9Core",
    platforms: [.iOS(.v15), .macOS(.v12)],
    products: [
        .library(name: "T9Core", targets: ["T9Core"]),
    ],
    targets: [
        .target(
            name: "T9Core",
            resources: [.copy("Resources/dict.txt")]
        ),
        .testTarget(
            name: "T9CoreTests",
            dependencies: ["T9Core"]
        ),
    ]
)
