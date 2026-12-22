import Foundation
import Testing

/// Local-only: runs `Scripts/test-local.sh` with injected steps (change 049 REQ-007, `TEST-008`).
///
/// The default steps run this very suite, so the tests always inject their own steps through
/// `SWIFTEDIT_TEST_LOCAL_STEPS`; the real run is part of the release checklist.
@Suite("TestLocalScriptTests", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests))
struct TestLocalScriptTests {
    private static func run(steps: String, results: URL) throws -> (status: Int32, stdout: String) {
        let process = Process()
        process.executableURL = RepoRootLocator.rootURL.appendingPathComponent("Scripts/test-local.sh")
        process.arguments = ["--results", results.path]
        var environment = ProcessInfo.processInfo.environment
        environment["SWIFTEDIT_TEST_LOCAL_STEPS"] = steps
        process.environment = environment
        let output = Pipe()
        process.standardOutput = output
        process.standardError = Pipe()
        try process.run()
        let data = output.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return (process.terminationStatus, String(decoding: data, as: UTF8.self))
    }

    private static func temporaryResults() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("swiftedit-test-local-\(UUID().uuidString)/results dir")
    }

    @Test("P9: all steps pass and the summary lists each one as passed")
    func p9AllStepsPass() throws {
        // GIVEN two passing steps
        let results = Self.temporaryResults()
        defer { try? FileManager.default.removeItem(at: results.deletingLastPathComponent()) }

        // WHEN the script runs
        let run = try Self.run(steps: "first\ttrue\nsecond\techo second-output", results: results)

        // THEN it exits 0, the summary lists both and each step has its log
        let summary = try String(contentsOf: results.appendingPathComponent("summary.txt"), encoding: .utf8)
        #expect(run.status == 0)
        #expect(summary == "PASS first\nPASS second\n")
        #expect(try String(contentsOf: results.appendingPathComponent("second.log"), encoding: .utf8).contains("second-output"))
    }

    @Test("N9: a failing step stops the run with its exit code and is named in the summary")
    func n9FailurePropagates() throws {
        // GIVEN a step exiting 3 between two passing steps
        let results = Self.temporaryResults()
        defer { try? FileManager.default.removeItem(at: results.deletingLastPathComponent()) }

        // WHEN the script runs
        let run = try Self.run(steps: "first\ttrue\nbroken\texit 3\nlast\ttrue", results: results)

        // THEN it exits 3, names the step and never runs the last one
        let summary = try String(contentsOf: results.appendingPathComponent("summary.txt"), encoding: .utf8)
        #expect(run.status == 3)
        #expect(summary == "PASS first\nFAIL broken (exit 3)\n")
        #expect(run.stdout.contains("broken"))
        #expect(!FileManager.default.fileExists(atPath: results.appendingPathComponent("last.log").path))
    }

    @Test("N9: a malformed step list or unknown option is a usage error")
    func n9Usage() throws {
        let results = Self.temporaryResults()
        defer { try? FileManager.default.removeItem(at: results.deletingLastPathComponent()) }

        #expect(try Self.run(steps: "no-tab-here", results: results).status == 2)
        #expect(try Self.run(steps: "bad name\ttrue", results: results).status == 2)
    }
}
