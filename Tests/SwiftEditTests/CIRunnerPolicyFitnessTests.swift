import Foundation
import Testing

/// Runs `Scripts/ci/check-macos-runner.sh` with the detected OS version and architecture overridden.
enum RunnerGuardHarness {
    struct Outcome { let status: Int32; let output: String }

    static func run(version: String, arch: String) throws -> Outcome {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [RepoRootLocator.rootURL.appendingPathComponent("Scripts/ci/check-macos-runner.sh").path]
        process.environment = ["PATH": "/usr/bin:/bin", "SWIFTEDIT_RUNNER_OS_VERSION": version, "SWIFTEDIT_RUNNER_ARCH": arch]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        return Outcome(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
    }
}

/// Runner selection rules (change 054): test workflows can be re-run by hand and moved with the
/// `MACOS_RUNNER` repository variable; workflows that receive signing secrets keep a literal runner.
enum CIRunnerPolicy {
    static let variableRunner = "runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}"
    static let pinnedRunner = "runs-on: macos-26"
    static let guardCommand = "run: Scripts/ci/check-macos-runner.sh"

    static func runsOnLines(_ yaml: String) -> [String] {
        PluginWorkflowPolicy.trimmedLines(yaml).filter { $0.hasPrefix("runs-on:") }
    }

    static func hasManualTrigger(_ yaml: String) -> Bool {
        PluginWorkflowPolicy.trimmedLines(yaml).contains { $0.hasPrefix("workflow_dispatch") }
    }

    /// The guard must be the step right after checkout and come before any step that runs `swift`.
    static func guardFollowsCheckout(_ yaml: String) -> Bool {
        let steps = WorkflowTestPolicy.steps(of: yaml)
        let checkout = steps.firstIndex { $0.contains { $0.hasPrefix("uses: actions/checkout@") } }
        let guardStep = steps.firstIndex { $0.contains(guardCommand) }
        let firstSwift = steps.firstIndex { $0.contains { $0.contains("swift ") } } ?? steps.endIndex
        guard let checkout, let guardStep else { return false }
        return guardStep == checkout + 1 && guardStep < firstSwift
    }

    static func testWorkflowViolations(_ yaml: String, name: String) -> [String] {
        let lines = PluginWorkflowPolicy.trimmedLines(yaml)
        let checks: [(Bool, String)] = [
            (hasManualTrigger(yaml), "needs a workflow_dispatch trigger"),
            (!lines.contains("inputs:"), "workflow_dispatch must not declare inputs"),
            (runsOnLines(yaml) == [variableRunner], "must run on \(variableRunner)"),
            (lines.contains("contents: read"), "must keep contents: read"),
            (guardFollowsCheckout(yaml), "must run Scripts/ci/check-macos-runner.sh right after checkout, before swift"),
        ]
        return checks.filter { !$0.0 }.map { "\(name): \($0.1)" }
    }

    static func releaseWorkflowViolations(_ yaml: String, name: String) -> [String] {
        let checks: [(Bool, String)] = [
            (runsOnLines(yaml) == [pinnedRunner], "must keep the literal \(pinnedRunner)"),
            (!hasManualTrigger(yaml), "must not declare workflow_dispatch"),
        ]
        return checks.filter { !$0.0 }.map { "\(name): \($0.1)" }
    }
}

/// Minimal workflow texts for the negative paths; indentation matches WorkflowTestPolicy.steps(of:).
enum CIRunnerFixtures {
    static let testWorkflow = """
    on:
      pull_request:
      workflow_dispatch:
    permissions:
      contents: read
    jobs:
      test:
        runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}
        steps:
          - name: Check out repository
            uses: actions/checkout@v7

          - name: Check runner
            run: Scripts/ci/check-macos-runner.sh

          - name: Run tests
            run: swift test --no-parallel
    """
    static let guardStep = "\n      - name: Check runner\n        run: Scripts/ci/check-macos-runner.sh\n"

    static let releaseWorkflow = """
    on:
      push:
        tags:
          - "v*"
    jobs:
      release:
        runs-on: macos-26
        steps:
          - name: Check out repository
            uses: actions/checkout@v7
    """
}

@Suite("CIRunnerPolicyFitnessTests")
struct CIRunnerPolicyFitnessTests {
    @Test("P12: a macOS 26 or later arm64 runner passes the guard", arguments: ["26.0", "26.2", "27.1"])
    func p12GuardAcceptsMacOS26Arm64(version: String) throws {
        // GIVEN a detected macOS version of 26 or later on arm64
        // WHEN the guard runs
        let outcome = try RunnerGuardHarness.run(version: version, arch: "arm64")

        // THEN it exits 0 without an error annotation
        #expect(outcome.status == 0, "\(outcome.output)")
        #expect(!outcome.output.contains("::error::"))
    }

    @Test("N12: an older macOS, an Intel runner or an unknown version fails the guard naming MACOS_RUNNER", arguments: [
        ("15.6", "arm64"), ("26.2", "x86_64"), ("", "arm64"), ("abc", "arm64"),
    ])
    func n12GuardRejectsUnsuitableRunner(version: String, arch: String) throws {
        // GIVEN an unsuitable runner
        // WHEN the guard runs
        let outcome = try RunnerGuardHarness.run(version: version, arch: arch)

        // THEN it exits 1 with a GitHub error annotation naming the repository variable
        #expect(outcome.status == 1)
        #expect(outcome.output.contains("::error::"))
        #expect(outcome.output.contains("MACOS_RUNNER"))
    }

    @Test("P10: test workflows can be re-run by hand, follow MACOS_RUNNER and run the guard first",
          arguments: ["test.yml", "plugins-test.yml"])
    func p10LiveTestWorkflows(name: String) throws {
        // GIVEN a live test workflow
        let yaml = try WorkflowTestPolicy.yaml(named: name)

        // WHEN the runner policy reads it
        let violations = CIRunnerPolicy.testWorkflowViolations(yaml, name: name)

        // THEN nothing is reported
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("P10: the compliant fixture passes the test workflow policy")
    func p10CompliantFixture() {
        #expect(CIRunnerPolicy.testWorkflowViolations(CIRunnerFixtures.testWorkflow, name: "fixture").isEmpty)
    }

    @Test("N10: a test workflow that cannot be re-run, moved or guarded is reported", arguments: [
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: "  workflow_dispatch:\n", with: ""), "workflow_dispatch trigger"),
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: "${{ vars.MACOS_RUNNER || 'macos-26' }}", with: "macos-26"), "must run on"),
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: "  workflow_dispatch:\n", with: "  workflow_dispatch:\n    inputs:\n      ref:\n        type: string\n"), "must not declare inputs"),
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: CIRunnerFixtures.guardStep, with: ""), "check-macos-runner.sh"),
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: "contents: read", with: "contents: write"), "contents: read"),
    ])
    func n10NonRecoverableTestWorkflow(yaml: String, expected: String) {
        // GIVEN an unsafe or non-recoverable variant
        // WHEN the policy reads it
        let violations = CIRunnerPolicy.testWorkflowViolations(yaml, name: "test.yml")

        // THEN exactly one violation names the workflow and the broken rule
        #expect(violations.count == 1, "\(violations)")
        #expect(violations.first?.hasPrefix("test.yml: ") == true)
        #expect(violations.first?.contains(expected) == true, "\(violations)")
    }

    @Test("P11: workflows with signing secrets keep the literal macos-26 runner and no manual trigger",
          arguments: ["release.yml", "plugins-release.yml"])
    func p11LiveReleaseWorkflows(name: String) throws {
        let yaml = try WorkflowTestPolicy.yaml(named: name)

        let violations = CIRunnerPolicy.releaseWorkflowViolations(yaml, name: name)

        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("N11 [Security]: a variable runner or a manual trigger on a release workflow is reported", arguments: [
        (CIRunnerFixtures.releaseWorkflow.replacingOccurrences(of: "runs-on: macos-26", with: "runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}"), "literal runs-on: macos-26"),
        (CIRunnerFixtures.releaseWorkflow.replacingOccurrences(of: "on:\n", with: "on:\n  workflow_dispatch:\n"), "workflow_dispatch"),
    ])
    func n11UnsafeReleaseWorkflow(yaml: String, expected: String) {
        // GIVEN a release workflow whose runner a variable could choose, or that can be dispatched by hand
        let safe = CIRunnerPolicy.releaseWorkflowViolations(CIRunnerFixtures.releaseWorkflow, name: "release.yml")

        // WHEN the policy reads it
        let violations = CIRunnerPolicy.releaseWorkflowViolations(yaml, name: "release.yml")

        // THEN only the unsafe variant is reported
        #expect(safe.isEmpty, "\(safe)")
        #expect(violations.count == 1, "\(violations)")
        #expect(violations.first?.contains(expected) == true, "\(violations)")
    }
}
