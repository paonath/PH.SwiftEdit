# Test Plan: CI recovery when hosted macOS 26 runners are unavailable

## 1. Path Coverage Matrix

| Unit | Positive | Negative | Test |
| :--- | :--- | :--- | :--- |
| TestWorkflowRunnerPolicy | P10 | N10 | `CIRunnerPolicyFitnessTests` (root, CI) |
| ReleaseWorkflowRunnerPinning | P11 | N11 (security) | `CIRunnerPolicyFitnessTests` (root, CI) |
| RunnerGuard | P12 | N12 | `CIRunnerPolicyFitnessTests` (root, CI; spawns `/bin/sh`) |

## 2. Test Automation Strategy & Commands
- Rules: `TEST-001`, `TEST-008`, `SEC-005`
- Targeted: `swift test --filter CIRunnerPolicyFitnessTests`
- Regression: `swift test --filter "ReleasePipelineTestGateTests|PluginWorkflowFitnessTests"`; full lean pass `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel`.
- YAML sanity: `ruby -ryaml -e 'YAML.load_file(ARGV[0])'` on both edited workflows; `shellcheck Scripts/ci/check-macos-runner.sh` when available.

## 3. Testability Seams & Test Doubles
- Workflow policy: pure functions over YAML text; live files for P paths, inline fixture strings for N paths.
- Guard: environment overrides `SWIFTEDIT_RUNNER_OS_VERSION` and `SWIFTEDIT_RUNNER_ARCH` replace `sw_vers` and `uname`; no mocks.

## 4. AI-Readiness Verification
- Every requirement (REQ-008..010) maps to one P and one N scenario and one test unit; tasks cite constitution rules; no secret values in tests or fixtures.
