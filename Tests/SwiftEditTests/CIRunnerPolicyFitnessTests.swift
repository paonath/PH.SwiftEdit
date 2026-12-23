import Foundation
import Testing

/// Runs `Scripts/ci/check-macos-runner.sh` with the detected OS version, architecture and Xcode overridden.
enum RunnerGuardHarness {
    struct Outcome { let status: Int32; let output: String; let githubEnv: String }

    /// The Xcode version pinned in `.xcode-version`, trimmed.
    static var pinnedXcode: String {
        let url = RepoRootLocator.rootURL.appendingPathComponent(".xcode-version")
        return ((try? String(contentsOf: url, encoding: .utf8)) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// - Parameters:
    ///   - xcode: active Xcode version reported to the guard; `nil` means the pinned version.
    ///   - ciApps: when set, runs in CI mode (`GITHUB_ACTIONS=true`) with this apps folder name created in a
    ///     temp directory; `installPinnedApp` adds `Xcode_<pinned>.app` to it.
    static func run(version: String = "26.2", arch: String = "arm64", xcode: String? = nil,
                    ciMode: Bool = false, installPinnedApp: Bool = false) throws -> Outcome {
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent("runner-guard-\(UUID().uuidString)")
        let apps = temp.appendingPathComponent("Applications")
        let envFile = temp.appendingPathComponent("github_env")
        try FileManager.default.createDirectory(at: apps, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: temp) }
        try Data().write(to: envFile)
        try installPinnedApp ? FileManager.default.createDirectory(
            at: apps.appendingPathComponent("Xcode_\(pinnedXcode).app/Contents/Developer"), withIntermediateDirectories: true) : ()

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/bash")
        process.arguments = [RepoRootLocator.rootURL.appendingPathComponent("Scripts/ci/check-macos-runner.sh").path]
        process.environment = [
            "PATH": "/usr/bin:/bin",
            "SWIFTEDIT_RUNNER_OS_VERSION": version,
            "SWIFTEDIT_RUNNER_ARCH": arch,
            "SWIFTEDIT_RUNNER_XCODE_VERSION": xcode ?? pinnedXcode,
            "SWIFTEDIT_XCODE_APPS_DIR": apps.path,
            "GITHUB_ENV": envFile.path,
            "GITHUB_ACTIONS": ciMode ? "true" : "false",
        ]
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        let written = (try? String(contentsOf: envFile, encoding: .utf8)) ?? ""
        return Outcome(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self), githubEnv: written)
    }

    static func developerDir(appsRootContaining outcome: Outcome) -> Bool {
        outcome.githubEnv.contains("DEVELOPER_DIR=") && outcome.githubEnv.contains("/Xcode_\(pinnedXcode).app/Contents/Developer")
    }
}

/// Runner selection rules (change 054): test workflows can be re-run by hand and moved with the
/// `MACOS_RUNNER` repository variable; workflows that receive signing secrets keep a literal runner.
enum CIRunnerPolicy {
    static let variableRunner = "runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}"
    static let pinnedRunner = "runs-on: xcode-27"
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

    static let sdkTestCommand = "run: swift test --package-path Plugins/SDK"
    static let templateTestCommand = "run: swift test --package-path Plugins/Template"

    /// One macOS job per pull request: test.yml also runs the plugin packages, plugins-test.yml stays off PRs.
    static func pullRequestJobViolations(testYAML: String, pluginsTestYAML: String) -> [String] {
        let testLines = PluginWorkflowPolicy.trimmedLines(testYAML)
        let checks: [(Bool, String)] = [
            (testLines.contains(sdkTestCommand), "test.yml: must also run \(sdkTestCommand)"),
            (testLines.contains(templateTestCommand), "test.yml: must also run \(templateTestCommand)"),
            (!PluginWorkflowPolicy.trimmedLines(pluginsTestYAML).contains { $0.hasPrefix("pull_request") },
             "plugins-test.yml: must not trigger on pull_request (test.yml covers pull requests in one job)"),
        ]
        return checks.filter { !$0.0 }.map(\.1)
    }

    static func releaseWorkflowViolations(_ yaml: String, name: String) -> [String] {
        let checks: [(Bool, String)] = [
            (runsOnLines(yaml) == [pinnedRunner], "must keep the literal \(pinnedRunner)"),
            (!hasManualTrigger(yaml), "must not declare workflow_dispatch"),
            (guardFollowsCheckout(yaml), "must run Scripts/ci/check-macos-runner.sh right after checkout, before swift"),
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
        runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}
        steps:
          - name: Check out repository
            uses: actions/checkout@v7

          - name: Check runner
            run: Scripts/ci/check-macos-runner.sh

          - name: Run tests
            run: swift test --no-parallel
    """
    static let guardStep = "\n      - name: Check runner\n        run: Scripts/ci/check-macos-runner.sh\n"

    static let pluginSteps = """

          - name: Test plugin SDK
            run: swift test --package-path Plugins/SDK

          - name: Test plugin Template
            run: swift test --package-path Plugins/Template
    """
    static let pullRequestTestWorkflow = testWorkflow + pluginSteps

    static let pluginsTestWorkflow = """
    on:
      push:
        paths:
          - "Plugins/**"
      workflow_dispatch:
    """

    /// Root lean pass followed by a plugin package run: still exactly one root `swift test --no-parallel` pass.
    static let leanPassWithPackageRun = """
    steps:
          - name: Cache
            with:
              restore-keys: |
                ${{ runner.os }}-spm-

          - name: Run lean SwiftPM tests
            timeout-minutes: 10
            env:
              SWIFTEDIT_RELEASE_PIPELINE: "1"
            run: swift test --no-parallel

          - name: Test plugin SDK
            run: swift test --package-path Plugins/SDK
    """

    static let releaseWorkflow = """
    on:
      push:
        tags:
          - "v*"
    jobs:
      release:
        runs-on: xcode-27
        steps:
          - name: Check out repository
            uses: actions/checkout@v7

          - name: Check runner
            run: Scripts/ci/check-macos-runner.sh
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
        (CIRunnerFixtures.testWorkflow.replacingOccurrences(of: "${{ vars.MACOS_RUNNER || 'xcode-27' }}", with: "xcode-27"), "must run on"),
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

    @Test("P11: workflows with signing secrets keep the literal xcode-27 runner, no manual trigger and the guard",
          arguments: ["release.yml", "plugins-release.yml"])
    func p11LiveReleaseWorkflows(name: String) throws {
        let yaml = try WorkflowTestPolicy.yaml(named: name)

        let violations = CIRunnerPolicy.releaseWorkflowViolations(yaml, name: name)

        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("N11 [Security]: a variable runner, a manual trigger or a missing guard on a release workflow is reported", arguments: [
        (CIRunnerFixtures.releaseWorkflow.replacingOccurrences(of: "runs-on: xcode-27", with: "runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}"), "literal runs-on: xcode-27"),
        (CIRunnerFixtures.releaseWorkflow.replacingOccurrences(of: String(CIRunnerFixtures.guardStep.dropLast()), with: ""), "check-macos-runner.sh"),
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

    @Test("P13: .xcode-version pins a major.minor Xcode version")
    func p13PinFormat() {
        let pin = RunnerGuardHarness.pinnedXcode

        #expect(pin.range(of: #"^[0-9]+\.[0-9]+(\.[0-9]+)?$"#, options: .regularExpression) != nil, "pin: \(pin)")
    }

    @Test("P13: locally, the pinned Xcode passes the guard without touching GITHUB_ENV")
    func p13LocalPinnedXcodePasses() throws {
        // GIVEN a local run whose active Xcode is the pinned version
        // WHEN the guard runs
        let outcome = try RunnerGuardHarness.run()

        // THEN it exits 0 and selects nothing
        #expect(outcome.status == 0, "\(outcome.output)")
        #expect(outcome.githubEnv.isEmpty)
    }

    @Test("P13: in CI, the guard selects Xcode_<pin>.app through DEVELOPER_DIR")
    func p13CISelectsPinnedXcode() throws {
        // GIVEN a CI runner that has Xcode_<pin>.app, whatever its default Xcode is
        // WHEN the guard runs in CI mode (the override reports the version after selection)
        let outcome = try RunnerGuardHarness.run(ciMode: true, installPinnedApp: true)

        // THEN it exits 0 and exports DEVELOPER_DIR for the following steps
        #expect(outcome.status == 0, "\(outcome.output)")
        #expect(RunnerGuardHarness.developerDir(appsRootContaining: outcome), "\(outcome.githubEnv)")
    }

    @Test("N13: a different active Xcode fails the guard, locally and in CI without the pinned app", arguments: [false, true])
    func n13DifferentXcodeFails(ciMode: Bool) throws {
        // GIVEN an active Xcode 26.6 and no Xcode_<pin>.app
        // WHEN the guard runs
        let outcome = try RunnerGuardHarness.run(xcode: "26.6", ciMode: ciMode)

        // THEN it exits 1, names .xcode-version and selects nothing
        #expect(outcome.status == 1)
        #expect(outcome.output.contains("::error::"))
        #expect(outcome.output.contains(".xcode-version"))
        #expect(!outcome.githubEnv.contains("DEVELOPER_DIR"))
    }

    @Test("P14: one macOS job covers root and plugin tests on pull requests")
    func p14LiveSinglePullRequestJob() throws {
        // GIVEN the live test workflows
        let test = try WorkflowTestPolicy.yaml(named: "test.yml")
        let plugins = try WorkflowTestPolicy.yaml(named: "plugins-test.yml")

        // WHEN the policy reads them
        let violations = CIRunnerPolicy.pullRequestJobViolations(testYAML: test, pluginsTestYAML: plugins)

        // THEN nothing is reported
        #expect(violations.isEmpty, "\(violations)")
    }

    @Test("P14: plugin package runs do not count as a second root lean pass")
    func p14PackageRunsAreNotRootPasses() {
        #expect(WorkflowTestPolicy.violations(in: CIRunnerFixtures.leanPassWithPackageRun, named: "test.yml").isEmpty)
    }

    @Test("N14: a missing plugin suite in test.yml or a pull_request trigger in plugins-test.yml is reported", arguments: [
        (CIRunnerFixtures.pullRequestTestWorkflow.replacingOccurrences(of: "run: swift test --package-path Plugins/SDK", with: "run: echo skipped"),
         CIRunnerFixtures.pluginsTestWorkflow, "Plugins/SDK"),
        (CIRunnerFixtures.pullRequestTestWorkflow.replacingOccurrences(of: "run: swift test --package-path Plugins/Template", with: "run: echo skipped"),
         CIRunnerFixtures.pluginsTestWorkflow, "Plugins/Template"),
        (CIRunnerFixtures.pullRequestTestWorkflow,
         CIRunnerFixtures.pluginsTestWorkflow.replacingOccurrences(of: "on:\n", with: "on:\n  pull_request:\n    paths:\n      - \"Plugins/**\"\n"), "plugins-test.yml"),
    ])
    func n14SecondJobOrMissingSuite(testYAML: String, pluginsYAML: String, expected: String) {
        // GIVEN a compliant pair, and a variant with one rule broken
        let safe = CIRunnerPolicy.pullRequestJobViolations(testYAML: CIRunnerFixtures.pullRequestTestWorkflow,
                                                           pluginsTestYAML: CIRunnerFixtures.pluginsTestWorkflow)

        // WHEN the policy reads the variant
        let violations = CIRunnerPolicy.pullRequestJobViolations(testYAML: testYAML, pluginsTestYAML: pluginsYAML)

        // THEN only the variant is reported, naming the broken rule
        #expect(safe.isEmpty, "\(safe)")
        #expect(violations.count == 1, "\(violations)")
        #expect(violations.first?.contains(expected) == true, "\(violations)")
    }
}
