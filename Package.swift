// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "ZoneSnap",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "ZoneSnapCore",
            targets: ["ZoneSnapCore"]
        ),
        .executable(
            name: "ZoneSnap",
            targets: ["ZoneSnapApp"]
        )
    ],
    targets: [
        .target(
            name: "ZoneSnapCore",
            path: "Sources/ZoneSnapCore"
        ),
        .executableTarget(
            name: "ZoneSnapApp",
            dependencies: ["ZoneSnapCore"],
            path: "Sources/ZoneSnapApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("Carbon"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "ZoneSnapCoreTests",
            dependencies: ["ZoneSnapCore"],
            path: "Tests/ZoneSnapCoreTests"
        )
    ]
)
