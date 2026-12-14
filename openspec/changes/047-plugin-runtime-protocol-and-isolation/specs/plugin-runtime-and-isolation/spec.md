# Spec Delta: Plugin runtime and isolation

## Purpose
Run each PH.SwiftEdit plugin in its own sandboxed helper process on macOS, talk to it through a versioned framed JSON protocol, and supervise it so that a faulty plugin can never crash, block or expose the editor.

## ADDED Requirements

### Requirement: REQ-001 Governed plugin targets and entitlements
The constitution SHALL be at 1.9.0 with `05-api-contracts` active for local plugin IPC only, the manifest SHALL declare the plugin targets, and only the helper entitlements file MAY contain `cs.disable-library-validation` and the read-only `~/.SwiftEdit/plugins/` exception. [AR-001][AR-005][API-001][API-002][SEC-001][SDD-006]

#### Scenario: P1 Plugin targets and helper entitlements accepted
- **Path**: P1
- **Trait**: positive
- **GIVEN** constitution 1.9.0, the manifest with `SwiftEditPluginProtocol`, `SwiftEditPluginCore` and `SwiftEditPluginHost`, and the helper entitlements file
- **WHEN** the architecture, constitution and entitlements fitness tests run
- **THEN** no violation is reported

#### Scenario: N1 Relaxation on the app rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** `PH.SwiftEdit.macOS.entitlements` containing `cs.disable-library-validation`, or a helper entitlements file without `app-sandbox`
- **WHEN** the entitlements fitness validator runs
- **THEN** one violation is reported for each file

### Requirement: REQ-002 Sandboxed helper loads plugin library
WHEN the supervisor launches `SwiftEditPluginHost` for an installed plugin, the helper SHALL run in its own App Sandbox, load the signed plugin dylib, call `swiftedit_plugin_main` and exchange frames over stdin and stdout. IF the dylib is unsigned or missing the entry symbol, THEN the helper SHALL exit with a typed code without running plugin code. [SEC-001][SEC-004][API-003]

#### Scenario: P1 Ad-hoc helper loads ad-hoc dylib
- **Path**: P1
- **Trait**: positive
- **GIVEN** an ad-hoc signed helper with its entitlements and an ad-hoc signed fixture dylib in a temporary plugins folder
- **WHEN** the helper is launched and receives `initialize`
- **THEN** it answers `initialized` with the negotiated protocol version

#### Scenario: N1 Sandbox denies home access
- **Path**: N1
- **Trait**: security
- **GIVEN** the fixture plugin asked to read a file in `~/Documents` and to open a TCP connection
- **WHEN** the request runs inside the helper
- **THEN** both operations fail and the plugin reports permission denied

#### Scenario: N2 Unsigned dylib refused
- **Path**: N2
- **Trait**: security
- **GIVEN** an unsigned fixture dylib
- **WHEN** the helper is launched
- **THEN** it exits with code `libraryRejected` and no `initialized` frame is sent

### Requirement: REQ-003 Plugin manifest v1
The `SwiftEditPluginProtocol` target SHALL decode `manifest.json` schema version 1 into an immutable `Sendable` value and SHALL reject a manifest larger than 64 KiB, an id outside `[a-z0-9.-]{3,64}`, a non-SemVer version, an entry name with a path separator, or a protocol range that excludes the host protocol. [API-003][API-004][API-005]

#### Scenario: P1 Valid manifest decoded
- **Path**: P1
- **Trait**: positive
- **GIVEN** a manifest with id `it.ph.fixture`, version `1.0.0`, protocol range `1..1` and entry `fixture.dylib`
- **WHEN** it is decoded
- **THEN** the manifest value holds those fields and the declared capabilities

#### Scenario: N1 Invalid manifest rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** a manifest with entry `../evil.dylib`, or id `Bad Id`, or protocol range `2..3`
- **WHEN** it is decoded
- **THEN** decoding fails with the matching typed error and no path appears in the error

### Requirement: REQ-004 Bounded frame codec
The frame codec SHALL encode each message as `Content-Length: N` header, blank line and UTF-8 JSON body, SHALL reassemble frames split across reads, and SHALL reject a declared length above 4 MiB before allocating it, a malformed header, or invalid UTF-8. [API-005][API-006]

#### Scenario: P1 Split frames reassembled
- **Path**: P1
- **Trait**: positive
- **GIVEN** two frames delivered in five arbitrary chunks
- **WHEN** the decoder consumes them
- **THEN** exactly two messages are produced in order

#### Scenario: N1 Oversized or malformed frame rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** a header `Content-Length: 1073741824`, a header without length, or a body with invalid UTF-8
- **WHEN** the decoder consumes it
- **THEN** it fails with `frameTooLarge`, `malformedHeader` or `invalidEncoding` without allocating the body

### Requirement: REQ-005 Plugin.Core runtime
`SwiftEditPluginCore` SHALL let a plugin export one type conforming to `SwiftEditPlugin`, SHALL negotiate the protocol on `initialize`, route requests to the plugin and answer every request with a result or a typed error, and SHALL apply the configured log level before serialising log messages. [API-003][API-004][API-006]

#### Scenario: P1 Action routed to plugin
- **Path**: P1
- **Trait**: positive
- **GIVEN** the fixture plugin initialised over an in-memory transport
- **WHEN** the host sends `action.invoke` for `fixture.echo`
- **THEN** the response carries the plugin result with the same request id

#### Scenario: N1 Unknown method and plugin error
- **Path**: N1
- **Trait**: negative
- **GIVEN** the initialised fixture plugin
- **WHEN** the host sends an unknown method, or an action whose handler throws
- **THEN** the response is `methodNotFound` or `pluginError` with the same request id and the runtime keeps serving

### Requirement: REQ-006 Supervised plugin lifecycle
The plugin supervisor SHALL start a helper on the first request, stop it after 120 s idle, time out requests (5 s default, at most 30 s declared) with cancel, SIGTERM after 2 s and SIGKILL after 2 s, fail pending requests within 100 ms of a crash, restart with back-off 1, 4 and 16 s, and disable the plugin after 3 crashes in 10 minutes, without blocking the main actor. [SEC-004][API-006]

#### Scenario: P1 On-demand start and idle stop
- **Path**: P1
- **Trait**: positive
- **GIVEN** an enabled plugin with no running helper and a fake clock
- **WHEN** a request is sent and the clock advances 121 s without further requests
- **THEN** one helper was launched, the request succeeded and the helper was asked to shut down

#### Scenario: N1 Crash and hang contained
- **Path**: N1
- **Trait**: security
- **GIVEN** a fake helper that crashes with a pending request, and another that never answers
- **WHEN** the supervisor observes the exit and the timeout
- **THEN** the pending request fails with `pluginCrashed`, the hung helper receives cancel, SIGTERM and SIGKILL in order, and the third crash in 10 minutes disables the plugin

### Requirement: REQ-007 Confined plugin storage
The storage broker SHALL serve `storage.list`, `storage.read`, `storage.readPrefix` (batch) and `storage.write` only inside the plugin data folder, SHALL cap reads at 1 MiB per file, and IF a relative path contains `..`, is absolute, or resolves through a symbolic link outside the folder, THEN it SHALL reject the request with a typed error that contains no path. [SEC-003][API-006]

#### Scenario: P1 Data folder access
- **Path**: P1
- **Trait**: positive
- **GIVEN** a data folder with three Markdown files
- **WHEN** the plugin lists it, reads 64 KiB prefixes of all three in one call and writes a fourth file atomically
- **THEN** it receives three entries, three prefixes and the fourth file exists

#### Scenario: N1 Escape attempts rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** requests for `../x`, `/etc/hosts` and a symlink in the folder pointing to `~/.ssh`
- **WHEN** the broker handles them
- **THEN** each is rejected with `storageScopeViolation` and nothing outside the folder is read or written

### Requirement: REQ-008 Plugin diagnostics without slowdown
The app log SHALL record only closed `plugin.*` events with a validated plugin id, count, error code and version; plugin log messages SHALL go to `~/Library/Logs/PH.SwiftEdit/plugins/<id>.log` (1 MiB, 3 files), capped at 4 KiB each and 200 per second per plugin, written off the main actor, with one drop-count event per second on overflow. [SEC-006][TEST-006]

#### Scenario: P1 Events and plugin log written
- **Path**: P1
- **Trait**: positive
- **GIVEN** a recording reporter and a temporary log directory
- **WHEN** a plugin starts, logs one info line and crashes
- **THEN** `plugin.started` and `plugin.crashed` are reported with the plugin id and the line is in `<id>.log` with the home path replaced by `~`

#### Scenario: N1 Flood throttled
- **Path**: N1
- **Trait**: security
- **GIVEN** a plugin sending 10,000 log messages within one second, one of them 64 KiB long
- **WHEN** the diagnostics sink receives them
- **THEN** at most 200 are written, the long one is truncated to 4 KiB, one `plugin.log.dropped` event carries the count and no plugin text reaches the app log
