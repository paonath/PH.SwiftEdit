# Design: Application diagnostics logging

## Context
No logging exists. `SwiftEditCore` may import only the standard library, Foundation and Markdown. The workbench model already injects collaborators through `WorkbenchDependencies` and is bound by fitness budgets (file <= 800 lines, type <= 25 members, cyclomatic <= 15).

## Goals / Non-Goals
- Goals: local rotating log files; privacy by construction; no global state in tests; replaceable backend.
- Non-Goals: unified logging / Console.app, remote sinks, telemetry, log level preference, in-app log settings.

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- **Single-Reference Lock**: `01-architecture/module-topology.md`, `07-security-privacy/secrets-and-supply-chain.md`
- **AR-002**: the port lives in `SwiftEditCore/Diagnostics`; `Logging` and `CocoaLumberjack` stay in `SwiftEditUI/Logging`.

```mermaid
flowchart LR
    M[Workbench model] --> P[DiagnosticsReporting in Core]
    P -. implemented by .-> R[SwiftLogDiagnosticsReporter]
    R --> S[swift-log] --> H[DDLogHandler] --> F[DDFileLogger + RedactingLogFormatter]
```

## Decisions
- Port: `report(_ event: DiagnosticEvent, metadata: [DiagnosticKey: DiagnosticValue])`. Severity is a property of the event. `NoopDiagnosticsReporter` is the default everywhere.
- Events: `app.launched`, `document.opened`, `document.open.failed`, `document.saved`, `document.save.failed`, `recovery.restore.completed`, `recovery.manifest.unreadable`, `logtail.started`, `logtail.stopped`, `update.check.completed`, `logfiles.reveal.failed`.
- Values: `count(Int)`, `kind(DiagnosticDocumentKind)`, `outcome(DiagnosticUpdateOutcome)`, `error(DiagnosticErrorCode)` (built only from an `Error` via `NSError` domain and code), `version(DiagnosticVersion)` (failable init, `[0-9A-Za-z.+-]`, <= 32 characters).
- File destination only. `DDOSLogger` was rejected: it logs with `%{public}s`, against `SEC-006`.
- `AppLogging` has two layers: `prepareDirectory` / `makeFileLogger(directory:)` (testable) and `bootstrap()` (calls `LoggingSystem.bootstrap` once, from `SwiftEditApp.init`). Tests use a private `DDLog()` and `Logger(label:factory:)`, never the global bootstrap.
- The model receives the reporter through its initializer and keeps it in `WorkbenchDependencies`; `SwiftEditRootView` passes `SwiftLogDiagnosticsReporter()`.
- `Show Log Files` uses the existing `openFolderInFinder` seam with the folder as its own scope. No keyboard shortcut.
- Always write `Logging.Logger` to avoid the clash with `os.Logger`.
- `swift-log` in front of `CocoaLumberjack` keeps the backend replaceable. Alternatives: Puppy (0.x), own file logger (more code to own).

## Risks / Trade-offs
- CI `macos-26` toolchain older than what the packages need -> confirm with a CI run before merging.
- Upstream APIs were read, not compiled -> the first task builds the package.
- `restoreSessionRecoveryIfPresent` is near the complexity budget -> extract helpers when adding events.
- Without a console sink, a failed file setup leaves no diagnostics -> accepted; the command reports it.

## Migration Plan
Add the amendment and dependencies, then the port, formatter, destination, instrumentation and command. No data migration. Rollback: revert the change; log files can be deleted by hand.

## Security Review
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: none
