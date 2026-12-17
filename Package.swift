// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Swatch",
    platforms: [.macOS(.v13)],
    products: [.executable(name: "swatch", targets: ["swatch"])],
    targets: [
        .target(name: "SwatchKit"),
        .executableTarget(name: "swatch", dependencies: ["SwatchKit"]),
        .testTarget(name: "SwatchKitTests", dependencies: ["SwatchKit"]),
    ]
)
