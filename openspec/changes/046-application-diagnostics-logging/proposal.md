# Proposal: Application diagnostics logging

## Why
SwiftEdit has no logging at all. Failures in save, open, session recovery and update checks surface only as transient status banners, so a problem cannot be diagnosed after the fact.

## What Changes
- Add `apple/swift-log` 1.18.0 and `CocoaLumberjack` 3.10.0 with exact pins, used only by `SwiftEditUI`.
- Add a closed diagnostic port `DiagnosticsReporting` to `SwiftEditCore` (Foundation only).
- Write redacted, rotating log files under `~/Library/Logs/PH.SwiftEdit` (no unified logging sink).
- Report main events: launch, open, save, session recovery, log tail, update check.
- Add the Help menu command `Show Log Files`.
- Amend `AR-005` to allowlist the two packages and record the existing `SwiftTerm` allowance.

## Capabilities
- New Capabilities: `application-diagnostics-logging`
- Modified Capabilities: None

## Impact
`Package.swift`, both `Package.resolved` files, `ArchitectureImportScanner`, `ArchitectureFitnessTests`, new `Diagnostics` (Core) and `Logging` (UI) folders, `SwiftEditWorkbenchModel` dependencies and lifecycle extensions, `SwiftEditCommands`, `XcodeApp/SwiftEditApp.swift`, constitution, README, bundled Help, `CHANGELOG.md`. Brief: `openspec/briefs/brief-application-diagnostics-logging.md`.

## Security Impact
New persistent data at rest and two new third-party packages. Metadata is restricted to closed types so document names, paths and contents cannot be passed (`SEC-006`). No network or entitlement change (`SEC-001`, `SEC-004`, `SEC-011`: logs stay local, nothing is transmitted).

## Metadata
- Owner: Paolo Innocenti
- Domain: apple-swift-macos
- Reviewer: cyber-security-expert
- Branch: main (implemented: feature/app-logging)
- Manual-Steps: manual-steps.md (lang: it)
- Modifies-Specs: none
- Constitutional-Rules: [AR-002, AR-003, AR-004, AR-005, SEC-003, SEC-006, SEC-008, SEC-009, SEC-011, TEST-001, TEST-003, TEST-006, TEST-008, SDD-001, SDD-003]
- Amends-Constitution: MINOR (AR-005)

## Prerequisites
- Human approval of the `AR-005` amendment: given by the owner in the planning interview on 2026-12-14.
