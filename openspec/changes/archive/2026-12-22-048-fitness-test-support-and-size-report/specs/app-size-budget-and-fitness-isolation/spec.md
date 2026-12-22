# Spec Delta: App size budget and fitness isolation

## Purpose
Keep architecture and packaging fitness code out of every shipped target and give developers a measured, local-only view of app bundle weight with a budget that blocks unnoticed growth.

## ADDED Requirements

### Requirement: REQ-001 Fitness code lives only in a test-only target
The package SHALL declare `SwiftEditFitness` as a test-support target used only by test targets, and IF any source under `Sources/` declares a fitness type (`ArchitectureImportScanner`, `PackageManifestDumpValidator`, `CodeModularityFitnessScanner`, `ConstitutionGovernanceValidator`, `CodeCoverageThresholdEvaluator`, `PackagingFitnessError`), THEN the architecture fitness test SHALL report a violation. [AR-001][TEST-006]

#### Scenario: P1 Shipped targets carry no fitness code
- **Path**: P1
- **Trait**: positive
- **GIVEN** the package manifest and the sources of `SwiftEditCore` and `SwiftEditUI`
- **WHEN** the architecture fitness test scans declarations
- **THEN** no fitness type is found and `SwiftEditFitness` is depended on only by test targets

#### Scenario: P2 Fitness suites pass through the new module
- **Path**: P2
- **Trait**: positive
- **GIVEN** the existing fitness suites importing `SwiftEditFitness`
- **WHEN** `swift test` runs
- **THEN** every fitness suite passes with unchanged assertions

#### Scenario: N1 Fitness type reintroduced in a shipped target
- **Path**: N1
- **Trait**: negative
- **GIVEN** a fixture source under `Sources/SwiftEditCore` declaring `enum CodeModularityFitnessScanner`
- **WHEN** the architecture fitness scan evaluates it
- **THEN** one violation naming the file and type is reported

### Requirement: REQ-002 Local Release size report
WHEN a developer runs `Scripts/size-report.sh`, the script SHALL measure the Release app, write per-module `__TEXT`, resource and total sizes with deltas against the previous `build/<version>/SwiftEdit.app` to `.tmp/output/size-report.json` and a Markdown table, and IF the Release app is missing, THEN it SHALL exit non-zero without writing outside `.tmp/output/`. [TEST-008][SEC-003]

#### Scenario: P3 Report with delta
- **Path**: P3
- **Trait**: positive
- **GIVEN** a Release build with link map and a previous `build/0.1.11/SwiftEdit.app`
- **WHEN** `Scripts/size-report.sh` runs
- **THEN** the JSON and Markdown list each module's `__TEXT`, resources, totals and deltas

#### Scenario: N2 Release app missing
- **Path**: N2
- **Trait**: security
- **GIVEN** no Release app at the expected path
- **WHEN** `Scripts/size-report.sh` runs
- **THEN** it exits non-zero with a message and creates no file outside `.tmp/output/`

### Requirement: REQ-003 Local-only executable size budget
The size budget test SHALL pass only WHILE the measured executable size is at most the `executableBytes` in `Scripts/size-baseline.json` plus 2 percent, SHALL fail closed on a malformed baseline, and SHALL be skipped WHEN `SWIFTEDIT_RELEASE_PIPELINE` equals `1`. [TEST-006][TEST-008]

#### Scenario: P4 Size within tolerance
- **Path**: P4
- **Trait**: positive
- **GIVEN** baseline 8,100,000 bytes and measured 8,200,000 bytes
- **WHEN** `SizeBudgetEvaluator.evaluate` runs with tolerance 2 percent
- **THEN** the result is within budget

#### Scenario: N3 Size above tolerance
- **Path**: N3
- **Trait**: negative
- **GIVEN** baseline 8,100,000 bytes and measured 8,300,000 bytes
- **WHEN** `SizeBudgetEvaluator.evaluate` runs with tolerance 2 percent
- **THEN** the result reports an overflow of 38,000 bytes

#### Scenario: N4 Malformed baseline
- **Path**: N4
- **Trait**: negative
- **GIVEN** a baseline file without `executableBytes`
- **WHEN** the baseline is decoded
- **THEN** decoding throws and the budget test fails

#### Scenario: N5 Skipped on GitHub CI
- **Path**: N5
- **Trait**: negative
- **GIVEN** `SWIFTEDIT_RELEASE_PIPELINE=1`
- **WHEN** `swift test` runs
- **THEN** the size budget test does not execute and `CIGateFitness` lists it as local-only
