# Test Plan: Application diagnostics logging

## 1. Path Coverage Matrix

Every unit under test MUST list at least 1 positive path (P#) and at least 1 negative path (N#).

| Unit (method/class) | Positive paths (good path) | Negative paths (fail path) |
| :--- | :--- | :--- |
| `DependencyGovernance` | P1: allowlisted pins accepted | N1: Core import of `Logging` / `CocoaLumberjack` rejected |
| `DiagnosticsPort` | P1: event with closed metadata | N1: dotfile and unknown extension reduced |
| `RedactingLogFormatter` | P1: structured sorted line | N1: foreign label dropped |
| `AppLogging` | P1: line persisted, directory `0700` | N1: symlinked or unwritable directory; debug filtered at `info` |
| `WorkbenchInstrumentation` | P1: one event per operation | N1: failures carry domain and code only |
| `ShowLogFiles` | P1: folder opened through the fake | N1: missing folder shows banner |

## 2. Test Automation Strategy & Commands
- Unit test runner command: `swift test --parallel`
- Release pipeline parity: `swift test --no-parallel`
- Focused run: `swift test --filter 'Diagnostics|Logging|ArchitectureFitness'`
- Bundle check: `./Scripts/build-app.sh --configuration Release`
- Rules: `TEST-001`, `TEST-003`, `TEST-006`, `TEST-008`

## 3. Testability Seams & Test Doubles
- Real collaborators: formatter, `DDFileLogger` on a unique temporary directory, private `DDLog()` instance.
- Isolation seams: recording `DiagnosticsReporting` fake, `FileSystemProviding` fake, `DesktopWorkspaceIntegrating` fake, injected log directory and home path.
- No test calls `AppLogging.bootstrap()` or writes to the real `~/Library/Logs`.

## 4. AI-Readiness Verification

| Check | Status | Verification Detail |
| :--- | :--- | :--- |
| Unambiguous behavior contracts | Verified | Given/When/Then scenarios for REQ-001..007 |
| Path coverage completeness | Verified | All units have P and N paths |
| Security traits tagged | Verified | Abuse cases tagged `security` (`SEC-003`, `SEC-006`) |
