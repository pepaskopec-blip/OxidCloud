// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "OxidCloud",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "OxidCloud", targets: ["OxidCloud"])
    ],
    targets: [
        .executableTarget(
            name: "OxidCloud",
            path: "Sources/OxidCloud",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ],
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("AVKit"),
                .linkedFramework("MediaPlayer"),
                .linkedFramework("WebKit"),
                .linkedFramework("Security"),
                .linkedFramework("Speech")
            ]
        ),
        .testTarget(
            name: "OxidCloudTests",
            dependencies: ["OxidCloud"],
            path: "Tests/OxidCloudTests",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
