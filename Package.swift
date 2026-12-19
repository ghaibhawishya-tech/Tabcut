// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "PaisaTide", platforms: [.macOS(.v13), .iOS("18.0")], products: [
    .library(name: "TideCore", targets: ["TideCore"])
], targets: [
    .target(name: "TideCore", path: "Core"),
    .testTarget(name: "PaisaTideTests", dependencies: ["TideCore"])
])
