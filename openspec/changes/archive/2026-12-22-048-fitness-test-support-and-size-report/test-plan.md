# Test Plan: Fitness test-support target and size report

## 1. Path Coverage Matrix

| Unit | Positive | Negative | Test |
| :--- | :--- | :--- | :--- |
| FitnessTargetTopology | P1, P2 | N1 | `ArchitectureFitnessTests` (shipped-target scan), all existing fitness suites |
| SizeReportScript | P3 | N2 | `SizeReportScriptTests` (local-only, runs script against temp `build/` fixtures) |
| SizeBudgetEvaluator | P4 | N3, N4, N5 | `SizeBudgetEvaluatorTests` (pure), `SizeBudgetLocalTests` (gated), `CIGateFitness` |

## 2. Test Automation Strategy & Commands
- Rules: `TEST-001`, `TEST-006`, `TEST-008`
- CI: `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel` runs P1, P2, N1, P4, N3, N4; script and budget tests skipped.
- Local: `swift test --no-parallel`; `Scripts/size-report.sh` then `swift test --filter SizeBudget`; `shellcheck Scripts/size-report.sh`.

## 3. Testability Seams & Test Doubles
- `SizeBudgetEvaluator.evaluate(measured:baseline:tolerance:)` pure; inputs are integers, no I/O.
- Script tests use a temporary directory with fake `build/0.1.10/SwiftEdit.app` and `build/0.1.11/SwiftEdit.app` trees (small Mach-O copied from the test bundle) and assert output only under the temp `.tmp/output/`.
- Shipped-target scan reuses `ArchitectureImportScanner` with fixture source strings (no filesystem for N1).

## 4. AI-Readiness Verification

| Check | Status |
| :--- | :--- |
| Every unit has P and N paths | yes |
| Seams avoid mocks (pure values, temp dirs) | yes |
| Local-only tests gated and listed | yes |
| Commands runnable without network | yes |
