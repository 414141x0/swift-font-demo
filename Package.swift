// swift-tools-version: 6.4

import PackageDescription

let package = Package(
    name: "swift-font-demo",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(url: "https://github.com/414141x0/swift-font.git", .upToNextMinor(from: "0.5.0")),
        .package(url: "https://github.com/414141x0/swift-gpu.git", .upToNextMinor(from: "0.5.0")),
    ],
    targets: [
        .executableTarget(
            name: "Demo",
            dependencies: [
                .product(name: "SwiftFont", package: "swift-font"), .product(name: "FontGPU", package: "swift-font"),
                .product(name: "GPU", package: "swift-gpu"), .product(name: "GPUMetal", package: "swift-gpu"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6), .defaultIsolation(MainActor.self), .strictMemorySafety()]
        ),
    ]
)
