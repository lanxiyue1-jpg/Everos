// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "EverOSMemoryStudio",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .library(name: "EverOSMemoryCore", targets: ["EverOSMemoryCore"]),
        .executable(name: "EverOSMemoryStudio", targets: ["EverOSMemoryStudio"])
    ],
    targets: [
        .target(name: "EverOSMemoryCore"),
        .executableTarget(
            name: "EverOSMemoryStudio",
            dependencies: ["EverOSMemoryCore"]
        ),
        .testTarget(
            name: "EverOSMemoryCoreTests",
            dependencies: ["EverOSMemoryCore"]
        )
    ]
)
