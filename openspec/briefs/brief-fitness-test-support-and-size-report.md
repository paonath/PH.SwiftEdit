---
slug: "fitness-test-support-and-size-report"
change_id: "048-fitness-test-support-and-size-report"
branch: "main"
source_reasoning: "reasoning/005_plugin-manager-and-app-slimming (TASK-01, ADR-07, ADR-08)"
modifies_specs: []
adds_capabilities: ["app-size-budget-and-fitness-isolation"]
constitution_amendment: "1.10.0 MINOR: AR-001 adds test-only SwiftEditFitness target"
experts: ["app-size-engineering", "shell-expert", "test-quality-auditor", "cyber-security-expert"]
---

# Brief: Fitness Test-Support Target and Size Report

## Context
- Baseline `main@80c0931`; Release `build/0.1.11/SwiftEdit.app` 9.2 MB, executable 8.1 MB.
- `Sources/SwiftEditCore/ArchitectureFitness/*` (7 files, ~2.6 kLOC) and `Sources/SwiftEditUI/Packaging/XcodePackagingFitness.swift` (~225 LOC) are referenced only by `Tests/SwiftEditTests`.
- Fitness code is Foundation-only and uses `SwiftEditCore.DomainError`; no Xcode project reference.
- Release already `-Osize`, WMO, thin LTO, dead-strip: binary gain must be measured, never assumed.

## Domain Expert Notes
- `app-size-engineering`: measure via Release link map and `size -m`; record baseline; budget check local only.
- `shell-expert`: `size-report.sh` uses `set -euo pipefail`, quoted paths, writes only under `.tmp/output/`, no `eval`.
- `test-quality-auditor`: budget test gated by `ReleasePipelineTestGate`; listed in `CIGateFitness` local-only set.

## Pillars
- **Behaviour**: fitness symbols keep names and signatures in module `SwiftEditFitness`; shipped targets contain no fitness code; size report prints per-module `__TEXT`, resources and delta.
- **Boundaries**: missing previous build → report without delta (exit 0); missing Release build → exit non-zero with message; baseline file malformed → budget test fails closed.
- **Seams**: budget evaluator is a pure function `SizeBudgetEvaluator.evaluate(measured:baseline:tolerance:)` in `SwiftEditFitness`; script output parsed from a JSON file.
- **Security**: script never deletes outside `.tmp/`; paths with spaces handled; no network.

## Behaviour Contracts
```gherkin
Scenario: P1 Shipped targets carry no fitness code
  Given the package manifest
  When the fitness scan lists sources of SwiftEditCore and SwiftEditUI
  Then no file declares ArchitectureImportScanner, CodeModularityFitnessScanner, ConstitutionGovernanceValidator, CodeCoverageThresholdEvaluator, PackageManifestDumpValidator or PackagingFitnessError

Scenario: P2 Existing fitness suites pass unchanged through SwiftEditFitness
  Given the test suites importing SwiftEditFitness
  When swift test runs
  Then every fitness suite passes with the same assertions

Scenario: P3 Size report shows per-module weight and delta
  Given a Release build and a previous build/<version>/SwiftEdit.app
  When Scripts/size-report.sh runs
  Then .tmp/output/size-report.json and a Markdown table list __TEXT per module, resources and deltas

Scenario: P4 Budget within tolerance passes
  Given measured executable bytes at most baseline plus 2 percent
  When SizeBudgetEvaluator evaluates
  Then the result is within budget

Scenario: N1 Budget exceeded fails
  Given measured executable bytes above baseline plus 2 percent
  When SizeBudgetEvaluator evaluates
  Then the result reports the overflow in bytes

Scenario: N2 Malformed baseline fails closed
  Given Scripts/size-baseline.json is not valid JSON or lacks executableBytes
  When the baseline is decoded
  Then decoding throws and the budget test fails

Scenario: N3 Size report without Release build
  Given no Release app at the expected path
  When Scripts/size-report.sh runs
  Then it exits non-zero with a message and writes nothing outside .tmp/output

Scenario: N4 Budget test never runs in CI
  Given SWIFTEDIT_RELEASE_PIPELINE=1
  When swift test runs
  Then the size budget test is skipped
```

## Path Coverage Matrix
| Unit | Positive | Negative |
|---|---|---|
| Target topology (`Package.swift`) | P1, P2 | N4 |
| `Scripts/size-report.sh` | P3 | N3 |
| `SizeBudgetEvaluator` + baseline codec | P4 | N1, N2 |
