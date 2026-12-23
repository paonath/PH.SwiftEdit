import Foundation
import SwiftEditFitness
import Testing
@testable import SwiftEditCore
@testable import SwiftEditUI

enum SwiftPackageDumpRunner {
    static func dumpPackageJSON(at repoRoot: URL) throws -> Data {
        let scratchDir = repoRoot.appendingPathComponent(".tmp/test-results/dump-scratch-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: scratchDir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: scratchDir) }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/xcrun")
        process.arguments = [
            "swift", "package", "dump-package",
            "--package-path", repoRoot.path,
            "--scratch-path", scratchDir.path,
        ]
        let stdout = Pipe()
        process.standardOutput = stdout
        process.standardError = Pipe()
        try process.run()
        let data = stdout.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return data
    }
}

@Suite("ArchitectureFitnessTests")
struct ArchitectureFitnessTests {

    @Test("P1: swift package dump-package confirms .macOS(.v26), .iOS(.v26), allowlisted swift-markdown, and clean SwiftEditCore imports")
    func p1PackageManifestDumpAndPlatformBridge() throws {
        // GIVEN the repository root and live SwiftEditCore source directory
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        // WHEN executing swift package dump-package and scanning Sources/SwiftEditCore
        let dumpData = try SwiftPackageDumpRunner.dumpPackageJSON(at: repoRoot)
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(dumpData)
        let coreViolations = try ArchitectureImportScanner.scanDirectory(
            at: repoRoot.appendingPathComponent("Sources/SwiftEditCore")
        )

        // THEN platforms, targets, external dependencies, UI bridge, and core imports satisfy AR-001..AR-006 & TEST-006
        #expect(summary.platforms == ["macos": "26.0", "ios": "26.0"])
        #expect(Set(summary.externalDependencies) == Set(["swift-markdown", "swiftterm", "swift-log", "cocoalumberjack"]))
        #expect(Set(summary.targetNames).isSuperset(of: ["SwiftEditCore", "SwiftEditUI", "SwiftEditTests"]))
        #expect(summary.violations.isEmpty)
        #expect(SwiftEditUIBridge.activePlatform == .macOS)
        #expect(coreViolations.isEmpty)
    }

    @Test(
        "N1: ArchitectureImportScanner rejects forbidden UI, reactive, and network imports in SwiftEditCore",
        arguments: [
            "AppKit", "UIKit", "SwiftUI", "WebKit", "Combine", "Network", "SwiftEditUI",
            "Logging", "CocoaLumberjack", "CocoaLumberjackSwiftLogBackend",
        ]
    )
    func n1ForbiddenImportInSwiftEditCoreIsRejected(forbiddenModule: String) {
        // GIVEN a SwiftEditCore source snippet importing a forbidden framework
        let snippet = """
        import Foundation
        import \(forbiddenModule)

        public struct IllegalAdapter {}
        """

        // WHEN scanning the source text
        let violations = ArchitectureImportScanner.scanSwiftEditCoreSource(
            content: snippet,
            filePath: "Sources/SwiftEditCore/IllegalAdapter.swift"
        )

        // THEN at least one architecture fitness violation is reported for that module
        #expect(violations.count == 1)
        #expect(violations.first?.reason.contains(forbiddenModule) == true)
    }

    @Test("N1: PackageManifestDumpValidator rejects unapproved external packages and inward-layer violations in dump-package JSON")
    func n1DumpPackageValidatorRejectsForbiddenDependencyOrLayerInversion() throws {
        // GIVEN a dump-package JSON where SwiftEditCore depends on SwiftEditUI and unapproved alamofire is declared
        let illegalDumpJSON = Data("""
        {
          "platforms": [{ "platformName": "macos", "version": "26.0" }],
          "dependencies": [{ "sourceControl": [{ "identity": "alamofire" }] }],
          "targets": [
            { "name": "SwiftEditCore", "type": "regular", "dependencies": [{ "byName": ["SwiftEditUI", null] }] },
            { "name": "SwiftEditUI", "type": "regular", "dependencies": [] },
            { "name": "SwiftEditTests", "type": "test", "dependencies": [] }
          ]
        }
        """.utf8)

        // WHEN validating the dump-package JSON
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(illegalDumpJSON)

        // THEN missing iOS 26 platform, unapproved alamofire, and SwiftEditCore -> SwiftEditUI cycle are all flagged
        #expect(summary.violations.count == 3)
    }

    @Test("P1: PackageManifestDumpValidator accepts the AR-001 root plugin targets (protocol and Core live in Plugins/SDK)")
    func p1DumpPackageValidatorAcceptsPluginTargets() throws {
        let targets = [
            "SwiftEditCore", "SwiftEditUI", "SwiftEditTests", "SwiftEditPluginHost", "SwiftEditPluginFixture",
        ]

        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(Self.dumpJSON(targets: targets))

        #expect(summary.violations.isEmpty)
    }

    @Test("N1: PackageManifestDumpValidator rejects a target outside the AR-001 allowlist")
    func n1DumpPackageValidatorRejectsUnknownTarget() throws {
        let data = Self.dumpJSON(targets: ["SwiftEditCore", "SwiftEditPluginHost", "SwiftEditRogueDaemon"])

        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(data)

        #expect(summary.violations.count == 1)
        #expect(summary.violations.first?.reason.contains("SwiftEditRogueDaemon") == true)
    }

    @Test("N1 (049): protocol or Core declared again in the root manifest is rejected")
    func n1RootRedeclaringSDKTargetIsRejected() throws {
        // GIVEN a root dump declaring SwiftEditPluginProtocol next to the host
        let data = Self.dumpJSON(targets: ["SwiftEditCore", "SwiftEditPluginHost", "SwiftEditPluginProtocol"])

        // WHEN validating it
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(data)

        // THEN the SDK-owned target is outside the root allowlist
        #expect(summary.violations.count == 1)
        #expect(summary.violations.first?.reason.contains("SwiftEditPluginProtocol") == true)
    }

    @Test("N8 (049): a shipped target depending on the SwiftEditPluginTesting product is rejected")
    func n8ShippedTargetDependingOnPluginTestingIsRejected() throws {
        // GIVEN SwiftEditUI and SwiftEditPluginHost depending on the SDK test-support product, and the test target too
        let data = Data("""
        {
          "platforms": [{ "platformName": "macos", "version": "26.0" }, { "platformName": "ios", "version": "26.0" }],
          "dependencies": [],
          "targets": [
            { "name": "SwiftEditUI", "type": "regular", "dependencies": [{ "product": ["SwiftEditPluginTesting", "SDK", null, null] }] },
            { "name": "SwiftEditPluginHost", "type": "executable", "dependencies": [{ "product": ["SwiftEditPluginTesting", "SDK", null, null] }] },
            { "name": "SwiftEditTests", "type": "test", "dependencies": [{ "product": ["SwiftEditPluginTesting", "SDK", null, null] }] }
          ]
        }
        """.utf8)

        // WHEN validating the dump-package JSON
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(data)

        // THEN only the two shipped targets are flagged
        #expect(summary.violations.count == 2)
        #expect(summary.violations.allSatisfy { $0.reason.contains("SwiftEditPluginTesting") })
        #expect(summary.violations.contains { $0.reason.contains("SwiftEditUI") })
        #expect(summary.violations.contains { $0.reason.contains("SwiftEditPluginHost") })
    }

    @Test("P1 (048): shipped targets declare no fitness type and SwiftEditFitness is a declared target")
    func p1ShippedTargetsCarryNoFitnessCode() throws {
        // GIVEN the repository root
        let repoRoot = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()

        // WHEN scanning every shipped source and the package manifest
        let violations = try ShippedTargetFitnessScanner.scanDirectory(at: repoRoot.appendingPathComponent("Sources"))
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(
            SwiftPackageDumpRunner.dumpPackageJSON(at: repoRoot)
        )

        // THEN no fitness type ships and the test-only target exists without manifest violations
        #expect(violations.isEmpty, "\(violations)")
        #expect(summary.targetNames.contains("SwiftEditFitness"))
        #expect(summary.violations.isEmpty, "\(summary.violations)")
    }

    @Test("N1 (048): a fitness type reintroduced in a shipped target is reported")
    func n1FitnessTypeInShippedTargetIsReported() {
        // GIVEN a SwiftEditCore source declaring a fitness scanner
        let snippet = """
        import Foundation

        public enum CodeModularityFitnessScanner {}
        """

        // WHEN scanning the source text
        let violations = ShippedTargetFitnessScanner.scanSource(
            content: snippet,
            filePath: "Sources/SwiftEditCore/Rogue.swift"
        )

        // THEN one violation names the file and the type
        #expect(violations.count == 1)
        #expect(violations.first?.filePath == "Sources/SwiftEditCore/Rogue.swift")
        #expect(violations.first?.reason.contains("CodeModularityFitnessScanner") == true)
    }

    @Test("N1 (048): a shipped target depending on SwiftEditFitness is rejected")
    func n1ShippedTargetDependingOnFitnessIsRejected() throws {
        // GIVEN a dump-package JSON where SwiftEditUI depends on the test-only SwiftEditFitness target
        let data = Data("""
        {
          "platforms": [{ "platformName": "macos", "version": "26.0" }, { "platformName": "ios", "version": "26.0" }],
          "dependencies": [],
          "targets": [
            { "name": "SwiftEditCore", "type": "regular", "dependencies": [] },
            { "name": "SwiftEditFitness", "type": "regular", "dependencies": [{ "byName": ["SwiftEditCore", null] }] },
            { "name": "SwiftEditUI", "type": "regular", "dependencies": [{ "byName": ["SwiftEditFitness", null] }] },
            { "name": "SwiftEditTests", "type": "test", "dependencies": [{ "byName": ["SwiftEditFitness", null] }] }
          ]
        }
        """.utf8)

        // WHEN validating the dump-package JSON
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(data)

        // THEN exactly the SwiftEditUI -> SwiftEditFitness edge is flagged
        #expect(summary.violations.count == 1)
        #expect(summary.violations.first?.reason.contains("SwiftEditFitness") == true)
        #expect(summary.violations.first?.reason.contains("SwiftEditUI") == true)
    }

    private static func dumpJSON(targets: [String]) -> Data {
        let entries = targets.map { #"{ "name": "\#($0)", "dependencies": [] }"# }.joined(separator: ",")
        return Data("""
        {
          "platforms": [{ "platformName": "macos", "version": "26.0" }, { "platformName": "ios", "version": "26.0" }],
          "dependencies": [],
          "targets": [\(entries)]
        }
        """.utf8)
    }
}
