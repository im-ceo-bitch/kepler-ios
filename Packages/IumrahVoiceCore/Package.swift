// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "IumrahVoiceCore", platforms: [.iOS(.v17)],
    products: [.library(name: "IumrahVoiceCore", targets: ["IumrahVoiceCore"])],
    targets: [
        .target(name: "IumrahVoiceCore", resources: [.process("Shaders"), .copy("Resources/Cloud.bin"), .copy("Resources/VoiceStill.png")]),
        .testTarget(name: "IumrahVoiceCoreTests", dependencies: ["IumrahVoiceCore"])
    ])
