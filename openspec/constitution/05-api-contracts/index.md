---
area: "05-api-contracts"
prefix: "API"
status: "active"
owners: ["spec-sdlc-expert", "swift-macos-expert", "cyber-security-expert"]
---

# Local Plugin IPC Contract Guardrails Mini-Index (`05-api-contracts/`)

## Micro-Files

| Micro-File | Rule IDs | Scope & Inspection Triggers |
| :--- | :--- | :--- |
| `endpoints-and-versioning.md` | `API-001..API-004` | Local plugin IPC as the only activated channel, `MINOR` amendment trigger for `AppIntents`/`XPC`/CLI, `Sendable` DTOs |
| `integration-and-events.md` | `API-005..API-008` | Scoped bookmark & byte-length validation, sanitized `LocalizedError` codes, `ACL` mapping, `MAJOR` breaking evolution |
