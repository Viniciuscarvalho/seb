// swift-tools-version: 6.3

import PackageDescription

let package = Package(
    name: "seb",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "seb", targets: ["seb"]),
        .library(name: "SebCore", targets: ["SebCore"])
    ],
    targets: [
        .target(
            name: "SebCore",
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .executableTarget(
            name: "seb",
            dependencies: ["SebCore"],
            swiftSettings: [
                .enableExperimentalFeature("StrictConcurrency")
            ]
        ),
        .testTarget(
            name: "SebCoreTests",
            dependencies: ["SebCore"]
        )
    ],
    swiftLanguageModes: [.v6]
)
