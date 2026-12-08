// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyAuth",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyAuth",
            targets: ["GrainyAuth"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore"),
        .package(path: "../GrainyCameraCatalog")
    ],
    targets: [
        .target(
            name: "GrainyAuth",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore"),
                .product(name: "GrainyCameraCatalog", package: "GrainyCameraCatalog")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
