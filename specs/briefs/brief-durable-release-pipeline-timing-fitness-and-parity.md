---
slug: "durable-release-pipeline-timing-fitness-and-parity"
date: "2026-12-11"
revised: "2026-12-14"
branch: "main"
mode: "feature"
modifies_specs:
  - "openspec/specs/release-pipeline-and-test-gating/spec.md"
new_capabilities: []
domain_experts:
  - "swift-macos-expert (openspec/agents/swift-macos-expert.agent.md)"
  - "shell-expert"
  - "cyber-security-expert"
constitution_rules: ["AR-001", "TEST-001", "TEST-002", "TEST-003", "TEST-004", "TEST-006", "TEST-008", "SEC-003", "SEC-009", "SEC-010", "SDD-001", "SDD-002", "SDD-003"]
---

# TDD Specification Brief: Lean Serial CI Tests, Heavy-Document Coverage Local-Only

## Request

GitHub tests MUST be accurate, lean, fast and serial, with no large-file metrics. Local/debug testing MUST include opening heavy files.

## Decisions (interview 2026-12-14)

| # | Question | Decision |
|---|---|---|
| D1 | Scope of the lean suite | `test.yml` and `release.yml` run the same single serial lean pass. Full suite is local/debug only. |
| D2 | Large-file tests in CI | Only limit and `[Security]` checks, with simulated sizes or minimal payloads. No heavy opens, no timing thresholds. |
| D3 | Release app build in `test.yml` | Only on push to `main`. |

The 2026-12-11 draft (parallel full suite plus a second serial parity pass, timing-only decoupling, scanner in `SwiftEditCore`) is superseded.

## Baseline evidence

| Fact | Value |
|---|---|
| `test.yml` today | `swift test --parallel`, full suite incl. UI E2E and timing, then Release bundle build, on every PR and push to `main`/`develop` |
| `release.yml` today | `swift test --no-parallel`, `SWIFTEDIT_RELEASE_PIPELINE=1` |
| CI step durations, v0.1.9 | `test.yml`: tests 165 s, app build 270 s. `release.yml`: tests 207 s, app build 248 s |
| CI, v0.1.10 (`1d9e914`) | Both workflows failed in the test step (release 161 s, test 294 s) |
| Local lean run of `main` (Apple silicon) | build 25 s; 522 tests in 6.4 s (9 s wall). 6 path-canonicalisation failures caused by running an export under `/tmp` |
| Ungated timing in release | `BUG-HANG-02/03/05`, `P8`, `P9`, `P10` |
| Ungated heavy payloads in release | `P8` (120k lines), `N7` (120k lines), `BUG-HANG-05` (30k lines), `Perf016` P11 (2 x 20k lines) |
| Already gated | UI E2E suites, `BUG-CRASH-01`, 9 `Perf016`/`Perf019` benchmarks |

CI step time is mostly compilation (inference from step durations vs. local execution time), so the largest saving is skipping the Release bundle build on PRs.

## Definitions

- **Lean run**: `SWIFTEDIT_RELEASE_PIPELINE=1`. **Full run**: variable unset.
- **Heavy**: a test that materialises or opens >= 1 MiB or >= 10,000 lines.
- **CI-permitted heavy**: `[Security]` tests, and declared-limit boundary tests named in an allowlist with a reason.

## Path Coverage Matrix

| Unit | Positive | Negative / Security |
|---|---|---|
| Workflow serial lean configuration | P1 both workflows run one serial lean pass | N1 parallel flag, second pass or missing variable fails the check |
| Gate fitness (test target) | P2 live test tree has 0 violations | N2 ungated timing or heavy payload is reported; N3 `[Security]` gated test and symlink are rejected (security) |
| Lean suite content | P3 limits and functional invariants run with small payloads | N4 heavy and timing tests are skipped in a lean run |
| Heavy document suite (local) | P4 real 3 MiB, 12 MiB and 100k-line files open | N5 real file above 64 MiB is rejected |
| Branch CI economy | P5 bundle built on push to `main` | N6 not built on PR or `develop`; production sources never read the gate variable (security) |
