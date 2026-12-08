// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyUI",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyUI",
            targets: ["GrainyUI"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyUI",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
