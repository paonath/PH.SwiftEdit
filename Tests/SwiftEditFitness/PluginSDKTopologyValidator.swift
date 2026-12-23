import Foundation
import SwiftEditCore

/// Checks the plugin package topology `App → Plugins/SDK ← Plugin` (`AR-001`, `AR-005`, `SEC-008`).
///
/// Inputs are `swift package dump-package` JSON, so the checks see the resolved manifest rather than its text.
public enum PluginSDKTopologyValidator {
    private static let sdkManifest = "Plugins/SDK/Package.swift"
    private static let sdkPathSuffix = "/Plugins/SDK"

    private struct Dump: Decodable {
        let dependencies: [Dependency]?
    }

    private struct Dependency: Decodable {
        let fileSystem: [Local]?
        let sourceControl: [Remote]?
    }

    private struct Local: Decodable {
        let path: String
    }

    private struct Remote: Decodable {
        let identity: String
    }

    /// Root manifest must resolve `Plugins/SDK` as a local package.
    public static func validateRoot(dumpJSON: Data) throws -> [ArchitectureFitnessViolation] {
        let dependencies = try decode(dumpJSON).dependencies ?? []
        guard dependencies.contains(where: isSDK) else {
            return [ArchitectureFitnessViolation(
                filePath: "Package.swift",
                reason: "Root manifest must depend on the local Plugins/SDK package (AR-001)"
            )]
        }
        return []
    }

    /// SDK manifest must declare no dependency at all: every plugin build resolves whatever it declares.
    public static func validateSDK(dumpJSON: Data) throws -> [ArchitectureFitnessViolation] {
        (try decode(dumpJSON).dependencies ?? []).map {
            ArchitectureFitnessViolation(
                filePath: sdkManifest,
                reason: "Plugins/SDK must not declare dependency '\(name(of: $0))' (AR-005)"
            )
        }
    }

    /// A plugin manifest may depend only on the local `Plugins/SDK` package, never on the app package.
    public static func validatePlugin(dumpJSON: Data, manifestPath: String) throws -> [ArchitectureFitnessViolation] {
        (try decode(dumpJSON).dependencies ?? []).filter { !isSDK($0) }.map {
            ArchitectureFitnessViolation(
                filePath: manifestPath,
                reason: "Plugin package must depend only on Plugins/SDK, found '\(name(of: $0))' (AR-001)"
            )
        }
    }

    /// The Xcode app project must reference `Plugins/SDK` as a local package, because SwiftPM does not
    /// re-export the products of a dependency through the root package.
    public static func validateXcodeProject(pbxproj: String) -> [ArchitectureFitnessViolation] {
        guard pbxproj.contains("relativePath = ../Plugins/SDK;") else {
            return [ArchitectureFitnessViolation(
                filePath: "XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj",
                reason: "Xcode project must reference the local package ../Plugins/SDK (AR-001)"
            )]
        }
        return []
    }

    private static func decode(_ data: Data) throws -> Dump {
        do {
            return try JSONDecoder().decode(Dump.self, from: data)
        } catch {
            throw DomainError.ioFailure("Failed to decode swift package dump-package JSON: \(error.localizedDescription)")
        }
    }

    private static func isSDK(_ dependency: Dependency) -> Bool {
        dependency.sourceControl == nil
            && (dependency.fileSystem ?? []).contains { $0.path.hasSuffix(sdkPathSuffix) }
    }

    private static func name(of dependency: Dependency) -> String {
        dependency.sourceControl?.first?.identity ?? dependency.fileSystem?.first?.path ?? "unknown"
    }
}
