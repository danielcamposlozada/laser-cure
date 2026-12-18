// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "LaserCure",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "LaserCoreKit"),
        .executableTarget(name: "LaserCure", dependencies: ["LaserCoreKit"]),
        .executableTarget(name: "lasercure-cli", dependencies: ["LaserCoreKit"]),
    ]
)
