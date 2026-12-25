// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Vitals",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SMC", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "Vitals", dependencies: ["SMC"]),
        .testTarget(name: "VitalsTests", dependencies: ["Vitals"]),
    ]
)
