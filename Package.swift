// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "Snapper",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "Snapper", targets: ["Snapper"])],
    targets: [
        .executableTarget(name: "Snapper"),
        .testTarget(name: "SnapperTests", dependencies: ["Snapper"]),
    ]
)
