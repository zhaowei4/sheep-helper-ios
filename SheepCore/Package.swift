// swift-tools-version:5.7
import PackageDescription

let package = Package(
    name: "SheepCore",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
    ],
    products: [
        .library(name: "SheepCore", targets: ["SheepCore"]),
    ],
    targets: [
        .target(
            name: "SheepCore",
            resources: [
                .copy("Resources/templates.bin"),
                .copy("Resources/templates_index.json"),
            ]
        ),
        .testTarget(
            name: "SheepCoreTests",
            dependencies: ["SheepCore"],
            resources: [
                .copy("Fixtures"),
            ]
        ),
    ],
    swiftLanguageVersions: [.v5]
)
