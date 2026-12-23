# Design: CI recovery when hosted macOS 26 runners are unavailable

## Context
All four workflows hard-code `runs-on: macos-26`. Since 2026-12-22 hosted macOS arm64 capacity left `test.yml` and `plugins-test.yml` unassigned until GitHub cancelled them (zero steps, no logs). The code targets macOS 26, so no older hosted label can run it, and no workflow can be re-run without a new commit.

## Goals / Non-Goals
- Goals: manual re-run of test workflows from the Actions tab; switch the test runner through a repository variable without editing files; fail fast on an unsuitable runner; keep secret-bearing workflows on the pinned hosted label.
- Non-Goals: self-hosted runner setup or runbook; automatic retry or fallback chains; changing the deployment target; installing Xcode on runners.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: module topology unchanged; no target, product or dependency is added. New CI-only file `Scripts/ci/check-macos-runner.sh` (not bundled) and one test file in the existing `SwiftEditTests` target, in the text-policy style of `WorkflowTestPolicy` and `PluginWorkflowPolicy`.
- **AR-005**: no new external package.

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- `SEC-005`: no secret reaches a variable-selected runner; release workflows pinned and fitness-enforced.
- `TEST-001`: policy and guard developed `[RED]`→`[GREEN]`→`[REFACTOR]` with Swift Testing.
- `TEST-008`: CI verification stays available during hosted outages.
- `SDD-001`: traceability across the 6 artifacts.

## Decisions
- **Follow-up evidence (2026-12-23)**: 9 runs since 2026-12-22; 7 jobs cancelled after 15 minutes with zero steps (GitHub's acquisition limit, independent of `timeout-minutes`), 2 `Test` jobs got a runner after about 10 minutes and passed every step. A clean clone of `fe2f472` with the exact workflow commands passes locally (642 lean, 30 SDK, 2 Template). Setup gaps: CI used Xcode 26.6 (`macos-26` default) against local Xcode 27.2; plugin pull requests queued two macOS jobs.
- **Toolchain pin**: `.xcode-version` holds `27.2`. The guard reads it; in CI mode (`GITHUB_ACTIONS=true`) it selects `${SWIFTEDIT_XCODE_APPS_DIR:-/Applications}/Xcode_<v>.app` by appending `DEVELOPER_DIR=…/Contents/Developer` to `GITHUB_ENV` when the app exists; then, in CI and locally, it compares `xcodebuild -version` (override `SWIFTEDIT_RUNNER_XCODE_VERSION`) with the pin and fails on any difference. A runner without `Xcode_<v>.app` passes only if its active Xcode already is the pinned version (self-hosted case).
- **Image**: default label `xcode-27` (GA image, macOS 27, Xcode 27.2 build 27B52 installed as `/Applications/Xcode_27.2.app`, identical to local). Release workflows use the literal `xcode-27`, so the app is built with the tested toolchain.
- **One job per pull request**: `test.yml` runs the root lean pass, then `swift test --package-path Plugins/SDK` and `Plugins/Template` (13 s from a clean clone). `plugins-test.yml` keeps `push` (paths `Plugins/**`) and `workflow_dispatch` only. `WorkflowTestPolicy` counts only root `swift test` runs (no `--package-path`), so REQ-001 still means exactly one serial lean pass.
- **Local parity**: `Scripts/test-local.sh` gains a first `toolchain` step running the guard, so a local run on a different Xcode fails before any test.
- **Shell standard**: the guard is a bash script (`set -euo pipefail`, `IFS=$'\n\t'`) per the repository shell rules.
- **Runner expression**: `runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}` in the `test` job of `test.yml` and `plugins-test.yml`. An unset or empty variable falls back to `xcode-27`. GitHub evaluates `runs-on` before any step, so no secret or shell is involved.
- **Manual trigger**: bare `workflow_dispatch:` (no `inputs`) in both test workflows. The existing `concurrency` group (`github.ref`) and `contents: read` apply unchanged. `plugins-test.yml` path filters do not apply to dispatch, which is intended.
- **Guard script** `Scripts/ci/check-macos-runner.sh` (bash; originally POSIX `sh`): version from `sw_vers -productVersion`, architecture from `uname -m`; test overrides `SWIFTEDIT_RUNNER_OS_VERSION` and `SWIFTEDIT_RUNNER_ARCH`. Passes when the major version is a number >= 26 and the architecture is `arm64`; otherwise prints `::error::Runner is macOS <v> <arch>; tests need macOS 26+ on arm64. Check the MACOS_RUNNER repository variable.` and exits 1. Runs as the step right after `actions/checkout` (checkout works on any runner and the script lives in the repo).
- **Policy** `CIRunnerPolicy` (new `Tests/SwiftEditTests/CIRunnerPolicyFitnessTests.swift`): `testWorkflowViolations(_:name:)` and `releaseWorkflowViolations(_:name:)`, reusing `WorkflowTestPolicy.yaml(named:)` and `PluginWorkflowPolicy.trimmedLines`. Guard order check: the first `run:` line in the job is the guard and appears before any line containing `swift `.
- **Guard tests** run the script through `Process` with `/bin/sh` and the two override variables; cheap, so not gated to local-only.
- **Numbering**: REQ-008..010 and paths P10..P12 / N10..N12 avoid collision with REQ-005..007 and P8/N8/N9 added to the same capability on `feature/app-release-ed25519-signature`.
- **KISS**: one script, one test file, two workflow edits; no reusable workflow or composite action.

## Risks / Trade-offs
- A variable set to another label can be forgotten after the outage → guard prints the label context; runbook says to delete the variable; release workflows are unaffected.
- Dispatch on `plugins-test.yml` runs SDK and Template tests even without plugin changes → acceptable (a few minutes, manual only).
- GitHub may change the outage behaviour → nothing in this design depends on it.

## Migration Plan
1. Add `CIRunnerPolicy` tests and guard tests (RED).
2. Add `Scripts/ci/check-macos-runner.sh`; edit `test.yml` and `plugins-test.yml` (GREEN).
3. Refactor shared helpers; update README and bundled Help.
4. Manual steps: merge into PR #3 branch, dispatch runs, optional `MACOS_RUNNER`, update PR #4.

## Security Review
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-23
- Verdict: approved

## Implementation Notes
- Root suite: 635 → 642 tests (lean and full), zero compiler warnings; `CIRunnerPolicyFitnessTests` runs in CI (not gated), the guard tests spawn `/bin/sh` with the override variables.
- Guard uses `${VAR-default}` (no colon) so an override set to an empty string is honoured and fails, as N12 requires; on the development Mac (macOS 27.3 arm64) the real tools pass.
- Deviation 3.1: `CIRunnerPolicy.releaseWorkflowViolations` was written in the same RED step as the test-workflow policy, so the N11 fixtures never ran against a missing policy; the release workflows needed no change (only a comment, 3.4).
- `WorkflowTestPolicy.steps(of:)` splits on six-space step indentation, so fixtures keep that indentation.
- `shellcheck` is not installed locally; the script is POSIX `sh` with `set -eu` and was exercised by 7 parameterised cases.
- Follow-up (units 4-5): root suite 642 → 649; `CIRunnerPolicyFitnessTests` covers P10-P14 / N10-N14. Clean copy (no `.build`) running the exact `test.yml` steps: guard OK (macOS 27.3 arm64, Xcode 27.2), lean 649, SDK 30, Template 2, all green; `Scripts/test-local.sh`: 6/6 steps green. Guard negative check on the host: `SWIFTEDIT_RUNNER_XCODE_VERSION=26.6` → exit 1 with `::error::` naming `.xcode-version`.
- The guard is now bash (repository shell rules); the harness runs it with `/bin/bash` (3.2 on macOS), so the script avoids bash 4 features.
- `DEVELOPER_DIR` is written to `GITHUB_ENV` only after the version check passes, so a failed guard never leaves a selection behind.
- Bug found while writing N11: the release fixture ends with the guard step without a trailing newline, so the removal pattern drops the final newline.
- The only warning in the clean-copy log is SwiftPM's shared repository cache (`maintenance.lock`), not a compiler warning.

