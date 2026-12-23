# Test Plan: CI recovery when hosted macOS 26 runners are unavailable

## 1. Path Coverage Matrix

| Unit | Positive | Negative | Test |
| :--- | :--- | :--- | :--- |
| TestWorkflowRunnerPolicy | P10 | N10 | `CIRunnerPolicyFitnessTests` (root, CI) |
| ReleaseWorkflowRunnerPinning | P11 | N11 (security) | `CIRunnerPolicyFitnessTests` (root, CI) |
| RunnerGuard | P12 | N12 | `CIRunnerPolicyFitnessTests` (root, CI; spawns `/bin/bash`) |
| XcodeToolchainParity | P13 | N13 | `CIRunnerPolicyFitnessTests` (root, CI; temp `GITHUB_ENV` and apps folder) |
| SinglePullRequestJob | P14 | N14 | `CIRunnerPolicyFitnessTests`, `ReleasePipelineTestGateTests` (root, CI) |

## 2. Test Automation Strategy & Commands
- Rules: `TEST-001`, `TEST-008`, `SEC-005`
- Targeted: `swift test --filter CIRunnerPolicyFitnessTests`
- Regression: `swift test --filter "ReleasePipelineTestGateTests|PluginWorkflowFitnessTests"`; full lean pass `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel`.
- YAML sanity: `ruby -ryaml -e 'YAML.load_file(ARGV[0])'` on both edited workflows; `shellcheck Scripts/ci/check-macos-runner.sh` when available.

## 3. Testability Seams & Test Doubles
- Workflow policy: pure functions over YAML text; live files for P paths, inline fixture strings for N paths.
- Guard: environment overrides `SWIFTEDIT_RUNNER_OS_VERSION`, `SWIFTEDIT_RUNNER_ARCH` and `SWIFTEDIT_RUNNER_XCODE_VERSION` replace `sw_vers`, `uname` and `xcodebuild`; `SWIFTEDIT_XCODE_APPS_DIR` and `GITHUB_ENV` point at temp paths; no mocks.
- Parity check: a clean clone of the pull request head with the exact workflow commands (lean root, SDK, Template) before pushing.

## 4. AI-Readiness Verification
- Every requirement (REQ-008..012) maps to one P and one N scenario and one test unit; tasks cite constitution rules; no secret values in tests or fixtures.
