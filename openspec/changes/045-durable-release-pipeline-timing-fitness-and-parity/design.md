# Design: Lean Serial CI Tests with Heavy-Document Coverage Local-Only

## Context
- `test.yml`: `swift test --parallel` (full suite) plus a Release bundle build on every PR and push to `main`/`develop`.
- `release.yml`: `swift test --no-parallel` with `SWIFTEDIT_RELEASE_PIPELINE=1`, but ungated timing (`BUG-HANG-02/03/05`, `P8`, `P9`, `P10`) and heavy payloads (`P8`, `N7`, `BUG-HANG-05`, `Perf016` P11) remain.
- CI step durations for `v0.1.9`: tests 165 to 207 s, app build 248 to 270 s. A local lean run of `main` executes 522 tests in 6.4 s, so CI time is mostly compilation (inference).
- `ReleasePipelineTestGateTests` P2 currently asserts that `test.yml` does not contain the variable; this assertion is inverted by this change.

## Goals / Non-Goals
- Goals: one serial lean pass on GitHub; no timing or heavy metrics there; heavy files opened for real locally; all `[Security]` tests always on.
- Non-Goals: changing `Sources/`, build flags, signing or notarisation; renaming the variable or gate type; a CI job for the full suite.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: unchanged three-target topology. The fitness check lives in the test target, not in `SwiftEditCore`, because it is test tooling and must not ship.

## Decisions
- **D1 — Reuse the existing gate (KISS)**: set `SWIFTEDIT_RELEASE_PIPELINE=1` in `test.yml` too; heavy and timing tests use `.enabled(if: ReleasePipelineTestGate.shouldRunE2EUIAndStressTests)`.
- **D2 — Split, do not delete**:

| Test | CI (lean) | Local only |
|---|---|---|
| `P8` | oversize read count, async threshold, eviction with simulated sizes | 10k/20k/120k-line documents, `caretMs`, `typeMs` |
| `N7` | same race with a simulated size at or above the 2 MiB async threshold | none |
| `N11 [Security]` | unchanged | none |
| `P9`, `P10` | functional assertions | `< 500 ms` budgets |
| `BUG-HANG-02/03` | row cap, word-count parity, small document | view mount, 550 KiB file, timing |
| `BUG-HANG-05` | viewport cap on 2,000 lines | 30,000 lines, timing |
| `Perf016` P11 fixtures | none | gated |

- **D3 — One local-only file**: `HeavyDocumentAndTimingTests.swift`, `.serialized`, real files in a per-test temporary directory. `PerformanceCachingAndSecurityLintTests.swift` keeps zero gate references, as the living spec requires.
- **D4 — Fitness check**: `CIGateFitness.swift` exposes `scanSource(content:filePath:)` and a recursive directory scan. It strips comments and string literals, then looks in `@Test` bodies and same-type helpers for timing tokens (`ContinuousClock`, `SuspendingClock`, `DispatchTime`, `clock_gettime_nsec_np`, `CFAbsoluteTimeGetCurrent`, `systemUptime`, `.timeLimit(`, `PerfBench016.median`) and heavy tokens (`repeating:count:` or ranges with a literal >= 10000, byte counts >= 1 MiB, `PerfBench016.markdown`/`.yaml`). `virtualByteSize` is not heavy.
- **D5 — Allowlist**: explicit `file + test name + reason`, only for declared-limit boundary tests (for example the log tail buffer cap and the 1 MiB binary preview cap). `[Security]` tests need no entry.
- **D6 — Bundle build condition**: `if: github.event_name == 'push' && github.ref == 'refs/heads/main'`.
- **D7 — Local command**: `swift test --no-parallel` is the recommended full run before merging or tagging, to keep timing budgets stable.

## Risks / Trade-offs
- UI E2E and performance regressions no longer block PRs or releases -> accepted; run the full suite locally.
- Packaging errors surface at merge to `main`, not on the PR -> accepted.
- The heavy check is lexical: a size held in a variable can escape it -> accepted; review covers it, and no parser dependency is added.
- A cold cache still costs a full compile; the 10-minute step limit leaves margin over the observed 294 s maximum.

## Migration Plan
1. Fitness check with synthetic fixtures.
2. Split the listed tests until the live scan is clean, then add the heavy suite.
3. Update both workflows and the P2 gate assertion together.

## Security Review
- Reviewer: cyber-security-expert perspective, applied inline by the authoring agent (no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: none
