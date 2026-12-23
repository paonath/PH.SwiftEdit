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

## 4. Unit: ManualOperations

- [ ] 4.1 [MANUAL] TASK-054-MANUAL: execute `manual-steps.md` (merge into the PR #3 branch, dispatch Test and Plugins Test, optional `MACOS_RUNNER`, update PR #4) and confirm completion via qa

## 5. Unit: LivingSpecificationReconciliation

- [ ] 5.1 [SYNC] TASK-054-SYNC: Execute /myspec-sync 054-ci-runner-resilience to reconcile delta changes into openspec/specs/release-pipeline-and-test-gating/spec.md
