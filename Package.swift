// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "Stint",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "StintApp", targets: ["StintApp"]),
        .executable(name: "stint", targets: ["stint"]),
        .executable(name: "MarbleJar", targets: ["MarbleJar"]),
    ],
    targets: [
        // the timer rules, the status file and the stint:// commands: shared by the app and the CLI
        .target(name: "StintCore", path: "Sources/StintCore"),
        .executableTarget(name: "StintApp", dependencies: ["StintCore"], path: "Sources/StintApp"),
        .executableTarget(name: "stint", dependencies: ["StintCore"], path: "Sources/stint"),
        // a separate small app that only reads the status file
        .executableTarget(name: "MarbleJar", dependencies: ["StintCore"], path: "Sources/MarbleJar"),
        .testTarget(name: "StintCoreTests", dependencies: ["StintCore"], path: "Tests/StintCoreTests"),
        .testTarget(name: "MarbleJarTests", dependencies: ["MarbleJar"], path: "Tests/MarbleJarTests"),
    ]
)
