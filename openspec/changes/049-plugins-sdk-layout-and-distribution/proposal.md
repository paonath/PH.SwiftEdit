# Proposal: Plugin SDK package, template, packaging and signed catalog

## Why
Plugin authors can only build against the root package, which drags in swift-markdown, SwiftTerm, swift-log and CocoaLumberjack, and there is no way to package, publish or authenticate a plugin. Changes 050 (Plugin Manager), 052 (Snippets plugin) and 053 (font asset pack) need an isolated SDK, a test harness, a packaging format and a signed catalog first (reasoning `005_plugin-manager-and-app-slimming` TASK-02, ADR-04, ADR-05, ADR-08; brief `openspec/briefs/brief-plugins-sdk-layout-and-distribution.md`).

## What Changes
- New package `Plugins/SDK` (`PH.SwiftEdit.PluginSDK`, no external dependencies): `SwiftEditPluginProtocol` and `SwiftEditPluginCore` move here with unchanged product names; new test-support library `SwiftEditPluginTesting` (`PluginTestHarness`, `FakePluginHost`); new executable `plugin-catalog` (merge, sign, verify, keygen; Ed25519 via CryptoKit). Pure manifest, frame codec and Core runtime tests move to `Plugins/SDK/Tests`.
- Root `Package.swift` and `XcodeApp/PH.SwiftEdit.xcodeproj` reference `Plugins/SDK` as a local package.
- `PluginManifest` v1 gains additive fields: `kind` (`library` default, `assets`), optional `entry` (required for `library`, forbidden for `assets`), optional `minAppVersion`, reserved `contributes` (ignored).
- `Plugins/Template` (skeleton plugin package with one action and one harness test), `Plugins/README.md`, `Plugins/catalog-public-key.txt`.
- `Plugins/Scripts/package-plugin.sh` (Release `-Osize` dylib, ad-hoc signature, allowlisted zip, `.sha256`, metadata JSON) and `Plugins/Scripts/make-catalog.sh` (merge + sign `index.json`, `index.json.sig`).
- Workflows: `plugins-release.yml` on `plugin/<id>/v<semver>` tags (build, package, upload, rolling `plugins-catalog` release); `plugins-test.yml` on `Plugins/**` paths; `release.yml` restricted to `v*` tags; `test.yml` cache key includes `Plugins/SDK`.
- `Scripts/test-local.sh`: full local run (root ungated, SDK, Template, packaging, catalog round-trip).
- Constitution 1.11.0 MINOR: `AR-001` recognises `Plugins/SDK` and the test-support target `SwiftEditPluginTesting`.

## Capabilities
- ADDED: `plugin-sdk-and-distribution`.
- MODIFIED: `plugin-runtime-and-isolation` (REQ-001 governed plugin targets, REQ-003 plugin manifest v1).

## Impact
- `Package.swift`, `Package.resolved` (unchanged pins), `Sources/SwiftEditPluginProtocol/` and `Sources/SwiftEditPluginCore/` (moved), `Tests/SwiftEditTests/PluginManifestTests.swift`, `PluginFrameCodecTests.swift`, `PluginCoreRuntimeTests.swift` (moved), `Tests/SwiftEditFitness/ArchitectureImportScanner.swift`, `ArchitectureFitnessTests`, `ConstitutionFitnessTests`, `CIGateFitness`, `XcodeApp/PH.SwiftEdit.xcodeproj/project.pbxproj`, `.github/workflows/*`, new `Plugins/`, `Scripts/test-local.sh`, constitution `01-architecture/module-topology.md`, README and bundled Help (plugin authoring pointer).
- No user-visible app behaviour change; app bundle contents unchanged.

## Security Impact
- Catalog authenticity: Ed25519 signature over `index.json`; private key only in the GitHub secret `PLUGIN_CATALOG_SIGNING_KEY`, passed by environment, never on disk, argv or log.
- Packaging integrity: per-zip SHA-256; zip holds only allowlisted files, no symlinks, no path traversal.
- App release isolation: plugin tags can no longer trigger `release.yml`.
- In-app catalog verification is out of scope (change 050).

## Metadata
- Owner: Paolo Innocenti
- Domain: apple-swift-macos, macos-plugin-isolation, ci-release-engineering
- Reviewer: cyber-security-expert
- Branch: main (implement on feature/plugins-sdk-layout-and-distribution) (implemented: feature/plugins-sdk-layout-and-distribution)
- Manual-Steps: manual-steps.md (lang: it)
- Modifies-Specs: plugin-runtime-and-isolation (REQ-001, REQ-003)
- Constitutional-Rules: [AR-001, AR-005, API-003, API-005, API-006, SEC-003, SEC-005, SEC-008, TEST-001, TEST-006, TEST-008, SDD-001, SDD-006]
- Amends-Constitution: AR-001 (MINOR, 1.11.0)

## Prerequisites
- Change 047 (plugin runtime) archived; change 048 archived (constitution 1.10.0).
- Human approval of the 1.11.0 amendment: given by the owner via qa on 2026-12-22 during this change's Phase 2.
- Brief: `openspec/briefs/brief-plugins-sdk-layout-and-distribution.md`.
