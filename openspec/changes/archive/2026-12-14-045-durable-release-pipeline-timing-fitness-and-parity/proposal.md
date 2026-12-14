# Proposal: Lean Serial CI Tests with Heavy-Document Coverage Local-Only

## Why
GitHub feedback is slow and brittle. `test.yml` runs the whole suite in parallel, including UI E2E windows and timing thresholds, and builds the Release bundle on every PR. `release.yml` is serial but still asserts wall-clock budgets (`BUG-HANG-02/03/05`, `P8`, `P9`, `P10`) and materialises documents of up to 120,000 lines; both workflows failed on `v0.1.10`. Heavy-document behaviour belongs to local/debug runs, where the hardware is known (see `openspec/briefs/brief-durable-release-pipeline-timing-fitness-and-parity.md`).

## What Changes
- **BREAKING (policy)**: `test.yml` no longer runs the full suite. Both workflows run one `swift test --no-parallel` with `SWIFTEDIT_RELEASE_PIPELINE=1`.
- CI runs no timing threshold and no heavy document, except `[Security]` and allowlisted limit-boundary tests.
- New local-only suite that opens real heavy files and holds the timing budgets moved out of CI.
- Test-target fitness check that rejects ungated timing or heavy payloads and gated `[Security]` tests.
- `test.yml` builds the Release bundle only on push to `main`; test steps get `timeout-minutes: 10`; SwiftPM cache gets an OS-level fallback key.

## Capabilities
- New Capabilities: None
- Modified Capabilities: `release-pipeline-and-test-gating`

## Impact
- `.github/workflows/test.yml`, `.github/workflows/release.yml`.
- `Tests/SwiftEditTests/`: `ReleasePipelineTestGate.swift`, new `CIGateFitness.swift` and `HeavyDocumentAndTimingTests.swift`, edits to `PerformanceCachingAndSecurityLintTests.swift`, `DisplayCycleLayoutLoopAndLargeOpenCrashTests.swift`, `Perf016/PerfBaselineAndGoldenTests.swift`.
- No change under `Sources/`, `Package.swift` or `Scripts/`.
- Trade-off: UI E2E and performance regressions are detected only by a local full run (`swift test`) before merging or tagging.

## Security Impact
Every `[Security]` test keeps running unconditionally in both workflows. The check that enforces this is extended to the whole test tree. `test.yml` keeps `permissions: contents: read`.

## Metadata
- Owner: Paolo Innocenti
- Domain: CI/CD, test governance
- Reviewer: swift-macos-expert, cyber-security-expert
- Branch: main (implemented: feature/app-logging)
- Manual-Steps: none
- Modifies-Specs: `042-lean-release-pipeline-functional-tests` (`Lean Release Pipeline Functional-Only Test Gate`)
- Constitutional-Rules: `AR-001`, `TEST-001`, `TEST-002`, `TEST-003`, `TEST-004`, `TEST-006`, `TEST-008`, `SEC-003`, `SEC-009`, `SEC-010`, `SDD-001`, `SDD-002`, `SDD-003`
- Amends-Constitution: MINOR (TEST-008)

## Prerequisites
- `042-lean-release-pipeline-functional-tests`
- Apply after `046-application-diagnostics-logging` is committed, so the fitness check also scans its tests.
