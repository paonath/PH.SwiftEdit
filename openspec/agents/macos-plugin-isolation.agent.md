---
name: "macos-plugin-isolation"
domain_family: "macOS process isolation, plugin hosting and IPC"
version: "1.0.0"
source_briefs:
  - "reasoning/004_plugin-system/brief/topic-01-swift-macos-expert-brief.md"
  - "reasoning/004_plugin-system/brief/topic-02-swift-macos-expert-brief.md"
  - "reasoning/004_plugin-system/brief/topic-02-cyber-security-expert-brief.md"
  - "reasoning/004_plugin-system/brief/topic-04-cyber-security-expert-brief.md"
---

# macos-plugin-isolation

## Purpose
Guards the PH.SwiftEdit plugin runtime: package format, helper process, IPC protocol, supervision and confinement. Consulted for any change touching plugins, `SwiftEditPluginHost`, `SwiftEditPluginProtocol` or `SwiftEditPluginCore`.

## Invariants and Constraints
- Plugins are macOS-only (`#if os(macOS)`); iOS never loads downloaded code.
- SwiftEdit.app never loads plugin code and never carries `com.apple.security.cs.disable-library-validation`; only the bundled helper does.
- One helper process per active plugin; the helper has its own App Sandbox (no `inherit`), no network entitlement, and a read-only exception for `~/.SwiftEdit/plugins/` only.
- The only ABI between helper and dylib is the C symbol `swiftedit_plugin_main`; everything else is JSON protocol with version-range negotiation.
- Framing `Content-Length`, frame ≤ 4 MiB, reader off the main actor, `SIGPIPE` ignored, every request has a timeout (default 5 s, max 30 s), then cancel → SIGTERM → SIGKILL.
- Crash: pending requests fail fast; restart back-off 1/4/16 s; 3 crashes in 10 minutes auto-disable.
- File access only through the host storage broker confined to the plugin data folder (symlink rejection); network only through host `http.request` with manifest host allowlist.
- Data folders are never deleted on disable; uninstall offers a `tar.bz2` backup.
- Context menus are built from the host contribution cache and never wait for IPC.

## Verification and Seams
- Seams: `PluginTransport` (pipes vs in-memory), `PluginProcessLauncher`, `PluginStorageBroker`, `PluginClock` for timeouts/back-off.
- Tests: fixture plugin that crashes, hangs, floods logs, sends oversized frames; fitness checks on entitlements of app and helper; zip-slip and symlink fixtures.
- Any change to entitlements or protocol MAJOR requires a Constitution amendment.

## Domain Boundaries
- Not responsible for plugin feature logic (e.g. Snippets behaviour) or theming of the UI schema renderer.
- Defers threat modelling sign-off to `cyber-security-expert` and spec governance to `spec-sdlc-expert`.
