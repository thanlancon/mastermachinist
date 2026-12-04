// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "MachinistCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "MachinistCore", targets: ["MachinistCore"]),
    ],
    targets: [
        .target(name: "MachinistCore"),
        .testTarget(
            name: "MachinistCoreTests",
            dependencies: ["MachinistCore"],
            path: "Tests/MachinistCoreTests",
            exclude: ["Fixtures"]
        ),
    ]
)
