// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TapTagKit",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [.library(name: "TapTagKit", targets: ["TapTagKit"])],
    targets: [
        .target(name: "TapTagKit", resources: [.copy("Resources")]),
        .testTarget(
            name: "TapTagKitTests",
            dependencies: ["TapTagKit"],
            resources: [.copy("References")]
        ),
    ]
)
