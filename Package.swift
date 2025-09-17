// swift-tools-version: 6.1
// SPDX-License-Identifier: Apache-2.0
// Copyright 2025 rebeccajae

import PackageDescription

let package = Package(
    name: "metal-bindgen",
    platforms: [
        .macOS(.v13)
    ],
    dependencies: [
        .package(url: "https://github.com/apple/swift-argument-parser", from: "1.6.1"),
        .package(url: "https://github.com/apple/swift-log", from: "1.6.4"),
    ],
    targets: [
        .executableTarget(
            name: "metal-bindgen",
            dependencies: [
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
                .product(name: "Logging", package: "swift-log"),
            ],
        ),
        .testTarget(
            name: "metal-bindgenTests",
            dependencies: ["metal-bindgen"],
        ),
    ]
)
