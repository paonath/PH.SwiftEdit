// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PH.SwiftEdit",
    platforms: [
        .macOS(.v26),
        .iOS(.v26),
    ],
    products: [
        .library(
            name: "SwiftEditCore",
            targets: ["SwiftEditCore"]
        ),
        .library(
            name: "SwiftEditUI",
            targets: ["SwiftEditUI"]
        ),
        .library(
            name: "SwiftEditPluginProtocol",
            targets: ["SwiftEditPluginProtocol"]
        ),
        // The library plugin authors link statically.
        .library(
            name: "PH.SwiftEdit.Plugin.Core",
            targets: ["SwiftEditPluginCore"]
        ),
        .executable(
            name: "SwiftEditPluginHost",
            targets: ["SwiftEditPluginHost"]
        ),
        // Test-only plugin, built as a dylib so the real helper can load it.
        .library(
            name: "SwiftEditPluginFixture",
            type: .dynamic,
            targets: ["SwiftEditPluginFixture"]
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/swiftlang/swift-markdown.git", from: "0.5.0"),
        .package(url: "https://github.com/migueldeicaza/SwiftTerm.git", from: "1.2.0"),
        // Diagnostics (AR-005, SEC-008): exact pins; used by SwiftEditUI only.
        .package(url: "https://github.com/apple/swift-log.git", exact: "1.18.0"),
        .package(url: "https://github.com/CocoaLumberjack/CocoaLumberjack.git", exact: "3.10.0"),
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
        .executableTarget(
            name: "SwiftEditPluginHost",
            dependencies: ["SwiftEditPluginProtocol"],
            exclude: ["Info.plist"],
            swiftSettings: [.swiftLanguageMode(.v6)],
            linkerSettings: [
                // App Sandbox needs a bundle identifier, so the Info.plist is embedded in the bare executable.
                .unsafeFlags([
                    "-Xlinker", "-sectcreate", "-Xlinker", "__TEXT", "-Xlinker", "__info_plist",
                    "-Xlinker", "\(Context.packageDirectory)/Sources/SwiftEditPluginHost/Info.plist",
                ]),
            ]
        ),
        .target(
            name: "SwiftEditPluginFixture",
            dependencies: ["SwiftEditPluginCore"],
            path: "Tests/SwiftEditPluginFixture",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // Test-only architecture, packaging and size fitness code (AR-001): never a product, never shipped.
        .target(
            name: "SwiftEditFitness",
            dependencies: ["SwiftEditCore"],
            path: "Tests/SwiftEditFitness",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .target(
            name: "SwiftEditCore",
            dependencies: [
                .product(name: "Markdown", package: "swift-markdown"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .unsafeFlags(["-Xfrontend", "-strict-concurrency=complete"], .when(configuration: .debug)),
            ]
        ),
        .target(
            name: "SwiftEditUI",
            dependencies: [
                "SwiftEditCore",
                "SwiftEditPluginProtocol",
                .product(name: "SwiftTerm", package: "SwiftTerm", condition: .when(platforms: [.macOS])),
                .product(name: "Logging", package: "swift-log"),
                .product(name: "CocoaLumberjack", package: "CocoaLumberjack"),
                .product(name: "CocoaLumberjackSwiftLogBackend", package: "CocoaLumberjack"),
            ],
            resources: [
                // OpenDyslexic (SIL OFL 1.1, unmodified upstream files, SHA-256 pinned in OpenDyslexicBundle).
                .copy("Resources/Fonts"),
                // In-app Help: a copy of the repository README (kept identical by HelpDocumentationTests).
                .copy("Resources/Help"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
                .unsafeFlags(["-Xfrontend", "-strict-concurrency=complete"], .when(configuration: .debug)),
            ]
        ),
        .testTarget(
            name: "SwiftEditTests",
            dependencies: [
                "SwiftEditCore",
                "SwiftEditUI",
                "SwiftEditPluginProtocol",
                "SwiftEditPluginHost",
                "SwiftEditPluginCore",
                "SwiftEditPluginFixture",
                "SwiftEditFitness",
                .product(name: "Logging", package: "swift-log"),
                .product(name: "CocoaLumberjack", package: "CocoaLumberjack"),
                .product(name: "CocoaLumberjackSwiftLogBackend", package: "CocoaLumberjack"),
            ],
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
