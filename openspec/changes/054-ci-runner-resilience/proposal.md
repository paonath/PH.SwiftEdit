# Proposal: CI recovery when hosted macOS 26 runners are unavailable

## Why
`test.yml` and `plugins-test.yml` were cancelled three times in about 16 hours (2026-12-22 15:07 and 15:38, 2026-12-23 06:52 UTC) on PR #3 and PR #4 with zero steps run: "The job was not acquired by Runner of type hosted even after multiple attempts" (macOS arm64 capacity). The project targets macOS 26 (`.macOS(.v26)`, deployment target 26.0), so `macos-15` cannot run the tests, and every re-run needs an empty commit because no workflow has a manual trigger (brief `openspec/briefs/brief-ci-runner-resilience.md`).

## What Changes
- `test.yml` and `plugins-test.yml`: `runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}` and a `workflow_dispatch` trigger without inputs.
- New `Scripts/ci/check-macos-runner.sh`: fails with a GitHub `::error::` naming `MACOS_RUNNER` unless the runner is macOS 26 or later on arm64; first step after checkout in both test jobs.
- `release.yml` and `plugins-release.yml` keep the literal `runs-on: macos-26` and gain no manual trigger.
- Workflow fitness policy for runner selection, manual trigger and guard; README and bundled Help note how to re-run CI and switch runner.

## Capabilities
- MODIFIED: `release-pipeline-and-test-gating` (ADDED REQ-008, REQ-009, REQ-010).

## Impact
- `.github/workflows/test.yml`, `.github/workflows/plugins-test.yml`, new `Scripts/ci/check-macos-runner.sh`, new `Tests/SwiftEditTests/CIRunnerPolicyFitnessTests.swift`, README and bundled Help.
- No app, SDK or plugin code change; release workflows unchanged.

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
- Modifies-Specs: release-pipeline-and-test-gating (ADDED REQ-008, REQ-009, REQ-010)
- Constitutional-Rules: [AR-001, AR-005, SEC-005, TEST-001, TEST-008, SDD-001]
- Amends-Constitution: none

## Prerequisites
- Change numbers 050 to 053 are reserved by reasoning `005_plugin-manager-and-app-slimming`.
- Brief: `openspec/briefs/brief-ci-runner-resilience.md`.
