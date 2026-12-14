# Design: Plugin runtime, protocol and isolation

## Context
`SwiftEdit.app` on macOS is unsandboxed, uses Hardened Runtime and is ad-hoc signed (`CODE_SIGN_IDENTITY = "-"`). Hardened Runtime enables library validation, so the app cannot load plugin dylibs. `sandbox-exec` is deprecated and unsupported. `SwiftEditCore` is Foundation-only and shared with iOS. Fitness budgets apply (file <= 800 lines, type <= 25 members, cyclomatic <= 15). Source of decisions: reasoning `004_plugin-system` (ADR-01..03, ADR-08, ADR-09).

## Goals / Non-Goals
- Goals: prove the sandboxed helper (S1); protocol v1 and manifest v1; Plugin.Core runtime; supervisor with crash/hang containment; confined storage; low-cost plugin diagnostics; constitution 1.9.0.
- Non-Goals: install/uninstall, GitHub, consent UI, Plugins menu, settings window (048); extension points and UI schema (049); Snippets migration (050); host-mediated network (048); iOS.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: new targets `SwiftEditPluginProtocol` (library, Foundation only, macOS + iOS compile), `SwiftEditPluginCore` (library product `PH.SwiftEdit.Plugin.Core`, depends on Protocol), `SwiftEditPluginHost` (executable, macOS), `SwiftEditPluginFixture` (test-only dynamic library). `SwiftEditCore` may import `SwiftEditPluginProtocol`; `SwiftEditUI` hosts the supervisor under `#if os(macOS)`.

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- **Single-Reference Lock**: `05-api-contracts/endpoints-and-versioning.md`, `07-security-privacy/authn-authz-and-boundaries.md`
- **API-001..006** (activated): one local channel (pipes to a child helper), schema version on every manifest and `initialize`, `Sendable` DTOs, byte-length and UTF-8 checks, typed errors without paths.
- **SEC-001** (amended): app entitlements unchanged; new `PH.SwiftEdit.PluginHost.entitlements` with `app-sandbox`, `cs.disable-library-validation`, `temporary-exception.files.home-relative-path.read-only` = `/.SwiftEdit/plugins/` only.
- **SEC-004** (amended): the plugin helper is an allowed subprocess.

```mermaid
flowchart LR
    A[SwiftEdit.app] -->|Process + pipes| H[SwiftEditPluginHost sandboxed]
    H -->|dlopen + swiftedit_plugin_main| D[plugin.dylib with Plugin.Core]
    A --> S[PluginSupervisor] --> T[FrameCodec] --> H
    S --> B[PluginStorageBroker] --> F[(data folder)]
    S --> L[PluginDiagnostics] --> G[(Logs/plugins/id.log)]
```

## Decisions
- Only ABI between helper and dylib: `@_cdecl("swiftedit_plugin_main") (Int32 inFD, Int32 outFD, UnsafePointer<CChar> manifestJSON) -> Int32`. Plugin.Core is linked statically into each plugin, so helper and plugins evolve independently.
- Framing `Content-Length` (LSP style), 4 MiB cap, messages `{id?, method, params?, result?, error?}`; protocol version `1`, negotiated as the highest common version.
- Supervisor is an `actor` per plugin with seams `PluginProcessLaunching`, `PluginClock`; reader runs off the main actor; `SIGPIPE` ignored in the app; helper exits on stdin EOF and when the parent pid exits (`kqueue NOTE_EXIT`).
- Helper sets `RLIMIT_CORE=0` and `RLIMIT_NPROC` before `dlopen`; checks the dylib signature with `SecStaticCodeCheckValidity` and refuses unsigned code.
- Storage broker reuses the confinement approach of `SnippetLibraryStore` (standardised URLs, raw symlink checks, atomic writes) in a generic `PluginStorageBroker` in `SwiftEditCore` (Foundation only).
- Diagnostics: new `DiagnosticEvent` cases `plugin.started|stopped|crashed|restarted|autodisabled|timeout|protocol.error|log.dropped`, key `plugin`, value `.plugin(PluginID)`; per-plugin `DDFileLogger` with the existing `RedactingLogFormatter` and label `ph.swiftedit.plugin.<id>`; token bucket in the host, level gate in Plugin.Core.
- Tests that sign and launch real processes run locally only (`SWIFTEDIT_RELEASE_PIPELINE` gate, same policy as change 045).
- KISS: no XPC, no plugin registry or UI here; Rule of Three applies before any plugin class hierarchy.

## Risks / Trade-offs
- Sandboxed helper of an unsandboxed ad-hoc host may not launch or may not dlopen -> Spike S1 is unit 2; failure stops apply and returns to the owner (fallback: IPC-only confinement, needs re-approval).
- `temporary-exception` entitlements block a future Mac App Store submission -> accepted; direct distribution only.
- SwiftPM cannot sign helpers -> `Scripts/build-app.sh` and the Xcode target embed and sign the helper with its entitlements.
- Process per plugin costs memory -> on-demand start and idle stop.

## Migration Plan
Amend the constitution, run the spike, then add protocol, core, helper, supervisor, broker and diagnostics. No user-visible change and no data migration. Rollback: revert the change; no files are created outside temporary test folders.

## Security Review
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: Spike S1 outcome.
