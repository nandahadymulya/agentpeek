// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "AgentPeek",
    platforms: [.macOS(.v26)],
    targets: [
        .executableTarget(name: "AgentPeek"),
        .testTarget(name: "AgentPeekTests", dependencies: ["AgentPeek"]),
    ],
    swiftLanguageModes: [.v5]
)
