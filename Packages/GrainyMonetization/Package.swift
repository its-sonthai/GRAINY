// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyMonetization",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyMonetization",
            targets: ["GrainyMonetization"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyMonetization",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
