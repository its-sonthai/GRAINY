// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "GrainyCore",
    platforms: [
        .iOS(.v17)
    ],
    products: [
        .library(
            name: "GrainyCore",
            targets: ["GrainyCore"]
        )
    ],
    targets: [
        .target(
            name: "GrainyCore",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
