# Tasks: Plugin runtime, protocol and isolation

## 1. Unit: ConstitutionAmendment

- [x] 1.1 [RED] TASK-001-RED: extend `ConstitutionFitnessTests` (version 1.9.0, `05-api-contracts` active), `ArchitectureFitnessTests` (plugin targets) and the entitlements validator (helper file allowed keys, app relaxation rejected); verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-001 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 1.2 [GREEN] TASK-001-GREEN: amend `Constitution.md` to 1.9.0 with Sync Impact row, set `05-api-contracts` active and rewrite `API-001`, amend `AR-001`, `SEC-001`, `SEC-004` micro-files, update `ArchitectureImportScanner` and `EntitlementsFitnessValidator`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-001 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 1.3 [REFACTOR] TASK-001-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-001 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 1.4 [DOC] TASK-001-DOC: write concise in-code documentation in English for ConstitutionAmendment (`paths: [P1, N1]`) [Const: SEC-001 (07-security-privacy/authn-authz-and-boundaries.md)]

## 2. Unit: HelperSandboxGate

- [x] 2.1 [RED] TASK-002-RED: write local-only `PluginHelperSandboxTests` that build the fixture dylib, ad-hoc sign helper (with `PH.SwiftEdit.PluginHost.entitlements`) and fixture, launch the helper and expect `initialized`, denied `~/Documents` read and TCP connect, and refusal of an unsigned dylib; verify they fail. GATE: if GREEN cannot pass, stop apply and return to the owner (`paths: [P1, N1, N2] · tags: security · priority: critical`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 2.2 [GREEN] TASK-002-GREEN: add `Sources/SwiftEditPluginHost/` (dlopen, signature check, rlimits, `swiftedit_plugin_main` call), `SwiftEditPluginFixture`, helper entitlements, embed and sign the helper in `XcodeApp` and `Scripts/build-app.sh`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 2.3 [REFACTOR] TASK-002-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 2.4 [DOC] TASK-002-DOC: write concise in-code documentation in English for HelperSandboxGate (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]

## 3. Unit: PluginManifest

- [x] 3.1 [RED] TASK-003-RED: write `PluginManifestTests` for valid v1 decode and rejection of bad entry, id, size and protocol range; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: API-003 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 3.2 [GREEN] TASK-003-GREEN: add `Sources/SwiftEditPluginProtocol/PluginManifest.swift` with typed errors; verify path tests pass (`paths: [P1, N1]`) [Const: API-003 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 3.3 [REFACTOR] TASK-003-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: API-003 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 3.4 [DOC] TASK-003-DOC: write concise in-code documentation in English for PluginManifest (`paths: [P1, N1]`) [Const: API-003 (05-api-contracts/endpoints-and-versioning.md)]

## 4. Unit: FrameCodec

- [x] 4.1 [RED] TASK-004-RED: write `PluginFrameCodecTests` for chunked reassembly and oversized, malformed and non-UTF-8 frames; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [x] 4.2 [GREEN] TASK-004-GREEN: add `PluginFrameCodec` and `PluginMessage` to `SwiftEditPluginProtocol`; verify path tests pass (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [x] 4.3 [REFACTOR] TASK-004-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [x] 4.4 [DOC] TASK-004-DOC: write concise in-code documentation in English for FrameCodec (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]

## 5. Unit: PluginCoreRuntime

- [x] 5.1 [RED] TASK-005-RED: write `PluginCoreRuntimeTests` with the fixture over an in-memory transport for negotiation, routing, unknown method, throwing handler and log level gate; verify they fail (`paths: [P1, N1] · priority: high`) [Const: API-004 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 5.2 [GREEN] TASK-005-GREEN: add `Sources/SwiftEditPluginCore/` (`SwiftEditPlugin`, `PluginContext`, `PluginEntry.export`, runtime loop, logger) and the `PH.SwiftEdit.Plugin.Core` product; verify path tests pass (`paths: [P1, N1]`) [Const: API-004 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 5.3 [REFACTOR] TASK-005-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: API-004 (05-api-contracts/endpoints-and-versioning.md)]
- [x] 5.4 [DOC] TASK-005-DOC: write concise in-code documentation in English for PluginCoreRuntime (`paths: [P1, N1]`) [Const: API-004 (05-api-contracts/endpoints-and-versioning.md)]

## 6. Unit: PluginSupervisor

- [x] 6.1 [RED] TASK-006-RED: write `PluginSupervisorTests` with fake launcher and clock for on-demand start, idle stop, timeout escalation, crash fail-fast, back-off and auto-disable, plus one local-only real-process smoke test; verify they fail (`paths: [P1, N1, N2] · tags: security · priority: critical`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.2 [GREEN] TASK-006-GREEN: add `Sources/SwiftEditUI/Plugins/PluginSupervisor.swift` and process launcher (macOS only, off-main reader, SIGPIPE ignored) and a `#if DEBUG` `Debug` menu with `Run Fixture Plugin` and `Crash Fixture Plugin` (fixture embedded in Debug builds only); verify path tests pass (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.3 [REFACTOR] TASK-006-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 6.4 [DOC] TASK-006-DOC: write concise in-code documentation in English for PluginSupervisor (`paths: [P1, N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]

## 7. Unit: PluginStorageBroker

- [x] 7.1 [RED] TASK-007-RED: write `PluginStorageBrokerTests` for list, batch prefix read, atomic write and `..`, absolute and symlink escapes; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 7.2 [GREEN] TASK-007-GREEN: add `Sources/SwiftEditCore/Plugins/PluginStorageBroker.swift` and its protocol handlers; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 7.3 [REFACTOR] TASK-007-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 7.4 [DOC] TASK-007-DOC: write concise in-code documentation in English for PluginStorageBroker (`paths: [P1, N1]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]

## 8. Unit: PluginDiagnostics

- [x] 8.1 [RED] TASK-008-RED: write `PluginDiagnosticsTests` for closed `plugin.*` events, per-plugin log file, truncation, token bucket and drop events; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 8.2 [GREEN] TASK-008-GREEN: extend `DiagnosticsReporting.swift` with plugin events, key and value, add `Sources/SwiftEditUI/Logging/PluginLogSink.swift`; verify path tests pass (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 8.3 [REFACTOR] TASK-008-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]
- [x] 8.4 [DOC] TASK-008-DOC: write concise in-code documentation in English for PluginDiagnostics, and update README, bundled Help and `CHANGELOG.md` (`paths: [P1, N1]`) [Const: SEC-006 (07-security-privacy/secrets-and-supply-chain.md)]

## 9. Unit: ManualOperations

- [x] 9.1 [MANUAL] TASK-047-MANUAL: execute `manual-steps.md`, confirm a CI `test.yml` run on `macos-26` and confirm completion via qa

## 10. Unit: Convergence_FrameNestingDepth

- [x] 10.1 [RED] [CONVERGENCE: contradicts] TASK-009-RED: a frame nested deeper than 64 levels SHALL be rejected with `malformedMessage` before JSON decoding, so a plugin cannot overflow the host stack (`paths: [N1] · tags: security · priority: critical`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [x] 10.2 [GREEN] TASK-009-GREEN: check the nesting depth in `PluginFrameCodec.swift`; verify path tests pass (`paths: [N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [x] 10.3 [REFACTOR] TASK-009-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]

## 11. Unit: Convergence_BoundedQueues

- [x] 11.1 [RED] [CONVERGENCE: partial] TASK-010-RED: helper output is read only on demand, unread input above 32 MiB stops the helper and at most 8 host requests run at once (`paths: [N1] · tags: security · priority: high`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 11.2 [GREEN] TASK-010-GREEN: bound the queues in `PluginProcess.swift` and `PluginSupervisor.swift`; verify path tests pass (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 11.3 [REFACTOR] TASK-010-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]

## 12. Unit: Convergence_IdleStopAfterFailure

- [x] 12.1 [RED] [CONVERGENCE: partial] TASK-011-RED: the idle stop is armed again after a request that fails before being sent (`paths: [N1] · priority: medium`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 12.2 [GREEN] TASK-011-GREEN: re-arm the idle timer on every exit of `PluginSupervisor.request`; verify path tests pass (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 12.3 [REFACTOR] TASK-011-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]

## 13. Unit: Convergence_MissingEntryPointTest

- [x] 13.1 [RED] [CONVERGENCE: missing] TASK-012-RED: cover the helper exit `entryPointMissing` for a signed library without the symbol (`paths: [N2] · tags: security · priority: low`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 13.2 [GREEN] TASK-012-GREEN: the helper already exits with `entryPointMissing`; verify path tests pass without production changes (`paths: [N2]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 13.3 [REFACTOR] TASK-012-REFACTOR: refactor; verify the full suite and fitness budgets stay green (`paths: [N2]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]

## 14. Unit: Convergence_HelperExitReporting

- [x] 14.1 [RED] [CONVERGENCE: contradicts] TASK-013-RED: every helper exit is reported, so pending requests fail on a crash; the fake-clock timeout tests wait for the timer before advancing (`paths: [N1] · tags: security · priority: critical`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 14.2 [GREEN] TASK-013-GREEN: report the exit through `terminationHandler` in `PluginProcess.swift`; verify path tests pass (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
- [x] 14.3 [REFACTOR] TASK-013-REFACTOR: refactor; verify the full suite and fitness budgets stay green over repeated runs (`paths: [N1]`) [Const: SEC-004 (07-security-privacy/authn-authz-and-boundaries.md)]
