import Foundation
import Testing

/// Local-only: runs `Scripts/size-report.sh` against temporary `build/` trees (`TEST-008`, `SEC-003`).
@Suite("SizeReportScriptTests", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
struct SizeReportScriptTests {
    @Test("P3: report lists per-module __TEXT, resources, totals and deltas against the previous release")
    func p3ReportWithDelta() throws {
        // GIVEN build/0.1.10 and build/0.1.11 apps, an ignored pre-release and a link map for 0.1.11
        let stage = try SizeReportStage()
        defer { stage.remove() }
        try stage.addApp(version: "0.1.10", resourceBytes: 1_000)
        try stage.addApp(version: "0.1.11-beta1", resourceBytes: 9_000)
        try stage.addApp(version: "0.1.11", resourceBytes: 3_000)
        try SizeReportStage.linkMap.write(to: stage.build.appendingPathComponent("0.1.11/SwiftEdit.app.linkmap"), atomically: true, encoding: .utf8)

        // WHEN the script runs
        let run = try stage.run()

        // THEN it succeeds and writes JSON and Markdown with module weights and deltas
        let report = try JSONDecoder().decode(SizeReportJSON.self, from: Data(contentsOf: stage.out.appendingPathComponent("size-report.json")))
        #expect(run.status == 0, "\(run.stderr)")
        #expect(report.current.version == "0.1.11")
        #expect(report.previous?.version == "0.1.10")
        #expect(report.delta?.resourcesBytes == 2_000)
        #expect(report.current.modules == [.init(name: "SwiftEditUI", textBytes: 0x300), .init(name: "SwiftEditCore", textBytes: 0x200)])
        #expect(FileManager.default.fileExists(atPath: stage.out.appendingPathComponent("size-report.md").path))
    }

    @Test("N2: missing Release app exits non-zero and writes nothing")
    func n2MissingReleaseApp() throws {
        // GIVEN an empty build folder
        let stage = try SizeReportStage()
        defer { stage.remove() }

        // WHEN the script runs
        let run = try stage.run()

        // THEN it fails with a message and the output folder stays empty
        let written = (try? FileManager.default.contentsOfDirectory(atPath: stage.out.path)) ?? []
        #expect(run.status != 0)
        #expect(run.stderr.contains("No Release app"))
        #expect(written.isEmpty)
    }
}

struct SizeReportJSON: Decodable {
    struct Module: Decodable, Equatable {
        let name: String
        let textBytes: Int
    }

    struct Measure: Decodable {
        let version: String
        let executableBytes: Int
        let resourcesBytes: Int
        let modules: [Module]
    }

    struct Delta: Decodable {
        let executableBytes: Int
        let resourcesBytes: Int
    }

    let current: Measure
    let previous: Measure?
    let delta: Delta?
}

struct SizeReportStage {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("swiftedit-size-\(UUID().uuidString)")
    var build: URL { root.appendingPathComponent("build dir") }
    var out: URL { root.appendingPathComponent("out") }

    init() throws {
        try FileManager.default.createDirectory(at: build, withIntermediateDirectories: true)
    }

    /// Stages a fake app whose executable is a real thin Mach-O so `size -m` works.
    func addApp(version: String, resourceBytes: Int) throws {
        let contents = build.appendingPathComponent("\(version)/SwiftEdit.app/Contents")
        let manager = FileManager.default
        try manager.createDirectory(at: contents.appendingPathComponent("MacOS"), withIntermediateDirectories: true)
        try manager.createDirectory(at: contents.appendingPathComponent("Resources"), withIntermediateDirectories: true)
        let products = Bundle(for: SizeReportProductsToken.self).bundleURL.deletingLastPathComponent()
        try manager.copyItem(at: products.appendingPathComponent("SwiftEditPluginHost"), to: contents.appendingPathComponent("MacOS/SwiftEdit"))
        try Data(count: resourceBytes).write(to: contents.appendingPathComponent("Resources/blob.bin"))
    }

    func run() throws -> (status: Int32, stderr: String) {
        let process = Process()
        process.executableURL = RepoRootLocator.rootURL.appendingPathComponent("Scripts/size-report.sh")
        process.arguments = ["--build-root", build.path, "--out", out.path]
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

    static let linkMap = """
    # Path: /tmp/SwiftEdit
    # Arch: arm64
    # Object files:
    [  0] linker synthesized
    [  1] /tmp/obj/SwiftEditCore.o
    [  2] /tmp/obj/libSwiftEditUI.a(Views.o)
    # Sections:
    # Address\tSize    \tSegment\tSection
    0x100000000\t0x00001000\t__TEXT\t__text
    0x100002000\t0x00000100\t__DATA\t__data
    # Symbols:
    # Address\tSize    \tFile  Name
    0x100000000\t0x00000200\t[  1] _coreFunction
    0x100000200\t0x00000300\t[  2] _uiFunction
    0x100002000\t0x00000010\t[  1] _coreData
    """
}

private final class SizeReportProductsToken {}
