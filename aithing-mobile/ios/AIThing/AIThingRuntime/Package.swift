// swift-tools-version: 6.2
import PackageDescription

// Runs models on the device with MLX. Kept apart from the core so that policy can be
// built and tested without the GPU stack.
let package = Package(
    name: "AIThingRuntime",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [.library(name: "AIThingRuntime", targets: ["AIThingRuntime"])],
    dependencies: [
        .package(path: "../AIThingCore"),
        // Exact versions: model output and memory use can change between releases.
        .package(url: "https://github.com/ml-explore/mlx-swift-lm", exact: "3.33.0", traits: []),
        .package(url: "https://github.com/huggingface/swift-transformers", from: "1.3.0"),
    ],
    targets: [
        .target(name: "AIThingRuntime", dependencies: [
            "AIThingCore",
            .product(name: "MLXLLM", package: "mlx-swift-lm"),
            .product(name: "MLXVLM", package: "mlx-swift-lm"),
            .product(name: "MLXLMCommon", package: "mlx-swift-lm"),
            .product(name: "MLXGuidedGeneration", package: "mlx-swift-lm"),
            .product(name: "Tokenizers", package: "swift-transformers"),
        ]),
        .testTarget(name: "AIThingRuntimeTests", dependencies: ["AIThingRuntime"]),
    ]
)
