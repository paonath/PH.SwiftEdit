# Tasks: Fitness test-support target and size report

## 1. Unit: FitnessTargetTopology

- [ ] 1.1 [RED] TASK-001-RED: extend `ArchitectureFitnessTests` to assert no fitness type is declared under `Sources/` and `SwiftEditFitness` is used only by test targets, plus fixture N1; verify they fail (`paths: [P1, N1] · priority: high`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.2 [GREEN] TASK-001-GREEN: add `SwiftEditFitness` target in `Package.swift`, `git mv` the 7 `ArchitectureFitness` files and `XcodePackagingFitness.swift` to `Tests/SwiftEditFitness/`, add `import SwiftEditFitness` to affected suites, amend constitution 1.10.0 (`AR-001`, Sync Impact row) and update `ConstitutionFitnessTests` version; verify path tests and the full suite pass (`paths: [P1, P2, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.3 [REFACTOR] TASK-001-REFACTOR: remove now-unused imports and empty folders; verify the full suite and modularity budgets stay green (`paths: [P1, P2, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.4 [DOC] TASK-001-DOC: write concise in-code documentation in English for FitnessTargetTopology (target purpose comment in `Package.swift`, module doc header) (`paths: [P1, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]

## 2. Unit: SizeBudgetEvaluator

- [ ] 2.1 [RED] TASK-002-RED: write `SizeBudgetEvaluatorTests` (within, overflow bytes, malformed baseline) and gated `SizeBudgetLocalTests`, add it to the `CIGateFitness` local-only list; verify they fail (`paths: [P4, N3, N4, N5] · priority: high`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 2.2 [GREEN] TASK-002-GREEN: add `SizeBaseline` and `SizeBudgetEvaluator` to `SwiftEditFitness` and `Scripts/size-baseline.json` with the measured 0.1.11 executable bytes; verify path tests pass (`paths: [P4, N3, N4, N5]`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 2.3 [REFACTOR] TASK-002-REFACTOR: refactor; verify the full suite stays green under both gate values (`paths: [P4, N3, N4, N5]`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 2.4 [DOC] TASK-002-DOC: write concise in-code documentation in English for SizeBudgetEvaluator (why 2 percent, why local-only) (`paths: [P4, N3]`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 3. Unit: SizeReportScript

- [ ] 3.1 [RED] TASK-003-RED: write local-only `SizeReportScriptTests` running the script against temp `build/` fixtures (report with delta; missing app exits non-zero and writes nothing outside `.tmp/output/`); verify they fail (`paths: [P3, N2] · tags: security · priority: high`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 3.2 [GREEN] TASK-003-GREEN: add `Scripts/size-report.sh` (`--build`, `--write-baseline`, link map parsing, `size -m`, resources, JSON + Markdown under `.tmp/output/`) and enable link map in the Release path of `Scripts/build-app.sh`; verify path tests pass and `shellcheck` is clean (`paths: [P3, N2]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 3.3 [REFACTOR] TASK-003-REFACTOR: refactor; run the script on the real `build/0.1.11` and post-change Release build, record measured delta in `CHANGELOG.md`; verify suite stays green (`paths: [P3, N2]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 3.4 [DOC] TASK-003-DOC: write concise shell header documentation in English for SizeReportScript (usage, outputs, exit codes) (`paths: [P3, N2]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
