// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "Schet", targets: [
    .target(name: "Schet", path: "Core"),
    .testTarget(name: "SchetTests", dependencies: ["Schet"], path: "Tests")
])
