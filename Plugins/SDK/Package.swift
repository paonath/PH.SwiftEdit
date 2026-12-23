// swift-tools-version: 6.2
import PackageDescription

// The plugin SDK has no external dependency on purpose (AR-001, AR-005): the app and every plugin
// depend on it, so anything added here is resolved by every plugin build.
let package = Package(
    name: "PH.SwiftEdit.PluginSDK",
    platforms: [
        .macOS(.v26),
        .iOS(.v26),
    ],
    products: [
        // Wire types shared by the host, the helper and plugins.
        .library(
            name: "SwiftEditPluginProtocol",
            targets: ["SwiftEditPluginProtocol"]
        ),
        // The library plugin authors link statically.
        .library(
            name: "PH.SwiftEdit.Plugin.Core",
            targets: ["SwiftEditPluginCore"]
        ),
        // Test support for plugin authors (AR-001): never linked by a shipped target.
        .library(
            name: "SwiftEditPluginTesting",
            targets: ["SwiftEditPluginTesting"]
        ),
    ],
    targets: [
        .target(
            name: "SwiftEditPluginProtocol",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "SwiftEditPluginCore",
            dependencies: ["SwiftEditPluginProtocol"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "SwiftEditPluginTesting",
            dependencies: ["SwiftEditPluginProtocol", "SwiftEditPluginCore"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Catalog merge, sign, verify and keygen (Ed25519 via the CryptoKit system framework); a tool, never shipped.
        .executableTarget(
            name: "plugin-catalog",
            dependencies: ["SwiftEditPluginProtocol"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "SwiftEditPluginSDKTests",
            dependencies: ["SwiftEditPluginProtocol", "SwiftEditPluginCore", "SwiftEditPluginTesting", "plugin-catalog"],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
