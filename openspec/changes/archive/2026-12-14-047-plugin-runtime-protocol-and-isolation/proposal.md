# Proposal: Plugin runtime, protocol and isolation

## Why
PH.SwiftEdit needs a plugin system (reasoning `004_plugin-system`) in which a faulty plugin can never crash or slow the editor. Every later step (plugin manager, extension points, Snippets as a plugin) depends on a runtime that loads plugin code outside the app process, talks to it through a versioned protocol and supervises it. The sandbox model is unverified on an ad-hoc signed, unsandboxed host, so it must be proven first.

## What Changes
- Amend the constitution to 1.9.0 (MINOR): activate `05-api-contracts` for a local-only plugin IPC channel, allow the plugin targets (`AR-001`), helper-only entitlements (`SEC-001`) and the plugin helper subprocess (`SEC-004`), with fitness checks.
- Spike S1 as a fail-closed gate: a bundled `SwiftEditPluginHost` helper with its own App Sandbox and `cs.disable-library-validation` loads an ad-hoc signed fixture dylib.
- New SwiftPM targets: `SwiftEditPluginProtocol` (Foundation-only DTOs: manifest v1, message envelope, frame codec), `SwiftEditPluginCore` (product `PH.SwiftEdit.Plugin.Core`, statically linked into plugins), executable `SwiftEditPluginHost`, test fixture plugin.
- `SwiftEditUI` (macOS only): `PluginSupervisor` (on-demand launch, idle stop, timeouts, crash handling, back-off, auto-disable), `PluginStorageBroker` confined to the plugin data folder, plugin diagnostics (closed `plugin.*` events, per-plugin rate-limited log file).
- No user-visible menu yet: install, Plugins menu and UI arrive in 048/049.

## Capabilities
- New Capabilities: `plugin-runtime-and-isolation`
- Modified Capabilities: None

## Impact
`Package.swift`, both `Package.resolved` files, new `Sources/SwiftEditPluginProtocol/`, `Sources/SwiftEditPluginCore/`, `Sources/SwiftEditPluginHost/`, `Sources/SwiftEditUI/Plugins/`, test fixture plugin, `XcodeApp/` (helper embedded in `Contents/Helpers`, `PH.SwiftEdit.PluginHost.entitlements`), `Scripts/build-app.sh`, `DiagnosticsReporting.swift`, `ArchitectureImportScanner`, entitlements and constitution fitness tests, constitution files, README/Help, `CHANGELOG.md`. Brief: `openspec/briefs/brief-plugin-runtime-protocol-and-isolation.md`.

## Security Impact
Introduces execution of third-party code, a subprocess and a library-validation exception. Controls: the exception exists only on the sandboxed helper, never on `SwiftEdit.app` (`SEC-001`); the helper has no network and no home access except read-only `~/.SwiftEdit/plugins/`; file access is brokered with symlink confinement (`SEC-003`); frames, timeouts and logs are bounded; app logs keep closed values (`SEC-006`).

## Metadata
- Owner: Paolo Innocenti
- Domain: apple-swift-macos, macos-plugin-isolation
- Reviewer: cyber-security-expert
- Branch: main (implement on feature/plugin-runtime) (implemented: feature/plugin-runtime)
- Manual-Steps: manual-steps.md (lang: it)
- Modifies-Specs: none
- Constitutional-Rules: [AR-001, AR-002, AR-003, AR-004, AR-005, API-001, API-002, API-003, API-004, API-005, API-006, SEC-001, SEC-003, SEC-004, SEC-006, TEST-001, TEST-003, TEST-006, SDD-001, SDD-005, SDD-006, SDD-007]
- Amends-Constitution: API-001 (MINOR), AR-001 (MINOR), SEC-001 (MINOR), SEC-004 (MINOR)

## Prerequisites
- Human approval of the 1.9.0 amendment: given by the owner in reasoning `004_plugin-system` (TOPIC-06 review and final validation, 2026-12-14).
- Spike S1 (unit 2) passes before units 3-8 start; otherwise apply halts and returns to the owner.
