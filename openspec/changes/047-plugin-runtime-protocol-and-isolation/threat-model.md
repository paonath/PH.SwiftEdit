# Threat Model: Plugin runtime, protocol and isolation

## 1. Asset Boundaries & Trust Zones
Assets: open documents, files in the user's home, plugin data folders, the app process and its entitlements, the log directory. Trust zones: `SwiftEdit.app` (trusted host), `SwiftEditPluginHost` (sandboxed, runs untrusted plugin code), plugin dylibs (untrusted), the IPC pipes (boundary). Governing rules: `API-001..006`, `SEC-001`, `SEC-003`, `SEC-004`, `SEC-006`.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | A plugin claims another plugin's id to reach its data folder | The supervisor binds each helper to one installed id and data folder at launch; ids validated `[a-z0-9.-]{3,64}` |
| Tampering | Plugin writes outside its data folder through `..`, absolute paths or symlinks | Storage broker resolves and confines every path, rejects symlinks and escapes (`SEC-003`) |
| Repudiation | Crash or kill leaves no trace | Closed `plugin.crashed/restarted/autodisabled/timeout/protocol.error` events with plugin id and counts |
| Information Disclosure | Plugin reads home files or sends data out | Helper App Sandbox, no network entitlement, read-only exception only for `~/.SwiftEdit/plugins/`; plugin free text only in its own log file; app log keeps closed values (`SEC-006`) |
| Denial of Service | Oversized frames, floods, infinite loops, fork bombs, zombie helpers | 4 MiB frame cap, bounded queues, request timeouts with SIGTERM/SIGKILL, rlimits, 200 msg/s log bucket, helper exits on stdin EOF |
| Elevation of Privilege | Library-validation exception reaches the app | Fitness test rejects `disable-library-validation` and `temporary-exception` keys in app entitlements; only the helper file may carry them (`SEC-001`) |

## 3. Abuse Cases & Negative Scenarios
- A plugin segfaults during a request: the request fails with `pluginCrashed`, the app keeps running.
- A plugin never answers: cancel, then SIGTERM after 2 s, then SIGKILL after 2 s.
- A plugin sends a 1 GiB `Content-Length`: the frame is rejected before allocation and the helper is stopped.
- A plugin asks the broker for `../../.ssh/id_ed25519`: rejected with a typed error, no path in the log.
- A plugin logs 10,000 lines per second: 200 are written, one drop counter event is recorded.
- An unsigned dylib is placed in the plugin folder: the helper refuses to load it.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: Spike S1 must confirm the helper sandbox on an ad-hoc signed, unsandboxed host before units 3-8.
