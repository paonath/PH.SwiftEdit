import Foundation
import SwiftEditFitness
import Testing

@Suite("SizeBudgetEvaluatorTests")
struct SizeBudgetEvaluatorTests {
    @Test("P4: executable within baseline plus 2 percent is within budget")
    func p4WithinTolerance() {
        // GIVEN baseline 8,100,000 bytes and measured 8,200,000 bytes
        // WHEN evaluating with the default 2 percent tolerance
        let result = SizeBudgetEvaluator.evaluate(measured: 8_200_000, baseline: 8_100_000)

        // THEN the result is within budget
        #expect(result == .withinBudget)
    }

    @Test("N3: executable above baseline plus 2 percent reports the overflow in bytes")
    func n3AboveTolerance() {
        // GIVEN baseline 8,100,000 bytes (limit 8,262,000) and measured 8,300,000 bytes
        // WHEN evaluating with the default 2 percent tolerance
        let result = SizeBudgetEvaluator.evaluate(measured: 8_300_000, baseline: 8_100_000)

        // THEN the overflow is 38,000 bytes
        #expect(result == .overflow(bytes: 38_000))
    }

    @Test("N4: baseline without executableBytes or not JSON fails closed", arguments: [
        #"{ "version": "0.1.11" }"#,
        "not json",
        #"{ "version": "0.1.11", "executableBytes": -1 }"#,
    ])
    func n4MalformedBaseline(payload: String) {
        // GIVEN a malformed baseline payload
        // WHEN decoding it
        // THEN decoding throws
        #expect(throws: SizeBudgetError.malformedBaseline) {
            try SizeBaseline.decode(Data(payload.utf8))
        }
    }

    @Test("P4: the committed Scripts/size-baseline.json decodes to a positive executable size")
    func p4CommittedBaselineDecodes() throws {
        // GIVEN the committed baseline file
        let data = try Data(contentsOf: RepoRootLocator.rootURL.appendingPathComponent("Scripts/size-baseline.json"))

        // WHEN decoding it
        let baseline = try SizeBaseline.decode(data)

        // THEN it records a positive executable size
        #expect(baseline.executableBytes > 0)
    }

    @Test("N5: the size budget suite is gated off GitHub CI")
    func n5LocalSuiteIsGated() throws {
        // GIVEN this test file
        let source = try String(contentsOf: URL(fileURLWithPath: #filePath), encoding: .utf8)

        // WHEN locating the local suite declaration
        let declaration = source.components(separatedBy: "\n").first { $0.contains("@Suite(\"SizeBudgetLocalTests\"") } ?? ""

        // THEN it carries the release pipeline gate
        #expect(declaration.contains(CIGateFitness.gateToken))
    }
}

/// Local-only: compares the latest `Scripts/size-report.sh` output with the committed baseline (`TEST-008`).
@Suite("SizeBudgetLocalTests", .enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests && SizeReportFile.exists))
struct SizeBudgetLocalTests {
    @Test("P4/N3: measured Release executable stays within the committed baseline plus tolerance")
    func measuredExecutableWithinBudget() throws {
        // GIVEN the committed baseline and the latest size report
        let baseline = try SizeBaseline.decode(Data(contentsOf: RepoRootLocator.rootURL.appendingPathComponent("Scripts/size-baseline.json")))
        let measured = try SizeReportFile.executableBytes()

        // WHEN evaluating the budget
        let result = SizeBudgetEvaluator.evaluate(measured: measured, baseline: baseline.executableBytes)

        // THEN the executable did not grow beyond the tolerance
        #expect(result == .withinBudget, "Run Scripts/size-report.sh --write-baseline only for an intended size change")
    }
}

enum SizeReportFile {
    static let url = RepoRootLocator.rootURL.appendingPathComponent(".tmp/output/size-report.json")

    static var exists: Bool { FileManager.default.fileExists(atPath: url.path) }

    static func executableBytes() throws -> Int {
        struct Report: Decodable { let current: Measure }
        struct Measure: Decodable { let executableBytes: Int }
        return try JSONDecoder().decode(Report.self, from: Data(contentsOf: url)).current.executableBytes
    }
}
