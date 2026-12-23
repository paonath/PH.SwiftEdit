import Foundation
import Testing

/// Environment gate set by both GitHub workflows (`SWIFTEDIT_RELEASE_PIPELINE=1`) to keep them lean: E2E UI
/// window tests, timing budgets and heavy documents run only locally; functional, golden and every
/// `[Security]` test still run.
enum ReleasePipelineTestGate {
    static let environmentKey = "SWIFTEDIT_RELEASE_PIPELINE"

    static func isReleasePipeline(environment: [String: String] = ProcessInfo.processInfo.environment) -> Bool {
        guard let raw = environment[environmentKey]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else {
            return false
        }
        return raw == "1" || raw == "true" || raw == "yes"
    }

    static var shouldRunE2EUIAndStressTests: Bool {
        !isReleasePipeline()
    }
}

/// Text checks on the two GitHub workflows: exactly one serial lean test pass, bounded and cached.
enum WorkflowTestPolicy {
    static let timeoutLine = "timeout-minutes: 10"
    static let gateLine = "SWIFTEDIT_RELEASE_PIPELINE: \"1\""
    static let fallbackCacheKey = "${{ runner.os }}-spm-"
    static let mainPushCondition = "if: github.event_name == 'push' && github.ref == 'refs/heads/main'"

    /// The workflow's steps, each as its trimmed lines.
    static func steps(of yaml: String) -> [[String]] {
        yaml.components(separatedBy: "\n      - ").dropFirst().map { step in
            step.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.hasPrefix("#") }
        }
    }

    static func violations(in yaml: String, named name: String) -> [String] {
        // Plugin package runs (`--package-path`) are separate packages, not a second root pass.
        let isRootTest: (String) -> Bool = { $0.contains("swift test") && !$0.contains("--package-path") }
        let testSteps = steps(of: yaml).filter { step in step.contains(where: isRootTest) }
        let commands = testSteps.flatMap { $0 }.filter(isRootTest)
        let step = testSteps.first ?? []
        let checks: [(Bool, String)] = [
            (commands == ["run: swift test --no-parallel"], "needs exactly one `swift test --no-parallel` pass"),
            (step.contains(gateLine), "test step needs \(gateLine)"),
            (step.contains(timeoutLine), "test step needs \(timeoutLine)"),
            (yaml.components(separatedBy: "\n").contains { $0.trimmingCharacters(in: .whitespaces) == fallbackCacheKey }, "needs the OS-level cache fallback key"),
        ]
        return checks.filter { !$0.0 }.map { "\(name): \($0.1)" }
    }

    static func yaml(named name: String) throws -> String {
        try String(contentsOf: RepoRootLocator.rootURL.appendingPathComponent(".github/workflows/\(name)"), encoding: .utf8)
    }
}

private enum WorkflowFixtures {
    static func workflow(command: String, gate: String = "          SWIFTEDIT_RELEASE_PIPELINE: \"1\"\n") -> String {
        """
        steps:
              - name: Cache
                with:
                  restore-keys: |
                    ${{ runner.os }}-spm-
              - name: Tests
                timeout-minutes: 10
                env:
        \(gate)        run: \(command)
        """
    }
}

@Suite("ReleasePipelineTestGateTests")
struct ReleasePipelineTestGateTests {

    @Test(
        "P1: ReleasePipelineTestGate enables release mode for truthy values and disables it for falsy or absent values",
        arguments: [
            ("1", true),
            ("true", true),
            ("TRUE", true),
            (" yes ", true),
            ("0", false),
            ("false", false),
            ("no", false),
            ("", false),
        ]
    )
    func p1ReleaseGateParsesEnvironmentValues(value: String, expected: Bool) {
        let env = [ReleasePipelineTestGate.environmentKey: value]
        #expect(ReleasePipelineTestGate.isReleasePipeline(environment: env) == expected)
    }

    @Test("N1: Absent environment variable keeps E2E UI and timing stress tests enabled by default")
    func n1AbsentEnvironmentDefaultsToFullSuite() {
        #expect(ReleasePipelineTestGate.isReleasePipeline(environment: [:]) == false)
    }

    @Test("P1: test.yml and release.yml each run one serial lean pass with timeout and cache fallback", arguments: ["test.yml", "release.yml"])
    func p1WorkflowsRunOneSerialLeanPass(name: String) throws {
        let violations = WorkflowTestPolicy.violations(in: try WorkflowTestPolicy.yaml(named: name), named: name)
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test(
        "N1: a parallel pass, a second pass or an ungated pass fails the workflow check and names the workflow",
        arguments: [
            WorkflowFixtures.workflow(command: "swift test --parallel"),
            WorkflowFixtures.workflow(command: "swift test --no-parallel") + "\n      - run: swift test --no-parallel",
            WorkflowFixtures.workflow(command: "swift test --no-parallel", gate: ""),
        ]
    )
    func n1BadTestPassIsRejected(yaml: String) {
        let violations = WorkflowTestPolicy.violations(in: yaml, named: "fixture.yml")
        #expect(violations.count == 1)
        #expect(violations.first?.hasPrefix("fixture.yml: ") == true)
    }

    @Test("P1: the synthetic compliant workflow passes the check")
    func p1CompliantFixturePasses() {
        let yaml = WorkflowFixtures.workflow(command: "swift test --no-parallel")
        #expect(WorkflowTestPolicy.violations(in: yaml, named: "fixture.yml").isEmpty)
    }

    @Test("P5: release.yml keeps the Release build, cleanup and build-script optimisations")
    func p5ReleaseBuildIsUnchanged() throws {
        let releaseYAML = try WorkflowTestPolicy.yaml(named: "release.yml")
        let buildScript = try String(contentsOf: RepoRootLocator.rootURL.appendingPathComponent("Scripts/build-app.sh"), encoding: .utf8)

        #expect(releaseYAML.contains("./Scripts/build-app.sh --configuration Release --clean --derived-data .tmp/DerivedData"))
        #expect(releaseYAML.contains("rm -rf .tmp"))
        #expect(buildScript.contains("SWIFT_COMPILATION_MODE=wholemodule"))
        #expect(buildScript.contains("SWIFT_OPTIMIZATION_LEVEL=-Osize"))
        #expect(buildScript.contains("DEAD_CODE_STRIPPING=YES"))
        #expect(buildScript.contains("LLVM_LTO=YES_THIN"))
    }

    @Test("N6 [Security]: test.yml builds the bundle only on push to main, after the tests, with read-only permissions")
    func n6BundleBuildIsLimitedToMainPush() throws {
        let yaml = try WorkflowTestPolicy.yaml(named: "test.yml")
        let steps = WorkflowTestPolicy.steps(of: yaml)
        let buildIndex = try #require(steps.firstIndex { $0.contains { $0.contains("build-app.sh --configuration Release") } })
        let testIndex = try #require(steps.firstIndex { $0.contains("run: swift test --no-parallel") })

        #expect(steps[buildIndex].contains(WorkflowTestPolicy.mainPushCondition))
        #expect(testIndex < buildIndex)
        #expect(yaml.contains("permissions:\n  contents: read\n"))
    }

    @Test("N6 [Security]: no production source reads the release pipeline variable")
    func n6SourcesStayIsolated() throws {
        let sources = RepoRootLocator.rootURL.appendingPathComponent("Sources")
        let referencing = try FileManager.default.subpathsOfDirectory(atPath: sources.path)
            .filter { $0.hasSuffix(".swift") }
            .filter { try String(contentsOf: sources.appendingPathComponent($0), encoding: .utf8).contains(ReleasePipelineTestGate.environmentKey) }

        #expect(referencing.isEmpty)
    }

    @Test("N2 [Security]: Security test suites are never gated by ReleasePipelineTestGate")
    func n2SecuritySuitesNeverGatedInRelease() throws {
        let testsDir = RepoRootLocator.rootURL.appendingPathComponent("Tests/SwiftEditTests")
        let securityFiles = [
            "DocumentSecurityQuarantineTests.swift",
            "XcodeAppShellAndPackagingFitnessTests.swift",
            "PerformanceCachingAndSecurityLintTests.swift",
        ]
        for file in securityFiles {
            let source = try String(contentsOf: testsDir.appendingPathComponent(file), encoding: .utf8)
            #expect(!source.contains("ReleasePipelineTestGate"), "\(file) must never be skipped in release")
        }
    }
}
