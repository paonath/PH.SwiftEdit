# Tasks: Lean Serial CI Tests with Heavy-Document Coverage Local-Only

## 1. Unit: CIGateFitness

- [x] 1.1 [PHASE: RED] [SECURITY] TASK-001-RED: in new `Tests/SwiftEditTests/CIGateFitness.swift`, write failing tests with synthetic fixtures for timing and heavy tokens (direct and through a helper), comment/string immunity, `[Security]` exemption, gated `[Security]` rejection, allowlist and symlink rejection (`paths: [N2, N3] · tags: security`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 1.2 [PHASE: GREEN] [SECURITY] TASK-001-GREEN: implement the check per design D4 and D5 inside the test target (`paths: [N2, N3] · tags: security`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 1.3 [PHASE: REFACTOR] [SECURITY] TASK-001-REFACTOR: simplify sanitiser and declaration parsing; keep complexity budgets and tests green (`paths: [N2, N3] · tags: security`) [Const: TEST-002 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 1.4 [PHASE: DOC] [SECURITY] TASK-001-DOC: document in English the definition of heavy, the allowlist rule and the `[Security]` invariant (`paths: [N2, N3] · tags: security`) [Const: SDD-002 (08-sdd-governance/artifact-traceability.md)]

## 2. Unit: LeanSuiteContent

- [x] 2.1 [PHASE: RED] [SECURITY] TASK-002-RED: add the live recursive scan of `Tests/SwiftEditTests` and confirm it fails on the ungated timing and heavy tests listed in design D2 (`paths: [P2, P3, N4] · tags: security`) [Const: TEST-004 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 2.2 [PHASE: GREEN] [SECURITY] TASK-002-GREEN: split the tests per design D2, keeping every functional and `[Security]` assertion in the lean run; record each allowlist entry with its reason; do not add the gate to `PerformanceCachingAndSecurityLintTests.swift` (`paths: [P2, P3, N4] · tags: security`) [Const: SEC-010 (07-security-privacy/stride-and-gdpr-privacy.md)]
- [x] 2.3 [PHASE: REFACTOR] TASK-002-REFACTOR: deduplicate fixture builders; verify `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel` is green with test execution under 60 s (`paths: [P2, P3, N4]`) [Const: TEST-002 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 2.4 [PHASE: DOC] TASK-002-DOC: comment each split test with what runs in CI and what runs locally (`paths: [P3, N4]`) [Const: SDD-002 (08-sdd-governance/artifact-traceability.md)]

## 3. Unit: HeavyDocumentAndTimingTests

- [x] 3.1 [PHASE: RED] [SECURITY] TASK-003-RED: write local-only tests opening real 3 MiB, 12 MiB, 100,000-line and 64 MiB + 1 byte temporary files; assert load mode, rejection, cleanup and that the suite skips in a lean run (`paths: [P4, N5] · tags: security`) [Const: TEST-004 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 3.2 [PHASE: GREEN] [SECURITY] TASK-003-GREEN: complete the suite in `Tests/SwiftEditTests/HeavyDocumentAndTimingTests.swift`, gated and `.serialized`, including the timing budgets moved by TASK-002; production code stays unchanged, and a real defect found here is reported as a separate fix (`paths: [P4, N5] · tags: security`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 3.3 [PHASE: REFACTOR] TASK-003-REFACTOR: share temporary-file helpers and verify the full `swift test --no-parallel` run is green (`paths: [P4, N5]`) [Const: TEST-003 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 3.4 [PHASE: DOC] TASK-003-DOC: document in `README.md` the full local command and that CI runs the lean suite only (`paths: [P4]`) [Const: SDD-002 (08-sdd-governance/artifact-traceability.md)]

## 4. Unit: WorkflowConfiguration

- [x] 4.1 [PHASE: RED] [SECURITY] TASK-004-RED: replace the P2 assertions in `ReleasePipelineTestGate.swift` with failing checks for one serial lean pass per workflow, step timeout, cache fallback, main-only bundle build, permissions and source isolation (`paths: [P1, P5, N1, N6] · tags: security`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [x] 4.2 [PHASE: GREEN] [SECURITY] TASK-004-GREEN: update `.github/workflows/test.yml` and `.github/workflows/release.yml` accordingly (`paths: [P1, P5, N1, N6] · tags: security`) [Const: AR-001 (01-architecture/module-topology.md)]
- [x] 4.3 [PHASE: REFACTOR] TASK-004-REFACTOR: keep the YAML checks small and readable; verify lean and full runs are green (`paths: [P1, P5, N1, N6]`) [Const: TEST-002 (06-testing-fitness/tdd-and-unit-testing.md)]
- [x] 4.4 [PHASE: DOC] TASK-004-DOC: add short English comments in both workflows and a `CHANGELOG.md` entry (`paths: [P1, P5]`) [Const: SDD-002 (08-sdd-governance/artifact-traceability.md)]

## 5. Unit: LivingSpecificationReconciliation

- [x] 5.1 [SYNC] TASK-005-SYNC: execute `/myspec-sync 045-durable-release-pipeline-timing-fitness-and-parity` [Const: SDD-002 (08-sdd-governance/artifact-traceability.md)]
