# Test Plan: Lean Serial CI Tests with Heavy-Document Coverage Local-Only

## 1. Path Coverage Matrix

Every unit under test MUST list at least 1 positive path (P#) and at least 1 negative path (N#) `[TEST-001]`.

| Unit (method/class) | Positive paths (good path) | Negative paths (fail path) |
| :--- | :--- | :--- |
| `CIGateFitness` | P2 live tree scan returns 0 violations | N2 ungated timing or heavy payload; N3 gated `[Security]` test and symlink |
| Lean suite content | P3 limits and functional invariants with small payloads | N4 heavy, timing and UI E2E tests reported skipped |
| `HeavyDocumentAndTimingTests` | P4 real 3 MiB, 12 MiB and 100k-line files open | N5 64 MiB + 1 byte rejected |
| `test.yml` / `release.yml` | P1 one serial lean pass; P5 bundle built on push to `main` | N1 parallel or second pass; N6 build skipped elsewhere and sources isolated |

## 2. Test Automation Strategy & Commands
- CI-equivalent run: `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel`
- Full local/debug run: `swift test --no-parallel`
- Gate tests only: `swift test --filter "ReleasePipelineTestGate|CIGateFitness"`
- Acceptance: the lean run evaluates no timing threshold; its test execution stays under 60 s on a developer Mac (baseline 6.4 s).

## 3. Testability Seams & Test Doubles
- `scanSource(content:filePath:)` takes synthetic fixtures.
- `ReleasePipelineTestGate.isReleasePipeline(environment:)` takes an injected dictionary.
- Existing in-memory file system fakes with `virtualByteSize` simulate sizes in lean tests.
- Real files only in the local heavy suite.

## 4. AI-Readiness Verification

| Check | Status | Verification Detail |
| :--- | :--- | :--- |
| Unambiguous behavior contracts | Verified | EARS requirements and Given/When/Then scenarios |
| Path coverage completeness | Verified | Every unit has positive and negative paths |
| Security traits tagged | Verified | N3, N5, N6 carry `Trait: security` `[SEC-010]` |
