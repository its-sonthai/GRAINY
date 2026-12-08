// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyCamera",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyCamera",
            targets: ["GrainyCamera"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore"),
        .package(path: "../GrainyUI")
    ],
    targets: [
        .target(
            name: "GrainyCamera",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore"),
                .product(name: "GrainyUI", package: "GrainyUI")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
