// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Solomon",
    platforms: [
        .iOS(.v18),
        .macOS(.v15)
    ],
    products: [
        .library(name: "SolomonCore", targets: ["SolomonCore"]),
        .library(name: "SolomonStorage", targets: ["SolomonStorage"]),
        .library(name: "SolomonAnalytics", targets: ["SolomonAnalytics"]),
        .library(name: "SolomonLLM", targets: ["SolomonLLM"]),
        .library(name: "SolomonEmail", targets: ["SolomonEmail"]),
        .library(name: "SolomonWeb", targets: ["SolomonWeb"]),
        .library(name: "SolomonMoments", targets: ["SolomonMoments"])
    ],
    dependencies: [
        // ml-explore/mlx-swift-lm 3.31.3 — pachet oficial cu suport nativ Gemma 4 text+vision
        // (PR #180 + #185 merged April 2026 → MLXLLM + MLXVLM + MLXLMCommon + MLXHuggingFace)
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", from: "3.31.3"),
        // HuggingFace tokenizer — explicit în 3.x (era tranzitiv în 2.x)
        .package(url: "https://github.com/huggingface/swift-huggingface.git", from: "0.9.0"),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "0.1.20")
    ],
    targets: [
        .target(name: "SolomonCore"),
        .target(name: "SolomonStorage", dependencies: ["SolomonCore"]),
        .target(name: "SolomonAnalytics", dependencies: ["SolomonCore", "SolomonStorage"]),
        .target(
            name: "SolomonLLM",
            dependencies: [
                "SolomonCore",
                .product(name: "MLXLLM", package: "mlx-swift-lm"),
                .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
                .product(name: "MLXHuggingFace", package: "mlx-swift-lm"),
                .product(name: "MLXVLM", package: "mlx-swift-lm"),   // vision — Gemma 4 multimodal
                .product(name: "HuggingFace", package: "swift-huggingface"),
                .product(name: "Transformers", package: "swift-transformers")
            ],
            swiftSettings: [
                // HuggingFace + Tokenizers nu sunt complet Sendable în Swift 6.
                // Folosim .v5 mode pentru SolomonLLM (warning-uri, nu erori).
                .swiftLanguageMode(.v5)
            ]
        ),
        .target(name: "SolomonEmail", dependencies: ["SolomonCore", "SolomonStorage"]),
        .target(name: "SolomonWeb", dependencies: ["SolomonCore"]),
        .target(
            name: "SolomonMoments",
            dependencies: ["SolomonCore", "SolomonAnalytics", "SolomonLLM", "SolomonStorage"]
        ),
        .testTarget(name: "SolomonCoreTests", dependencies: ["SolomonCore"]),
        .testTarget(name: "SolomonStorageTests", dependencies: ["SolomonStorage"]),
        .testTarget(name: "SolomonAnalyticsTests", dependencies: ["SolomonAnalytics"]),
        .testTarget(name: "SolomonLLMTests", dependencies: ["SolomonLLM"]),
        .testTarget(name: "SolomonEmailTests", dependencies: ["SolomonEmail"]),
        .testTarget(name: "SolomonWebTests", dependencies: ["SolomonWeb"]),
        .testTarget(name: "SolomonMomentsTests", dependencies: ["SolomonMoments"])
    ]
)
