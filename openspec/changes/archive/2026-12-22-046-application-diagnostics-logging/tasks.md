# Tasks: Application diagnostics logging

## 1. Unit: DependencyGovernance

- [x] 1.1 [RED] TASK-001-RED: extend `ArchitectureFitnessTests` to expect `swift-log` and `cocoalumberjack` and to reject `Logging` / `CocoaLumberjack` imports in Core; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: AR-005 (01-architecture/module-topology.md)]
- [x] 1.2 [GREEN] TASK-001-GREEN: amend `AR-005` (micro-file incl. `SwiftTerm`, constitution 1.8.0 and Sync Impact Report), add exact pins to `Package.swift` (UI and test targets), update `ArchitectureImportScanner`, resolve both `Package.resolved` files, build; verify path tests pass (`paths: [P1, N1]`) [Const: AR-005 (01-architecture/module-topology.md)]
- [x] 1.3 [REFACTOR] TASK-001-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: AR-005 (01-architecture/module-topology.md)]
- [x] 1.4 [DOC] TASK-001-DOC: write concise in-code documentation in English for DependencyGovernance (`paths: [P1, N1]`) [Const: AR-005 (01-architecture/module-topology.md)]

## 2. Unit: DiagnosticsPort

- [x] 2.1 [RED] TASK-002-RED: write `DiagnosticsPortTests` for events, severities, closed values and document kind reduction; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 2.2 [GREEN] TASK-002-GREEN: add `Sources/SwiftEditCore/Diagnostics/DiagnosticsReporting.swift` with the port, closed types and `NoopDiagnosticsReporter`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 2.3 [REFACTOR] TASK-002-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 2.4 [DOC] TASK-002-DOC: write concise in-code documentation in English for DiagnosticsPort (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]

## 3. Unit: RedactingLogFormatter

- [x] 3.1 [RED] TASK-003-RED: write `RedactingLogFormatterTests` for line layout, home scrub and foreign label drop; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 3.2 [GREEN] TASK-003-GREEN: add `Sources/SwiftEditUI/Logging/RedactingLogFormatter.swift` and `SwiftLogDiagnosticsReporter.swift`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 3.3 [REFACTOR] TASK-003-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 3.4 [DOC] TASK-003-DOC: write concise in-code documentation in English for RedactingLogFormatter (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]

## 4. Unit: AppLogging

- [x] 4.1 [RED] TASK-004-RED: write `AppLoggingTests` for persisted line, `0700`, level filter, unwritable and symlinked directory, rotation limits; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 4.2 [GREEN] TASK-004-GREEN: add `Sources/SwiftEditUI/Logging/AppLogging.swift` and call `AppLogging.bootstrap()` from `XcodeApp/SwiftEditApp.swift` `init` (register any new file in the Xcode project if required); verify path tests pass (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 4.3 [REFACTOR] TASK-004-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 4.4 [DOC] TASK-004-DOC: write concise in-code documentation in English for AppLogging (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]

## 5. Unit: WorkbenchInstrumentation

- [x] 5.1 [RED] TASK-005-RED: write `WorkbenchDiagnosticsTests` with a recording reporter for open, save, recovery, log tail and update check, including failure paths; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 5.2 [GREEN] TASK-005-GREEN: inject the reporter into `SwiftEditWorkbenchModel` via `WorkbenchDependencies`, report the events, pass the real reporter from `SwiftEditRootView`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 5.3 [REFACTOR] TASK-005-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 5.4 [DOC] TASK-005-DOC: write concise in-code documentation in English for WorkbenchInstrumentation (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]

## 6. Unit: ShowLogFiles

- [x] 6.1 [RED] TASK-006-RED: write tests for opening the log folder and for the missing folder banner; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.2 [GREEN] TASK-006-GREEN: add `showLogFiles()` in a model extension and the `Show Log Files` button in the Help menu; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.3 [REFACTOR] TASK-006-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.4 [DOC] TASK-006-DOC: write concise in-code documentation in English for ShowLogFiles, and update README, its bundled Help copy, the user guide and `CHANGELOG.md` with the log location and command (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]

## 7. Unit: ManualOperations

- [x] 7.1 [MANUAL] TASK-046-MANUAL: execute `manual-steps.md`, confirm a CI `test.yml` run on `macos-26` and confirm completion via qa

  - 2026-12-14, manual steps done (user), Release build 0.1.11: log lines for launch, open (markdown, dotfile, log), save, recovery restore and update check; no names, paths or content; folder `drwx------`. Log tail events are `debug` level, so Release does not write them. Still open: CI `test.yml` run on `macos-26`.
  - 2026-12-22, CI evidence (agent, GitHub Actions API): `test.yml` run #20 (pull_request, `feature/app-logging` @ `637ab1b`, run 49238977352) and run #21 (push `main` @ `86be13e`, merge of PR #1 containing `16316fb feat(logging)`, run 49240565219) both concluded `success`; job `test` ran on label `macos-26`; on push to `main` the app bundle build step also passed.
  - 2026-12-22, completion confirmed by the owner via qa.
