// swift-tools-version: 6.2
import PackageDescription

// A plugin package depends only on the local SDK (AR-001): never on the app package.
let package = Package(
    name: "PH.SwiftEdit.Plugin.Template",
    platforms: [
        .macOS(.v26),
    ],
    products: [
        // The helper loads this dylib; its file name is the manifest `entry`.
        .library(name: "TemplatePlugin", type: .dynamic, targets: ["TemplatePlugin"]),
    ],
    dependencies: [
        .package(path: "../SDK"),
    ],
    targets: [
        .target(
            name: "TemplatePlugin",
            dependencies: [
                .product(name: "PH.SwiftEdit.Plugin.Core", package: "SDK"),
                .product(name: "SwiftEditPluginProtocol", package: "SDK"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "TemplatePluginTests",
            dependencies: [
                "TemplatePlugin",
                .product(name: "SwiftEditPluginTesting", package: "SDK"),
            ],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
    ]
)
