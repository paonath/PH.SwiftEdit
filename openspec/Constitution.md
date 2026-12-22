---
project_name: "PH.SwiftEdit"
version: "1.11.0"
ratified: "2026-11-17"
last_amended: "2026-12-22"
primary_stack: "Swift 6.4+ / macOS 26+ & iOS 26+ Readiness (SwiftPM + SwiftUI + TextKit 2)"
spec_root: "openspec"
single_reference_lock: true
---

# Constitution: PH.SwiftEdit

## Routing Matrix

| Area | Prefix | Status | Index | Owners | Scope & Core Tenet |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `01-architecture/` | `AR` | `active` | `constitution/01-architecture/index.md` | `swift-macos-expert`, `oop-architecture-expert` | `SwiftEditCore` (`.macOS(.v26), .iOS(.v26)`), `SwiftEditUI` (`#if os`), `AppIcon.appiconset`, `nbgv` (`AR-001..014`) |
| `02-domain/` | `BC` | `active` | `constitution/02-domain/index.md` | `ddd-expert`, `swift-macos-expert`, `spec-sdlc-expert` | `DocumentCore` (`Cmd+D`), `MarkdownLintAndFormat`, `SearchDiffAndBracketEngine`, `WorkspaceAndTabSession` (`BC-001..012`) |
| `03-ui-ux/` | `UI` | `active` | `constitution/03-ui-ux/index.md` | `swift-macos-expert` | Logo E2, Zed-neutral chrome with Purple accents, line icon set, collapsed sidebar, right-col tabs, left `LineNumberGutterView`, `#FFFFFF`/`#000000` canvas, Zoom `50%..300%` (`UI-001..012`) |
| `04-data-persistence/` | `DATA` | `active` | `constitution/04-data-persistence/index.md` | `swift-macos-expert`, `cyber-security-expert` | Zero DB, explicit `Cmd+S` (`LF`/`CRLF`/`CR`), `10` MRU bookmarks, `SessionRecovery` + GC, binary ban (`DATA-001..008`) |
| `05-api-contracts/` | `API` | `active` | `constitution/05-api-contracts/index.md` | `spec-sdlc-expert`, `swift-macos-expert`, `cyber-security-expert` | Local plugin IPC over `SwiftEditPluginHost` pipes only; any other channel requires a `MINOR` amendment (`API-001..008`) |
| `06-testing-fitness/` | `TEST` | `active` | `constitution/06-testing-fitness/index.md` | `swift-macos-expert`, `test-quality-auditor`, `spec-sdlc-expert` | `[RED]->[GREEN]->[REFACTOR]` via `swift test` (`Swift Testing`), static SwiftPM & `AppIcon` fitness, thin `XCUITest` (`TEST-001..008`) |
| `07-security-privacy/` | `SEC` | `active` | `constitution/07-security-privacy/index.md` | `cyber-security-expert` | Sandbox + macOS `network.client` (manual GitHub update check), symlink confinement, directory-only terminals, `SessionRecovery` (`SEC-001..012`) |
| `08-sdd-governance/` | `SDD` | `active` | `constitution/08-sdd-governance/index.md` | `spec-sdlc-expert`, `qa-agent` | 6-artifact `[<PREFIX>-###]` traceability, structural-first tasks, SemVer amendments, `--converge` (`SDD-001..010`) |

## Sync Impact Report

| Version | Date | Touched Rules | Sync Status |
| :--- | :--- | :--- | :--- |
| `1.0.0` | `2026-11-17` | `AR-001..SDD-010 ratified via 001_project-constitution bootstrap` | `index.yml synced` |
| `1.1.0` | `2026-11-17` | `AR-001..014, BC-001..012, UI-001..012, DATA-001..008, TEST-003..008, SEC-001..012 (Rework 1.1)` | `index.yml synced` |
| `1.2.0` | `2026-11-17` | `AR-001, UI-001, UI-002, TEST-007, SDD-003 (Concept E2 Brand Logo & macOS/iOS AppIcon.appiconset integration)` | `index.yml synced` |
| `1.3.0` | `2026-11-18` | `UI-001, DATA-004, SEC-004 (Collapsed sidebar, right-col tabs, left LineNumberGutterView, LF/CRLF/CR + 10 MRU, directory-only NSWorkspace Finder/Terminal/iTerm2)` | `index.yml synced` |
| `1.4.0` | `2026-11-21` | `UI-002 (Monospaced editor typography becomes the default; user-selectable system font or bundled OpenDyslexic for editor and interface)` | `index.yml synced` |
| `1.5.0` | `2026-11-21` | `SEC-001, SEC-004 (Approved macOS network.client entitlement strictly for user-initiated GitHub Releases HTTPS check; expanded allowlisted macOS terminals)` | `index.yml synced` |
| `1.6.0` | `2026-11-22` | `AR-005, SEC-001, SEC-004 (Allow SwiftTerm SPM dependency in SwiftEditUI and unsandboxed Hardened Runtime on macOS direct distribution for embedded PTY terminal)` | `index.yml synced` |
| `1.7.0` | `2026-11-23` | `UI-001 (Zed-neutral chrome with Purple accent tokens, unchanged Concept E2 logo, in-code line icon set replacing SF Symbols)` | `index.yml synced` |
| `1.8.0` | `2026-12-14` | `AR-005 (Allow exact-pinned swift-log and CocoaLumberjack in SwiftEditUI for file-only diagnostics; record the SwiftTerm allowance from 1.6.0)` | `index.yml synced` |
| `1.9.0` | `2026-12-14` | `API-001, AR-001, SEC-001, SEC-004 (Activate 05-api-contracts for local plugin IPC; plugin targets; helper-only entitlements; sandboxed plugin helper subprocess)` | `index.yml synced` |
| `1.10.0` | `2026-12-22` | `AR-001 (Test-only SwiftEditFitness target holds architecture, packaging and size fitness code; shipped targets carry none)` | `index.yml synced` |
| `1.11.0` | `2026-12-22` | `AR-001 (Zero-dependency Plugins/SDK package owns SwiftEditPluginProtocol, SwiftEditPluginCore and the test-only SwiftEditPluginTesting; plugin packages depend only on it)` | `index.yml synced` |
