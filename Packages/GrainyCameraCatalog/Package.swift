// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyCameraCatalog",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyCameraCatalog",
            targets: ["GrainyCameraCatalog"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyCameraCatalog",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
