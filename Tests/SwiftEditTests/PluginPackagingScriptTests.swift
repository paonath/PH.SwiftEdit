import Foundation
import Testing

/// Local-only: runs `Plugins/Scripts/package-plugin.sh` against the Template and temporary plugin folders
/// (change 049 REQ-004, `SEC-003`, `TEST-008`). It builds a Release dylib and calls `codesign`, so CI skips it.
@Suite("PluginPackagingScriptTests", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
struct PluginPackagingScriptTests {
    @Test("P5: the Template library is packaged with an ad-hoc signed dylib, checksum and metadata")
    func p5LibraryPackaged() throws {
        // GIVEN the Template plugin and an empty output folder
        let stage = try PackagingStage()
        defer { stage.remove() }
        let template = RepoRootLocator.rootURL.appendingPathComponent("Plugins/Template")
        let before = try PackagingStage.listing(of: template)

        // WHEN the script packages it with matching expectations
        let run = try stage.run([template.path, "--expect-id", "it.ph.template", "--expect-version", "0.1.0"])

        // THEN the zip holds only the manifest and the signed dylib, the checksum matches and the Template is untouched
        let zip = stage.out.appendingPathComponent("it.ph.template-0.1.0.zip")
        #expect(run.status == 0, "\(run.stderr)")
        #expect(try PackagingStage.zipEntries(zip) == ["libTemplatePlugin.dylib", "manifest.json"])
        #expect(try PackagingStage.checksumMatches(zip))
        #expect(try PackagingStage.dylibIsSigned(zip, stage: stage))
        let metadata = try PackagingStage.metadata(stage.out.appendingPathComponent("it.ph.template-0.1.0.json"))
        #expect(metadata["file"] as? String == "it.ph.template-0.1.0.zip")
        #expect(metadata["kind"] as? String == "library")
        #expect((metadata["sha256"] as? String)?.count == 64)
        #expect(metadata["entry"] == nil)
        #expect(try PackagingStage.listing(of: template) == before)
    }

    @Test("P5: an asset pack is packaged with its resources and no code")
    func p5AssetPackPackaged() throws {
        // GIVEN an asset plugin with resources/font.otf and a LICENSE
        let stage = try PackagingStage()
        defer { stage.remove() }
        let plugin = try stage.assetPlugin()
        try Data("OFL".utf8).write(to: plugin.appendingPathComponent("LICENSE"))

        // WHEN the script packages it
        let run = try stage.run([plugin.path])

        // THEN the zip holds the manifest, the license and the resources only
        let zip = stage.out.appendingPathComponent("it.ph.font.sample-1.0.0.zip")
        #expect(run.status == 0, "\(run.stderr)")
        #expect(try PackagingStage.zipEntries(zip) == ["LICENSE", "manifest.json", "resources/", "resources/font.otf"])
        #expect(try PackagingStage.checksumMatches(zip))
    }

    @Test("P5: a relative --out path is resolved from the working directory")
    func p5RelativeOutPath() throws {
        // GIVEN an asset plugin and a relative output folder name
        let stage = try PackagingStage()
        defer { stage.remove() }
        let plugin = try stage.assetPlugin()

        // WHEN the script runs from the stage root with --out relative
        let run = try stage.run([plugin.path], out: "relative out", workingDirectory: stage.root)

        // THEN the zip and its checksum land in that folder
        let zip = stage.root.appendingPathComponent("relative out/it.ph.font.sample-1.0.0.zip")
        #expect(run.status == 0, "\(run.stderr)")
        #expect(try PackagingStage.checksumMatches(zip))
    }

    @Test("N5: id mismatch, symlink and missing manifest exit non-zero and write nothing outside the output folder")
    func n5UnsafeInputRefused() throws {
        // GIVEN the Template with a wrong expected id, an asset plugin with a symlink, and an empty folder
        let stage = try PackagingStage()
        defer { stage.remove() }
        let template = RepoRootLocator.rootURL.appendingPathComponent("Plugins/Template")
        let linked = try stage.assetPlugin(named: "linked")
        try FileManager.default.createSymbolicLink(
            at: linked.appendingPathComponent("resources/key"),
            withDestinationURL: URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent(".ssh")
        )
        let empty = stage.root.appendingPathComponent("empty")
        try FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
        let linkedBefore = try PackagingStage.listing(of: linked)

        // WHEN the script runs for each
        let mismatch = try stage.run([template.path, "--expect-id", "it.ph.other"])
        let symlink = try stage.run([linked.path])
        let missing = try stage.run([empty.path])

        // THEN each fails with a reason, no zip exists and the inputs are unchanged
        #expect(mismatch.status == 1 && mismatch.stderr.contains("id"))
        #expect(symlink.status == 1 && symlink.stderr.contains("symbolic link"))
        #expect(missing.status == 1 && missing.stderr.contains("manifest.json"))
        let zips = (try? FileManager.default.contentsOfDirectory(atPath: stage.out.path))?.filter { $0.hasSuffix(".zip") } ?? []
        #expect(zips.isEmpty)
        #expect(try PackagingStage.listing(of: linked) == linkedBefore)
        #expect(try FileManager.default.contentsOfDirectory(atPath: empty.path).isEmpty)
    }

    @Test("N5: unknown option exits with usage code 2")
    func n5Usage() throws {
        let stage = try PackagingStage()
        defer { stage.remove() }

        #expect(try stage.run(["--bogus"]).status == 2)
    }
}

/// Temporary root with an output folder and plugin fixtures; removed after each test.
struct PackagingStage {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftedit-package-\(UUID().uuidString)")
    var out: URL { root.appendingPathComponent("out dir") }

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    func assetPlugin(named name: String = "asset") throws -> URL {
        let folder = root.appendingPathComponent(name)
        try FileManager.default.createDirectory(at: folder.appendingPathComponent("resources"), withIntermediateDirectories: true)
        try Data("""
        {"schemaVersion":1,"id":"it.ph.font.sample","name":"Sample","version":"1.0.0","kind":"assets",
         "protocolVersion":{"min":1,"max":1},"capabilities":[]}
        """.utf8).write(to: folder.appendingPathComponent("manifest.json"))
        try Data("font".utf8).write(to: folder.appendingPathComponent("resources/font.otf"))
        return folder
    }

    func run(_ arguments: [String], out: String? = nil, workingDirectory: URL? = nil) throws -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = RepoRootLocator.rootURL.appendingPathComponent("Plugins/Scripts/package-plugin.sh")
        process.arguments = arguments + ["--out", out ?? self.out.path]
        if let workingDirectory { process.currentDirectoryURL = workingDirectory }
        let errors = Pipe()
        process.standardOutput = Pipe()
        process.standardError = errors
        try process.run()
        let data = errors.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
    }

    static func listing(of folder: URL) throws -> [String] {
        try FileManager.default.subpathsOfDirectory(atPath: folder.path).filter { !$0.hasPrefix(".build") }.sorted()
    }

    static func zipEntries(_ zip: URL) throws -> [String] {
        try tool("/usr/bin/zipinfo", ["-1", zip.path]).split(separator: "\n").map(String.init).sorted()
    }

    static func checksumMatches(_ zip: URL) throws -> Bool {
        let recorded = try String(contentsOf: zip.appendingPathExtension("sha256"), encoding: .utf8).prefix(64)
        let actual = try tool("/usr/bin/shasum", ["-a", "256", zip.path]).prefix(64)
        return recorded == actual
    }

    static func dylibIsSigned(_ zip: URL, stage: PackagingStage) throws -> Bool {
        let unpacked = stage.root.appendingPathComponent("unpacked")
        _ = try tool("/usr/bin/ditto", ["-x", "-k", zip.path, unpacked.path])
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
        process.arguments = ["--verify", unpacked.appendingPathComponent("libTemplatePlugin.dylib").path]
        process.standardError = Pipe()
        try process.run()
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    static func metadata(_ url: URL) throws -> [String: Any] {
        try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any] ?? [:]
    }

    private static func tool(_ path: String, _ arguments: [String]) throws -> String {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return String(decoding: data, as: UTF8.self)
    }
}
