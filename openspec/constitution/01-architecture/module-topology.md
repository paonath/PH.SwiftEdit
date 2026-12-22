---
area: "01-architecture"
file: "module-topology.md"
rules: ["AR-001", "AR-002", "AR-003", "AR-004", "AR-005"]
---

# 01-architecture/module-topology (AR-001..AR-005)

## Context
- spm_targets: `SwiftEditCore (.macOS(.v26), .iOS(.v26)), SwiftEditUI, SwiftEditPluginHost, SwiftEditTests, SwiftEditPluginFixture, SwiftEditFitness (test-only)`
- sdk_package: `Plugins/SDK (zero dependencies): SwiftEditPluginProtocol, SwiftEditPluginCore, SwiftEditPluginTesting (test-only), plugin-catalog (tool)`
- platform_baseline: `Swift 6 (-strict-concurrency=complete) across macOS 26+ and optional future iOS 26+`
- allowlisted_packages: `swiftlang/swift-markdown`, `migueldeicaza/SwiftTerm`, `apple/swift-log`, `CocoaLumberjack/CocoaLumberjack`

## Rules
- **AR-001**: The `Package.swift` manifest SHALL declare `.macOS(.v26)` and `.iOS(.v26)` deployment targets while restricting production targets to `SwiftEditCore`, `SwiftEditUI` and the macOS `SwiftEditPluginHost` helper executable, with the Foundation-only `SwiftEditPluginProtocol` and the `SwiftEditPluginCore` library declared in the zero-dependency local package `Plugins/SDK` (also holding the test-only `SwiftEditPluginTesting` and the `plugin-catalog` tool, on which plugin packages alone depend), alongside `SwiftEditTests`, the test-only `SwiftEditPluginFixture`, the test-only `SwiftEditFitness` support target (architecture, packaging and size fitness code that no shipped target may contain or depend on), and a thin Xcode `.app` shell bundling the official Concept E2 `AppIcon.appiconset` catalogs (`macos/` and `ios/`).
- **AR-002**: The `SwiftEditCore` target SHALL import exclusively the Swift standard library, `Foundation`, and `Markdown` (`swiftlang/swift-markdown`) without importing `AppKit`, `UIKit`, `SwiftUI`, `WebKit`, or `Combine`.
- **AR-003**: The `SwiftEditUI` target SHALL isolate macOS `AppKit` and future iOS `UIKit` text and window bridges behind `#if os(macOS)` and `#if os(iOS)` compilation blocks while compiling all targets in Swift 6 mode with `-strict-concurrency=complete`.
- **AR-004**: The `SwiftEditCore` target SHALL model buffer snapshots, encodings, line endings, Markdown AST lint diagnostics, formatting edits, Myers diff hunks, `(){}[]` bracket spans, tab states, and binary detection results as immutable `Sendable` structs or enums.
- **AR-005**: IF an external SwiftPM package outside the allowlist (`swiftlang/swift-markdown`, `SwiftTerm` for `SwiftEditUI`, and `swift-log` 1.18.0 with `CocoaLumberjack` 3.10.0 pinned exactly for `SwiftEditUI`) is proposed, THEN the architecture gate SHALL reject the dependency unless ratified via constitutional amendment.
