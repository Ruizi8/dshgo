// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "DSHGoCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "DSHGoCore", targets: ["DSHGoCore"])
    ],
    targets: [
        .target(
            name: "DSHGoCore",
            path: "Sources/DSHGoCore"
        ),
        .testTarget(
            name: "DSHGoCoreTests",
            dependencies: ["DSHGoCore"],
            path: "Tests/DSHGoCoreTests"
        )
    ]
)
