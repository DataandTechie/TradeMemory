// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "TradeMemoryKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v18), .macOS(.v15)],
    products: [
        .library(name: "TradeMemoryCore", targets: ["TradeMemoryCore"]),
        .library(name: "TradeMemoryFeatures", targets: ["TradeMemoryFeatures"]),
    ],
    targets: [
        .target(name: "TradeMemoryCore"),
        .target(name: "TradeMemoryFeatures", dependencies: ["TradeMemoryCore"]),
        .testTarget(name: "TradeMemoryCoreTests", dependencies: ["TradeMemoryCore"]),
        .testTarget(name: "TradeMemoryFeaturesTests", dependencies: ["TradeMemoryFeatures"]),
    ],
    swiftLanguageModes: [.v6]
)
