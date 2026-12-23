---
slug: "ci-runner-resilience"
change_id: "054-ci-runner-resilience"  # 050-053 reserved by reasoning 005
branch: "bugfix/ci-runner-resilience (from feature/plugins-sdk-layout-and-distribution; PR into that branch)"
modifies_specs: ["release-pipeline-and-test-gating"]
adds_capabilities: []
constitution_amendment: "none"
experts: ["shell-expert", "cyber-security-expert", "test-quality-auditor"]
manual_steps_language: "it"
---

# Brief: CI Recovery When Hosted macOS 26 Runners Are Unavailable

## Context
- PR #3 (`feature/plugins-sdk-layout-and-distribution`) and PR #4 (`feature/app-release-ed25519-signature`): `test.yml` and `plugins-test.yml` were cancelled on 2026-12-22 15:07, 15:38 and 2026-12-23 06:52 UTC with zero steps run. Annotation: "The job was not acquired by Runner of type hosted even after multiple attempts", plus "capacity constraints, jobs targeting macOS arm64 runners". No step logs exist. On 2026-12-14 the same `macos-26` jobs started after 2 to 313 seconds.
- `Package.swift` declares `.macOS(.v26)`, the Xcode deployment target is 26.0 and `swift-tools-version` is 6.2: `macos-15` cannot load the test binaries, so no hosted fallback label exists.
- All four workflows hard-code `runs-on: macos-26`. `test.yml` triggers on `pull_request` and pushes to `main`/`develop`; `plugins-test.yml` on `Plugins/**` changes; neither has `workflow_dispatch`, so a re-run needs an empty commit (no `gh` CLI locally).
- `WorkflowTestPolicy` (`Tests/SwiftEditTests/ReleasePipelineTestGate.swift`) checks the lean test pass, timeouts and cache keys; `PluginWorkflowPolicy` checks plugin and app-release triggers. No fitness rule covers `runs-on` or `workflow_dispatch`.

## Decisions (qa, 2026-12-23)
- Recovery: `runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}` and a `workflow_dispatch` trigger without inputs in `test.yml` and `plugins-test.yml`.
- `release.yml` and `plugins-release.yml` keep a literal `runs-on: macos-26`: a variable never chooses the machine that receives signing secrets.
- A first guard step in each test job fails fast with `::error::` naming `MACOS_RUNNER` unless the runner is macOS 26 or later on arm64.
- Branch `bugfix/ci-runner-resilience` from `feature/plugins-sdk-layout-and-distribution`, PR into that branch; PR #4 picks it up by merging its base.
- Manual runbook in Italian.

## Pillars
- **Public behaviour**: a maintainer re-runs the test workflows from the Actions tab ("Run workflow") on any branch, and can point them at another macOS 26 arm64 runner by setting the repository variable `MACOS_RUNNER`, without editing workflow files.
- **Edges**: variable unset or empty → `macos-26`; variable naming a non-macOS, older macOS or Intel runner → guard step fails before checkout with a message naming `MACOS_RUNNER`; dispatch carries no inputs, so no user-controlled value reaches a shell line.
- **Testability**: pure text policy over workflow YAML in `SwiftEditTests` (existing `WorkflowTestPolicy` / `PluginWorkflowPolicy` style), with live-file P paths and inline fixture N paths. The guard is a POSIX shell snippet using `sw_vers -productVersion` and `uname -m`; it is checked by text policy, no new seams.
- **Security (STRIDE)**: Elevation of Privilege / Information Disclosure — a variable-selected runner must never run a workflow with secrets (release workflows stay literal, fitness-enforced); test workflows keep `permissions: contents: read`; `workflow_dispatch` has no inputs (`CWE-78` injection surface stays zero). Denial of Service — the guard turns a wrong label into a fast, explicit failure.

## Behaviour Contracts
- **P1** GIVEN `test.yml` and `plugins-test.yml` WHEN the policy reads them THEN each has `workflow_dispatch:`, `runs-on: ${{ vars.MACOS_RUNNER || 'macos-26' }}`, `contents: read`, and a first step that checks macOS 26+ on arm64.
- **P2** GIVEN `release.yml` and `plugins-release.yml` WHEN the policy reads them THEN each has the literal `runs-on: macos-26` and no `workflow_dispatch`.
- **N1** GIVEN a test workflow without `workflow_dispatch`, with a literal or different runner expression, with dispatch `inputs:`, or without the guard step WHEN the policy reads it THEN each variant is reported naming the workflow.
- **N2 [Security]** GIVEN a release workflow whose `runs-on` references `vars.` or that gains `workflow_dispatch` WHEN the policy reads it THEN it is reported.
- **N3** GIVEN the guard snippet run with `sw_vers` reporting 15.6 or `uname -m` reporting `x86_64` WHEN it executes THEN it exits non-zero and prints `::error::` mentioning `MACOS_RUNNER`; with 26.2 on `arm64` it exits 0.

## Path Coverage Matrix
| Unit | Positive | Negative |
| :--- | :--- | :--- |
| Test workflow runner policy | P1 | N1 |
| Release workflow runner pinning | P2 | N2 (security) |
| Runner guard snippet | P3 (26.x arm64 passes) | N3 (old macOS or Intel fails) |
