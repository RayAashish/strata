// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Strata",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "StrataCore",
            targets: ["StrataCore"]
        ),
        .executable(
            name: "Strata",
            targets: ["StrataApp"]
        )
    ],
    targets: [
        .target(
            name: "StrataCore",
            path: "Sources/StrataCore",
            linkerSettings: [
                .linkedFramework("UniformTypeIdentifiers"),
                .linkedFramework("CoreServices"),
                .linkedFramework("CryptoKit")
            ]
        ),
        .executableTarget(
            name: "StrataApp",
            dependencies: ["StrataCore"],
            path: "Sources/StrataApp",
            resources: [
                .copy("Resources")
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("QuickLookUI"),
                .linkedFramework("QuickLookThumbnailing"),
                .linkedFramework("UniformTypeIdentifiers")
            ]
        ),
        .testTarget(
            name: "StrataCoreTests",
            dependencies: ["StrataCore"],
            path: "Tests/StrataCoreTests"
        )
    ]
)
