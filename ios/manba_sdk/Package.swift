// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "manba_sdk",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "manba-sdk", targets: ["manba_sdk"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "manba_sdk",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                .process("PrivacyInfo.xcprivacy")
            ]
        )
    ]
)
