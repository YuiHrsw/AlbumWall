// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AlbumWall",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "AlbumWall", targets: ["AlbumWall"])
    ],
    targets: [
        .executableTarget(
            name: "AlbumWall",
            path: "Sources/AlbumWall",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("QuartzCore"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("iTunesLibrary")
            ]
        )
    ]
)
