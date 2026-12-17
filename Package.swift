// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Swatch",
    platforms: [.macOS(.v13)],
    products: [.library(name: "SwatchKit", targets: ["SwatchKit"])],
    targets: [
        .target(name: "SwatchKit"),
        .testTarget(name: "SwatchKitTests", dependencies: ["SwatchKit"]),
    ]
)
