# Tasks: CI recovery when hosted macOS 26 runners are unavailable

## 1. Unit: RunnerGuard

- [x] 1.1 [RED] TASK-001-RED: write guard tests in `CIRunnerPolicyFitnessTests` running `Scripts/ci/check-macos-runner.sh` with `SWIFTEDIT_RUNNER_OS_VERSION`/`SWIFTEDIT_RUNNER_ARCH` (26.2 arm64 → 0; 15.6 arm64, 26.2 x86_64, empty version → 1 with `::error::` containing `MACOS_RUNNER`); verify they fail (`paths: [P12, N12] · priority: high`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 1.2 [GREEN] TASK-001-GREEN: add executable `Scripts/ci/check-macos-runner.sh` (POSIX `sh`, `set -eu`, `sw_vers -productVersion`, `uname -m`, overrides); verify path tests pass (`paths: [P12, N12]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 1.3 [REFACTOR] TASK-001-REFACTOR: simplify version parsing (major only, numeric check); verify tests stay green and `shellcheck` is clean when available (`paths: [P12, N12]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 1.4 [DOC] TASK-001-DOC: write a concise English script header (purpose, overrides, exit codes) (`paths: [P12, N12]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 2. Unit: TestWorkflowRunnerPolicy

- [x] 2.1 [RED] TASK-002-RED: write `CIRunnerPolicy.testWorkflowViolations` tests (live `test.yml`/`plugins-test.yml`: dispatch, variable runner, `contents: read`, guard right after checkout and before `swift`; fixtures: no dispatch, literal runner, dispatch `inputs:`, missing guard); verify they fail (`paths: [P10, N10, P12] · priority: high`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 2.2 [GREEN] TASK-002-GREEN: edit `test.yml` and `plugins-test.yml` (`workflow_dispatch:`, `runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}`, guard step after checkout); verify path tests and `ReleasePipelineTestGateTests`/`PluginWorkflowFitnessTests` pass (`paths: [P10, N10, P12]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 2.3 [REFACTOR] TASK-002-REFACTOR: reuse `WorkflowTestPolicy.yaml(named:)` and `PluginWorkflowPolicy.trimmedLines`; verify root suite stays green (`paths: [P10, N10]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 2.4 [DOC] TASK-002-DOC: write concise English workflow comments (why the variable, why no inputs) and a README plus bundled Help note on re-running CI and `MACOS_RUNNER` (`paths: [P10, N10]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 3. Unit: ReleaseWorkflowRunnerPinning

- [x] 3.1 [RED] TASK-003-RED: write `CIRunnerPolicy.releaseWorkflowViolations` tests (live `release.yml`/`plugins-release.yml` pass; fixtures with `runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}` or `workflow_dispatch:` reported); verify the fixture assertions fail before the policy exists (`paths: [P11, N11] · tags: security · priority: critical`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 3.2 [GREEN] TASK-003-GREEN: implement the release policy; release workflows unchanged; verify path tests pass (`paths: [P11, N11]`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 3.3 [REFACTOR] TASK-003-REFACTOR: share the `runs-on` line extraction between both policies; verify tests stay green (`paths: [P11, N11]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 3.4 [DOC] TASK-003-DOC: write a concise English comment in `release.yml` and `plugins-release.yml` on why `runs-on` stays literal (`paths: [P11, N11]`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]

## 4. Unit: XcodeToolchainParity

- [x] 4.1 [RED] TASK-004-RED: write guard tests for `.xcode-version` (local match → 0; local 26.6 → 1 naming `.xcode-version`; CI mode with temp `Xcode_<pin>.app` → 0 and `DEVELOPER_DIR` in temp `GITHUB_ENV`; CI mode without the app and active 26.6 → 1, no `DEVELOPER_DIR`) plus policy checks (pin format, guard after checkout in all four workflows); verify they fail (`paths: [P13, N13] · priority: critical`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 4.2 [GREEN] TASK-004-GREEN: add `.xcode-version` (`27.2`), rewrite the guard in bash with Xcode selection and comparison, run it first in `release.yml` and `plugins-release.yml` and in `Scripts/test-local.sh`; switch labels to `xcode-27`; verify path tests pass (`paths: [P13, N13]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 4.3 [REFACTOR] TASK-004-REFACTOR: keep the guard to one readable flow (detect, select, compare); verify all guard tests stay green (`paths: [P13, N13]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 4.4 [DOC] TASK-004-DOC: update the guard and `test-local.sh` headers and the README/Help CI note (pinned Xcode, `xcode-27`, how to bump `.xcode-version`) (`paths: [P13, N13]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 5. Unit: SinglePullRequestJob

- [x] 5.1 [RED] TASK-005-RED: write policy tests (live `test.yml` runs SDK and Template steps, live `plugins-test.yml` has no `pull_request`; fixtures for each missing step and for a `pull_request` trigger) and a `WorkflowTestPolicy` case where `--package-path` runs do not count as root passes; verify they fail (`paths: [P14, N14] · priority: high`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 5.2 [GREEN] TASK-005-GREEN: add the SDK and Template steps to `test.yml`, drop `pull_request` from `plugins-test.yml`, make `WorkflowTestPolicy` ignore `--package-path` runs; verify path tests and existing workflow tests pass (`paths: [P14, N14]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 5.3 [REFACTOR] TASK-005-REFACTOR: refactor; verify root suite stays green and a clean-clone run of the workflow commands passes (`paths: [P14, N14]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 5.4 [DOC] TASK-005-DOC: write concise English workflow comments (why one job per pull request) (`paths: [P14, N14]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 6. Unit: ManualOperations

- [ ] 6.1 [MANUAL] TASK-054-MANUAL: execute `manual-steps.md` (merge into the PR #3 branch, dispatch Test and Plugins Test, optional `MACOS_RUNNER`, update PR #4) and confirm completion via qa

## 7. Unit: LivingSpecificationReconciliation

- [ ] 7.1 [SYNC] TASK-054-SYNC: Execute /myspec-sync 054-ci-runner-resilience to reconcile delta changes into openspec/specs/release-pipeline-and-test-gating/spec.md
