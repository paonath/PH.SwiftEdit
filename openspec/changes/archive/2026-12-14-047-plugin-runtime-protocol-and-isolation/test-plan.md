# Test Plan: Plugin runtime, protocol and isolation

## 1. Path Coverage Matrix

Every unit under test MUST list at least 1 positive path (P#) and at least 1 negative path (N#).

| Unit (method/class) | Positive paths (good path) | Negative paths (fail path) |
| :--- | :--- | :--- |
| `ConstitutionAmendment` | P1: 1.9.0, plugin targets and helper entitlements accepted | N1: relaxation keys in app entitlements, helper without sandbox |
| `HelperSandboxGate` | P1: ad-hoc helper loads ad-hoc fixture, `initialized` received | N1: `~/Documents` read and TCP connect denied; N2: unsigned dylib refused |
| `PluginManifest` | P1: valid manifest v1 decoded | N1: bad entry, id, size, protocol range |
| `FrameCodec` | P1: split frames reassembled | N1: oversized, malformed header, invalid UTF-8 |
| `PluginCoreRuntime` | P1: action routed with same id | N1: unknown method, throwing handler |
| `PluginSupervisor` | P1: on-demand start, idle stop | N1: crash fails pending, hang killed, auto-disable after 3 crashes |
| `PluginStorageBroker` | P1: list, batch prefix read, atomic write | N1: `..`, absolute, symlink escape |
| `PluginDiagnostics` | P1: closed events and plugin log line | N1: flood throttled, long line truncated, no free text in app log |

## 2. Test Automation Strategy & Commands
- Unit test runner command: `swift test --parallel`
- Release pipeline parity: `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel` (real process and signing tests skipped)
- Local process tests: `swift test --no-parallel --filter 'PluginHelperSandbox|PluginSupervisorProcess'`
- Bundle check: `./Scripts/build-app.sh --configuration Release` then `codesign -d --entitlements - <app>/Contents/Helpers/SwiftEditPluginHost`
- Rules: `TEST-001`, `TEST-003`, `TEST-006`

## 3. Testability Seams & Test Doubles
- Real collaborators: frame codec, manifest decoder, storage broker on a unique temporary directory, `DDFileLogger` on a temporary directory, the fixture plugin over an in-memory transport.
- Isolation seams: `PluginProcessLaunching` fake (scripted exits and silence), `PluginClock` fake, recording `DiagnosticsReporting`, `PluginTransport` in-memory pair.
- Real-process tests (S1, supervisor smoke) build the fixture, sign it ad-hoc with `codesign -s -`, and never touch the real `~/.SwiftEdit`.

## 4. AI-Readiness Verification

| Check | Status | Verification Detail |
| :--- | :--- | :--- |
| Unambiguous behavior contracts | Verified | Given/When/Then scenarios for REQ-001..008 |
| Path coverage completeness | Verified | All 8 units have P and N paths |
| Security traits tagged | Verified | Escapes, relaxation keys, floods and sandbox denials tagged `security` |
