# Brief: Application diagnostics logging (swift-log + CocoaLumberjack)

- branch: "main" (implement on `feature/app-logging`)
- change: `openspec/changes/046-application-diagnostics-logging`
- modifies_specs: none (new capability `application-diagnostics-logging`)
- source: second-brain note `10-Chats/assets/chat-2c6e99d1527e/PH.SwiftEdit-logging.md` (2026-12-12, code never compiled)
- experts: `swift-macos-expert` (cached profile), security pass done inline

## Interview decisions (2026-12-14)
| Topic | Decision |
| :--- | :--- |
| Console / unified logging | None. File destination only (`DDOSLogger` writes `%{public}s`, conflicts with `SEC-006`) |
| Scope | Infrastructure plus main events: open, save, session recovery, log tail, update check |
| Constitution | `AR-005` MINOR amendment approved for `swift-log` 1.18.0 and `CocoaLumberjack` 3.10.0, exact pins |
| Rotation | 24 h or 5 MiB, 7 files, 30 MiB quota, directory `0700`, `debug` in Debug and `info` in Release |
| Privacy | No file names or paths; only closed document kinds |
| Failure | Unusable log directory never blocks launch |
| UI | Help menu command `Show Log Files`; manual verification runbook in Italian |

## Deviations from the source note
1. No `DDOSLogger`.
2. The Core port takes closed enums (`DiagnosticEvent`, `DiagnosticKey`, `DiagnosticValue`) instead of `StaticString` plus `[String: String]`, so a path cannot be passed by construction.
3. File extensions are mapped to a closed kind set; raw extensions are not logged.
4. The formatter drops messages whose label is not `ph.swiftedit.*`.
5. Two `Package.resolved` files must be updated (root and Xcode workspace).
6. `ArchitectureFitnessTests` asserts the exact dependency set and must change.
7. `AR-005` micro-file is stale: it omits `SwiftTerm`, allowed since constitution 1.6.0.

## Verified against upstream 3.10.0 / 1.18.0 (read only, not compiled)
- `DDLogHandler.handlerFactory(for:defaultLogLevel:)`, `DDLogMessage.swiftLogInfo` exist.
- `swift-log` 1.18.0 needs tools 6.2.3; `CocoaLumberjack` main manifest needs 6.4 and ships 6.2/6.3 variants. CI `macos-26` toolchain must be confirmed by a CI run.

## Behavior contracts and path matrix
| Unit | Positive | Negative |
| :--- | :--- | :--- |
| Dependency governance | P1 manifest and fitness accept the two pins | N1 unlisted package rejected; N2 Core import of `Logging`/`CocoaLumberjack` rejected |
| Diagnostic port | P1 event, severity, closed metadata | N1 dotfile and unknown extension never expose the name |
| Log formatter | P1 structured redacted line | N1 foreign label dropped; N2 home path scrubbed |
| File logging | P1 line written in confined directory | N1 unwritable directory; N2 symlinked directory refused |
| Workbench events | P1 open/save/recovery/tail/update events | N1 failures report error domain and code only |
| Show Log Files | P1 folder opened in Finder | N1 unavailable folder shows a banner |

Given the app starts with a writable Library, When a document is saved, Then one `document.saved` line with its kind and no name or path is in the log file.
Given the log directory is a symlink, When logging is configured, Then no file is written and the app continues.

## Out of scope
Unified logging/Console.app, remote or telemetry sinks, in-app log viewer settings, log level preference.
