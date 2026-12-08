// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyAnalytics",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyAnalytics",
            targets: ["GrainyAnalytics"]
        )
    ],
    dependencies: [
        .package(path: "../GrainyCore")
    ],
    targets: [
        .target(
            name: "GrainyAnalytics",
            dependencies: [
                .product(name: "GrainyCore", package: "GrainyCore")
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
