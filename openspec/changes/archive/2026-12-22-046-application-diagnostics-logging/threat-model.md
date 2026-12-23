# Threat Model: Application diagnostics logging

## 1. Asset Boundaries & Trust Zones
Assets: document names, paths and contents, dotfile data, the local log directory, the build supply chain. Trust zones: the app process, the user's `~/Library/Logs`, the two third-party packages. Governing rules: `SEC-003`, `SEC-006`, `SEC-008`, `SEC-009`, `SEC-011`, `AR-005`.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | A look-alike or retagged package replaces a dependency | `exact:` versions and committed revisions in both `Package.resolved` files (`SEC-008`) |
| Tampering | The log directory is replaced by a symlink to redirect writes | Refuse file logging when the directory is a symbolic link (`SEC-003`) |
| Repudiation | A save or recovery failure leaves no trace | Timestamped events with error domain and code; errors written synchronously |
| Information Disclosure | Paths, file names or contents reach the log | Closed event, key and value types; fail-closed formatter; home-path scrub; directory `0700`; no unified logging sink (`SEC-006`) |
| Denial of Service | Unbounded log growth, or a tail of the own log that loops | 5 MiB files, 7 files, 30 MiB quota; no event per tail update |
| Elevation of Privilege | Logging adds entitlements, sockets or subprocesses | No entitlement, network or subprocess change (`SEC-001`, `SEC-004`) |

## 3. Abuse Cases & Negative Scenarios
- A dotfile named after a secret is opened: the log shows kind `dotfile` only.
- A file extension carries a client name: the log shows kind `other`.
- An attacker pre-creates the log directory as a symlink: nothing is written through it.
- A library emits a message with a foreign label: it is dropped.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: none
