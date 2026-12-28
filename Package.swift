// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Niche",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "Niche", targets: ["NicheApp"])
    ],
    targets: [
        .target(
            name: "NicheCore",
            path: "Sources/NicheCore"
        ),
        .target(
            name: "NicheMenuBarEngine",
            dependencies: ["NicheCore"],
            path: "Sources/NicheMenuBarEngine",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("ScreenCaptureKit")
            ]
        ),
        .target(
            name: "NicheUI",
            dependencies: ["NicheCore", "NicheMenuBarEngine"],
            path: "Sources/NicheUI",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("ScreenCaptureKit")
            ]
        ),
        .executableTarget(
            name: "NicheApp",
            dependencies: ["NicheCore", "NicheMenuBarEngine", "NicheUI"],
            path: "Sources/NicheApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "NicheCoreTests",
            dependencies: ["NicheCore"],
            path: "Tests/NicheCoreTests"
        )
    ]
)
