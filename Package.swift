// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Stint",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "StintApp", targets: ["StintApp"]),
        .executable(name: "stint", targets: ["stint"]),
    ],
    targets: [
        // the timer rules, the status file and the stint:// commands: shared by the app and the CLI
        .target(name: "StintCore", path: "Sources/StintCore"),
        .executableTarget(name: "StintApp", dependencies: ["StintCore"], path: "Sources/StintApp"),
        .executableTarget(name: "stint", dependencies: ["StintCore"], path: "Sources/stint"),
        .testTarget(name: "StintCoreTests", dependencies: ["StintCore"], path: "Tests/StintCoreTests"),
    ]
)
