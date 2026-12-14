# Brief: Plugin runtime, protocol and isolation

- branch: "main" (implement on `feature/plugin-runtime`)
- change: `openspec/changes/047-plugin-runtime-protocol-and-isolation`
- modifies_specs: none (new capability `plugin-runtime-and-isolation`)
- source: `reasoning/004_plugin-system` (README.ai.md TASK-00..02, topic-01/02/06 consensus, ADR-01..03, ADR-08, ADR-09)
- experts: `swift-macos-expert`, `macos-plugin-isolation` (cached profiles), `oop-architecture-expert`, `cyber-security-expert`, `spec-sdlc-expert`
- follow-ups (not in this change): 048 manager/install/menu + host-mediated network, 049 extension points + UI schema, 050 snippets as plugin

## Interview decisions (2026-12-14)
| Topic | Decision |
| :--- | :--- |
| Scope | Only 047 now; 048-050 after the spike outcome |
| Spike S1 | First unit, fail-closed gate: if the sandboxed ad-hoc helper cannot load an ad-hoc dylib, `myspec-apply` stops and returns to the owner |
| Constitution | 1.9.0 MINOR approved in reasoning 004: activate `05-api-contracts` (local plugin IPC only), `AR-001` plugin targets, `SEC-001` helper-only entitlements, `SEC-004` plugin helper subprocess, `TEST` fitness |
| Platform | macOS only (`#if os(macOS)`); iOS unchanged |
| Runbook | Italian |

## Units and path matrix
| Unit | Positive | Negative |
| :--- | :--- | :--- |
| ConstitutionAmendment | P1 1.9.0 governance + fitness accept plugin targets and helper entitlements | N1 app entitlements with `disable-library-validation` rejected; N2 helper without app-sandbox rejected |
| HelperSandboxGate (S1) | P1 sandboxed ad-hoc helper loads ad-hoc dylib, one frame round-trip | N1 helper cannot read `~/Documents`; N2 unsigned dylib refused |
| PluginManifest | P1 valid manifest v1 decodes | N1 bad id / oversized / incompatible protocol rejected |
| FrameCodec | P1 split frames reassembled | N1 frame > 4 MiB, bad header, invalid UTF-8 rejected |
| PluginCoreRuntime | P1 initialize/action routed to plugin | N1 unknown method → typed error, plugin throw → error response |
| PluginSupervisor | P1 on-demand start, idle stop | N1 crash fails pending fast; hang → cancel/SIGTERM/SIGKILL; 3 crashes/10 min auto-disable |
| PluginStorageBroker | P1 list/read/write inside data folder | N1 `..`, absolute path, symlink escape rejected |
| PluginDiagnostics | P1 closed `plugin.*` events + per-plugin file | N1 flood throttled to 200/s with drop counter; free text never in app log |
