// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "CarnetCore",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "CarnetCore", targets: ["CarnetCore"])],
    targets: [
        .target(name: "CarnetCore"),
        .testTarget(name: "CarnetCoreTests", dependencies: ["CarnetCore"]),
    ]
)
