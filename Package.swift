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
