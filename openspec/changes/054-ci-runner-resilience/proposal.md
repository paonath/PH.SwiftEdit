# Proposal: CI recovery when hosted macOS 26 runners are unavailable

## Why
`test.yml` and `plugins-test.yml` were cancelled three times in about 16 hours (2026-12-22 15:07 and 15:38, 2026-12-23 06:52 UTC) on PR #3 and PR #4 with zero steps run: "The job was not acquired by Runner of type hosted even after multiple attempts" (macOS arm64 capacity). The project targets macOS 26 (`.macOS(.v26)`, deployment target 26.0), so `macos-15` cannot run the tests, and every re-run needs an empty commit because no workflow has a manual trigger (brief `openspec/briefs/brief-ci-runner-resilience.md`).

## What Changes
- Follow-up (2026-12-23, after PR #5): every job that got a runner passed and a clean-clone local run is green (642 + 30 + 2 tests), but CI compiled with Xcode 26.6 (`macos-26` default) while development uses Xcode 27.2, and each plugin pull request queued two macOS jobs; the second was never assigned. The change therefore also pins Xcode through `.xcode-version`, moves to the `xcode-27` image (Xcode 27.2 build 27B52, same as local) and runs all pull request tests in one job.
- `test.yml` and `plugins-test.yml`: `runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}` and a `workflow_dispatch` trigger without inputs.
- New `Scripts/ci/check-macos-runner.sh`: fails with a GitHub `::error::` naming `MACOS_RUNNER` unless the runner is macOS 26 or later on arm64; first step after checkout in both test jobs.
- `release.yml` and `plugins-release.yml` use the literal `runs-on: xcode-27` and gain no manual trigger.
- `.xcode-version` pins Xcode; the guard selects `Xcode_<version>.app` in CI (`DEVELOPER_DIR`) and fails in CI or locally when the active Xcode differs; it runs first in all four workflows and in `Scripts/test-local.sh`.
- `test.yml` also runs the `Plugins/SDK` and `Plugins/Template` tests; `plugins-test.yml` no longer triggers on pull requests.
- Workflow fitness policy for runner selection, manual trigger and guard; README and bundled Help note how to re-run CI and switch runner.

## Capabilities
- MODIFIED: `release-pipeline-and-test-gating` (ADDED REQ-008, REQ-009, REQ-010, REQ-011, REQ-012).

## Impact
- All four workflows, new `.xcode-version`, `Scripts/test-local.sh`, `ReleasePipelineTestGate.swift` (root pass ignores `--package-path` runs), new `Scripts/ci/check-macos-runner.sh`, new `Tests/SwiftEditTests/CIRunnerPolicyFitnessTests.swift`, README and bundled Help.
- No app, SDK or plugin code change; release workflows change runner label and gain the guard step.

## Security Impact
- Workflows with signing secrets never take their runner from a variable (`release.yml`, `plugins-release.yml` pinned; fitness-enforced).
- Test workflows keep `permissions: contents: read`; `workflow_dispatch` has no inputs, so no dispatcher-controlled value reaches a shell.
- The guard turns a wrong runner label into an early explicit failure.

## Metadata
- Owner: Paolo Innocenti
- Domain: ci-release-engineering
- Reviewer: cyber-security-expert
- Branch: bugfix/ci-runner-resilience
- Manual-Steps: manual-steps.md (lang: it)
- Modifies-Specs: release-pipeline-and-test-gating (ADDED REQ-008, REQ-009, REQ-010, REQ-011, REQ-012)
- Constitutional-Rules: [AR-001, AR-005, SEC-005, TEST-001, TEST-008, SDD-001]
- Amends-Constitution: none

## Prerequisites
- Change numbers 050 to 053 are reserved by reasoning `005_plugin-manager-and-app-slimming`.
- Brief: `openspec/briefs/brief-ci-runner-resilience.md`.
