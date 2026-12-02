// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "BuildCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "BuildCore", targets: ["BuildCore"])],
    targets: [
        .target(name: "BuildCore"),
        .testTarget(name: "BuildCoreTests", dependencies: ["BuildCore"], resources: [.copy("Fixtures")])
    ]
)
