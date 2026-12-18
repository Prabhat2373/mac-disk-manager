// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OtenceArc",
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
            name: "OtenceArc",
            targets: ["OtenceArc"]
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
            name: "OtenceArc",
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
