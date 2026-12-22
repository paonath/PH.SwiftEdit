import Foundation
import SwiftEditFitness
import Testing

/// Change 049 REQ-001 (plugin-sdk-and-distribution): dependency direction `App → Plugins/SDK ← Plugin`.
@Suite("PluginSDKTopologyFitnessTests")
struct PluginSDKTopologyFitnessTests {
    private static var repoRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }

    private static func dump(dependencies: String) -> Data {
        Data("""
        {
          "platforms": [{ "platformName": "macos", "version": "26.0" }],
          "dependencies": [\(dependencies)],
          "targets": []
        }
        """.utf8)
    }

    private static func localDependency(_ path: String) -> String {
        #"{ "fileSystem": [{ "identity": "x", "path": "\#(path)", "productFilter": null }] }"#
    }

    private static let remoteSwiftLog =
        #"{ "sourceControl": [{ "identity": "swift-log", "location": { "remote": [{ "urlString": "https://github.com/apple/swift-log.git" }] } }] }"#

    /// Plugin packages under `Plugins/`, except the SDK itself.
    private static func pluginPackageFolders() throws -> [URL] {
        let plugins = repoRoot.appendingPathComponent("Plugins")
        let entries = try FileManager.default.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil)
        return entries.filter {
            $0.lastPathComponent != "SDK"
                && FileManager.default.fileExists(atPath: $0.appendingPathComponent("Package.swift").path)
        }
    }

    @Test("P1: root resolves Plugins/SDK by path, the SDK has no dependency and plugin packages use only the SDK")
    func p1LiveTopology() throws {
        // GIVEN the root, SDK and plugin package manifests and the Xcode project
        let root = try SwiftPackageDumpRunner.dumpPackageJSON(at: Self.repoRoot)
        let sdk = try SwiftPackageDumpRunner.dumpPackageJSON(at: Self.repoRoot.appendingPathComponent("Plugins/SDK"))
        let pbxproj = try String(
            contentsOf: Self.repoRoot.appendingPathComponent("XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )

        // WHEN the topology validator reads them
        var violations = try PluginSDKTopologyValidator.validateRoot(dumpJSON: root)
        violations += try PluginSDKTopologyValidator.validateSDK(dumpJSON: sdk)
        violations += PluginSDKTopologyValidator.validateXcodeProject(pbxproj: pbxproj)
        for folder in try Self.pluginPackageFolders() {
            let dump = try SwiftPackageDumpRunner.dumpPackageJSON(at: folder)
            violations += try PluginSDKTopologyValidator.validatePlugin(
                dumpJSON: dump,
                manifestPath: "Plugins/\(folder.lastPathComponent)/Package.swift"
            )
        }

        // THEN no violation is reported and protocol and Core are no longer root targets
        let summary = try PackageManifestDumpValidator.validateDumpPackageJSON(root)
        #expect(violations.isEmpty, "\(violations)")
        #expect(!summary.targetNames.contains("SwiftEditPluginProtocol"))
        #expect(!summary.targetNames.contains("SwiftEditPluginCore"))
    }

    @Test("N1: an SDK manifest with an external dependency is reported")
    func n1SDKWithExternalDependency() throws {
        // GIVEN an SDK dump declaring swift-log
        let data = Self.dump(dependencies: Self.remoteSwiftLog)

        // WHEN validating it
        let violations = try PluginSDKTopologyValidator.validateSDK(dumpJSON: data)

        // THEN one violation names the SDK manifest and the dependency
        #expect(violations.count == 1)
        #expect(violations.first?.filePath == "Plugins/SDK/Package.swift")
        #expect(violations.first?.reason.contains("swift-log") == true)
    }

    @Test("N1: a plugin depending on the root package or a remote package is reported")
    func n1PluginWithForbiddenDependency() throws {
        // GIVEN plugin dumps depending on the repository root and on swift-log
        let rootPath = Self.repoRoot.path
        let onRoot = Self.dump(dependencies: Self.localDependency(rootPath))
        let onRemote = Self.dump(dependencies: Self.remoteSwiftLog)

        // WHEN validating them
        let first = try PluginSDKTopologyValidator.validatePlugin(dumpJSON: onRoot, manifestPath: "Plugins/Template/Package.swift")
        let second = try PluginSDKTopologyValidator.validatePlugin(dumpJSON: onRemote, manifestPath: "Plugins/Template/Package.swift")

        // THEN each yields one violation naming the manifest
        #expect(first.count == 1)
        #expect(second.count == 1)
        #expect(first.first?.filePath == "Plugins/Template/Package.swift")
        #expect(second.first?.reason.contains("swift-log") == true)
    }

    @Test("N1: a plugin depending on the local SDK is accepted")
    func n1PluginOnSDKAccepted() throws {
        // GIVEN a plugin dump depending only on Plugins/SDK
        let data = Self.dump(dependencies: Self.localDependency(Self.repoRoot.appendingPathComponent("Plugins/SDK").path))

        // WHEN validating it
        let violations = try PluginSDKTopologyValidator.validatePlugin(dumpJSON: data, manifestPath: "Plugins/Template/Package.swift")

        // THEN nothing is reported
        #expect(violations.isEmpty)
    }

    @Test("N1: a root manifest without the local SDK and a project without its reference are reported")
    func n1RootAndXcodeWithoutSDK() throws {
        // GIVEN a root dump with no local package and a project referencing only ".."
        let root = Self.dump(dependencies: "")
        let pbxproj = "isa = XCLocalSwiftPackageReference;\n\t\t\trelativePath = ..;"

        // WHEN validating them
        let rootViolations = try PluginSDKTopologyValidator.validateRoot(dumpJSON: root)
        let projectViolations = PluginSDKTopologyValidator.validateXcodeProject(pbxproj: pbxproj)

        // THEN each yields one violation
        #expect(rootViolations.count == 1)
        #expect(projectViolations.count == 1)
        #expect(projectViolations.first?.reason.contains("Plugins/SDK") == true)
    }
}
