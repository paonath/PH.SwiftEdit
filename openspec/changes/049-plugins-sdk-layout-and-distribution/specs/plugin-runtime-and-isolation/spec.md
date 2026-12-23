# Spec Delta: plugin-runtime-and-isolation

## Purpose
Keep the plugin runtime governance and the manifest v1 contract aligned with the move of the protocol and Core targets into the zero-dependency `Plugins/SDK` package and with the additive manifest fields used by asset packs and the catalog.

## MODIFIED Requirements

### Requirement: REQ-001 Governed plugin targets and entitlements
The constitution SHALL be at 1.11.0 or later with `05-api-contracts` active for local plugin IPC only, `Plugins/SDK` SHALL declare `SwiftEditPluginProtocol` and `SwiftEditPluginCore`, the root manifest SHALL declare `SwiftEditPluginHost` and the fixture, and only the helper entitlements file MAY contain `cs.disable-library-validation` and the read-only `~/.SwiftEdit/plugins/` exception. [AR-001][AR-005][API-001][API-002][SEC-001][SDD-006]
Security-Waiver: no control is weakened; only the package that declares the protocol and Core targets moves, and both entitlement checks and their scenarios stay unchanged.

#### Scenario: P1 Plugin targets and helper entitlements accepted
- **Path**: P1
- **Trait**: positive
- **GIVEN** constitution 1.11.0, `Plugins/SDK` with `SwiftEditPluginProtocol` and `SwiftEditPluginCore`, the root manifest with `SwiftEditPluginHost`, and the helper entitlements file
- **WHEN** the architecture, constitution and entitlements fitness tests run
- **THEN** no violation is reported

#### Scenario: N1 Relaxation on the app rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** `PH.SwiftEdit.macOS.entitlements` containing `cs.disable-library-validation`, or a helper entitlements file without `app-sandbox`
- **WHEN** the entitlements fitness validator runs
- **THEN** one violation is reported for each file

### Requirement: REQ-003 Plugin manifest v1
The `SwiftEditPluginProtocol` target SHALL decode `manifest.json` schema version 1 into an immutable `Sendable` value with `kind` defaulting to `library`, and SHALL reject a manifest larger than 64 KiB, an id outside `[a-z0-9.-]{3,64}`, a non-SemVer `version` or `minAppVersion`, an unknown `kind`, a `library` without `entry`, an `assets` manifest with `entry`, an entry name with a path separator, or a protocol range that excludes the host protocol. [API-003][API-004][API-005]
Security-Waiver: every existing rejection is kept; the change adds rejections (unknown kind, asset pack with code entry, invalid minAppVersion) and makes `entry` optional only for code-free asset packs.

#### Scenario: P1 Valid manifest decoded
- **Path**: P1
- **Trait**: positive
- **GIVEN** a manifest with id `it.ph.fixture`, version `1.0.0`, protocol range `1..1`, entry `fixture.dylib` and no `kind`, and an asset manifest with `kind: assets`, no entry, `minAppVersion: 0.2.0` and a `contributes` object
- **WHEN** they are decoded
- **THEN** the first is a `library` holding those fields and capabilities, and the second is an `assets` manifest without entry with `contributes` ignored

#### Scenario: N1 Invalid manifest rejected
- **Path**: N1
- **Trait**: security
- **GIVEN** a manifest with entry `../evil.dylib`, or id `Bad Id`, or protocol range `2..3`, or `kind: script`, or `kind: assets` with entry `x.dylib`, or a library without entry, or `minAppVersion: latest`
- **WHEN** it is decoded
- **THEN** decoding fails with the matching typed error (`invalidEntry`, `invalidID`, `unsupportedProtocol`, `invalidKind`, `invalidVersion`) and no path appears in the error
