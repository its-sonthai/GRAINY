// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyImaging",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyImaging",
            targets: ["GrainyImaging"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyImaging",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            exclude: [
                "Shaders/GrainyShaders.metal"
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
