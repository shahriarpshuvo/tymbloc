// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Tymbloc",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/FluidInference/FluidAudio.git", exact: "0.18.7", traits: ["TTS", "NemoTextProcessing"]),
    ],
    targets: [
        .target(name: "TymblocCore"),
        .executableTarget(name: "Tymbloc", dependencies: ["TymblocCore", .product(name: "FluidAudio", package: "FluidAudio")]),
        .testTarget(name: "TymblocCoreTests", dependencies: ["TymblocCore"]),
    ],
    swiftLanguageModes: [.v5]
)
