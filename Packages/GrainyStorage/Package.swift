// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyStorage",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyStorage",
            targets: ["GrainyStorage"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyStorage",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
