// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Slidge",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "CPrivate", linkerSettings: [.linkedFramework("IOKit")]),
        .target(name: "SlidgeCore"),
        .executableTarget(name: "Slidge", dependencies: ["CPrivate", "SlidgeCore"]),
        .testTarget(name: "SlidgeCoreTests", dependencies: ["SlidgeCore"]),
    ]
)
