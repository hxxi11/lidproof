// swift-tools-version:5.9
import PackageDescription

var targets: [Target] = [
    .target(name: "LidproofCore"),
    .testTarget(name: "LidproofCoreTests", dependencies: ["LidproofCore"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "Lidproof", dependencies: ["LidproofCore"]))
#endif

let package = Package(name: "Lidproof", platforms: [.macOS(.v13)], targets: targets)
