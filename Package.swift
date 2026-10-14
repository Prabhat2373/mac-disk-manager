// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "DiskSweep",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(
            name: "DiskManagerCore",
            targets: ["DiskManagerCore"]
        ),
        .executable(
            name: "disksweep-cli",
            targets: ["DiskManagerCLI"]
        ),
        .executable(
            name: "DiskSweepApp",
            targets: ["DiskManagerApp"]
        )
    ],
    dependencies: [],
    targets: [
        .target(
            name: "DiskManagerCore",
            dependencies: [],
            path: "Sources/DiskManagerCore"
        ),
        .executableTarget(
            name: "DiskManagerCLI",
            dependencies: ["DiskManagerCore"],
            path: "Sources/DiskManagerCLI"
        ),
        .executableTarget(
            name: "DiskManagerApp",
            dependencies: ["DiskManagerCore"],
            path: "Sources/DiskManagerApp"
        ),
        .testTarget(
            name: "DiskManagerCoreTests",
            dependencies: ["DiskManagerCore"],
            path: "Tests/DiskManagerCoreTests"
        )
    ]
)
