---
slug: "plugins-sdk-layout-and-distribution"
change_id: "049-plugins-sdk-layout-and-distribution"
branch: "main (implement on feature/plugins-sdk-layout-and-distribution)"
source_reasoning: "reasoning/005_plugin-manager-and-app-slimming (TASK-02, ADR-04, ADR-05, ADR-08; TOPIC-03, TOPIC-06)"
modifies_specs: ["plugin-runtime-and-isolation"]
adds_capabilities: ["plugin-sdk-and-distribution"]
constitution_amendment: "1.11.0 MINOR: AR-001 recognises the zero-dependency Plugins/SDK package and the SwiftEditPluginTesting test-support target (approved by the owner via qa, 2026-12-22)"
experts: ["macos-plugin-isolation", "oop-architecture-expert", "shell-expert", "test-quality-auditor", "cyber-security-expert"]
manual_steps_language: "it"
---

# Brief: Plugin SDK Package, Template, Packaging and Signed Catalog

## Context
- Baseline `main@840df52` (reasoning baseline `80c0931` + change 048: fitness code now in `Tests/SwiftEditFitness`; constitution 1.10.0).
- Root `Package.swift` declares `SwiftEditPluginProtocol` (4 files), `SwiftEditPluginCore` (5 files, product `PH.SwiftEdit.Plugin.Core`), `SwiftEditPluginHost`, fixture dylib `Tests/SwiftEditPluginFixture`. A plugin depending on the root package would resolve swift-markdown, SwiftTerm, swift-log and CocoaLumberjack.
- `XcodeApp/PH.SwiftEdit.xcodeproj` has one `XCLocalSwiftPackageReference ".."` and uses products `SwiftEditPluginProtocol` and `PH.SwiftEdit.Plugin.Core`; SwiftPM cannot re-export a dependency's product, so the project needs a second local reference `../Plugins/SDK`.
- `PluginManifest` v1: `entry: String` required; unknown keys ignored; errors are value-free (`API-006`). `entry` is read only in `PluginManifestTests`.
- `.github/workflows/release.yml` triggers on every tag (`"*"`): a `plugin/<id>/v<semver>` tag would start an app release.
- `ScriptedPluginTransport` in `PluginCoreRuntimeTests` is the seed of the public in-memory test harness.
- `ArchitectureImportScanner` lists root targets including `SwiftEditPluginProtocol` and `SwiftEditPluginCore`.

## Decisions (qa, 2026-12-22)
- Scope confirmed: `Plugins/SDK` zero-dep package with moved Protocol and Core (product names unchanged) and new `SwiftEditPluginTesting`; pure SDK tests (manifest, frame codec, Core runtime) move to `Plugins/SDK/Tests`; host, supervisor, storage, diagnostics and sandbox tests stay in the root package.
- Manifest additive fields: `kind` (`library` default, `assets`), `entry` optional only for `assets`, `minAppVersion` optional, `contributes` reserved and ignored.
- Tooling: `Plugins/Template`, `Plugins/Scripts/package-plugin.sh`, `Plugins/Scripts/make-catalog.sh` with Ed25519 signing through CryptoKit, `plugins-release.yml` on `plugin/<id>/v<semver>` tags, `release.yml` restricted to `v*`, path-filtered plugin CI, `Scripts/test-local.sh`.
- In-app signature verification stays in change 050.
- Constitution 1.11.0 MINOR (AR-001) approved; change 050 amendment becomes 1.12.0.
- Manual runbook in Italian.

## Design refinements (agent, within confirmed scope)
- Catalog merge, sign, verify and keygen live in an executable target `plugin-catalog` of `Plugins/SDK` (not a product linked by the app), so they are unit-testable with `@testable import`; `make-catalog.sh` is a thin wrapper around `swift run --package-path Plugins/SDK plugin-catalog`.
- Path filtering uses a separate workflow `plugins-test.yml` (`paths: Plugins/**`) instead of a third-party paths-filter action; `test.yml` keeps running on every change because the root package depends on `Plugins/SDK`.

## Domain Expert Notes
- `macos-plugin-isolation`: helper ABI unchanged (`swiftedit_plugin_main`); `kind: assets` never reaches the helper; asset packs must not declare `entry`.
- `oop-architecture-expert`: dependency direction `App → SDK ← Plugin`; wire types only in `SwiftEditPluginProtocol`; plugins never import `SwiftEditCore`/`SwiftEditUI`.
- `shell-expert`: `set -euo pipefail`, quoted paths, no `eval`, outputs only under `.tmp/output/`, secret only via environment.
- `test-quality-auditor`: L0/L1 in CI; packaging script and full local run are L2 (gated by `ReleasePipelineTestGate`, listed in `CIGateFitness`).
- `cyber-security-expert`: Ed25519 over exact `index.json` bytes; private key never on disk, argv or log; zip contains only allowlisted files and no symlinks.

## Pillars
- **Behaviour**: root and Xcode builds resolve `Plugins/SDK` by path; `swift build --package-path Plugins/Template` resolves only `Plugins/SDK`; `package-plugin.sh` produces `<id>-<version>.zip`, `.sha256` and metadata JSON; `make-catalog.sh` produces `index.json` and `index.json.sig`.
- **Boundaries**: library without `entry`, assets with `entry`, unknown `kind`, invalid `minAppVersion` → typed error; tag id/version different from manifest → workflow fails before upload; catalog larger than 1 MiB, duplicate id, non-HTTPS-GitHub URL, bad SHA-256 → merge fails; missing signing key → fail closed.
- **Seams**: `SwiftEditPluginTesting.PluginTestHarness` (in-memory transport + `FakePluginHost` storage map); catalog logic as pure functions over `Data`; scripts tested against temp fixtures.
- **Security**: STRIDE in threat model; `[Security]` tests stay ungated.

## Behaviour Contracts
```gherkin
Scenario: P1 Plugin packages build against the SDK only
  Given a clean checkout
  When swift build runs for Plugins/SDK and Plugins/Template
  Then only Plugins/SDK is resolved and no root dependency is cloned

Scenario: N1 A forbidden dependency is reported
  Given Plugins/SDK/Package.swift with an external dependency, or Plugins/Template depending on the root package
  When the SDK topology fitness check runs
  Then it reports the offending package

Scenario: P2 Additive manifest fields decode
  Given manifests with no kind, kind assets without entry, a contributes object and minAppVersion 0.2.0
  When they are decoded
  Then kind defaults to library, the asset manifest has no entry and contributes is ignored

Scenario: N2 Invalid kind and entry combinations rejected
  Given a library without entry, an asset pack with entry, kind "script", or minAppVersion "latest"
  When they are decoded
  Then decoding fails with invalidEntry, invalidKind or invalidVersion

Scenario: P3 Harness runs a plugin action with fake storage
  Given a test plugin and a FakePluginHost holding two files
  When PluginTestHarness invokes an action that lists storage
  Then the result holds both names and the recorded host requests

Scenario: N3 Harness reports typed errors
  Given the harness with an unknown action, a throwing handler, or a host method the fake does not serve
  When the action is invoked
  Then it returns methodNotFound or pluginError with the request id

Scenario: P4 Template plugin passes its own test
  Given Plugins/Template
  When swift test runs in that package
  Then template.hello answers through the harness

Scenario: P5 Library and asset plugins are packaged
  Given the Template package and an asset fixture with resources/
  When package-plugin.sh runs
  Then each zip contains only manifest.json plus the ad-hoc signed dylib or resources/, with matching .sha256 and metadata JSON in .tmp/output/plugins

Scenario: N5 Packaging refuses unsafe input
  Given a manifest whose id differs from --expect-id, a symlink under resources/, or no manifest.json
  When package-plugin.sh runs
  Then it exits non-zero and writes nothing outside .tmp/output

Scenario: P6 Catalog merged, signed and verified
  Given two plugin metadata files and an ephemeral key
  When plugin-catalog merges, signs and verifies
  Then index.json lists both entries sorted by id and verification succeeds

Scenario: N6 Tampered or invalid catalog fails
  Given one changed byte in index.json, a metadata URL outside https://github.com, a bad SHA-256, or no PLUGIN_CATALOG_SIGNING_KEY
  When plugin-catalog runs
  Then it exits non-zero without writing a signature

Scenario: P7 Plugin tags release plugins only
  Given the workflow files
  When the workflow fitness check reads them
  Then plugins-release.yml runs on plugin/** tags, release.yml on v* only, and plugins-test.yml on Plugins/** paths

Scenario: N7 Unsafe release workflow rejected
  Given plugins-release.yml passing the key in a command argument, lacking the tag/manifest check, or release.yml on "*"
  When the workflow fitness check reads it
  Then it fails and names the workflow

Scenario: P8 Constitution 1.11.0 accepts the SDK layout
  Given constitution 1.11.0 and the root, SDK and Template manifests
  When the architecture and constitution fitness tests run
  Then no violation is reported

Scenario: N8 Shipped target depending on test support rejected
  Given SwiftEditUI or SwiftEditPluginHost depending on SwiftEditPluginTesting
  When the architecture fitness check runs
  Then one violation is reported

Scenario: P9 Local full run
  Given a macOS machine with Xcode
  When Scripts/test-local.sh runs
  Then root, SDK and Template suites, packaging and catalog round-trip pass and results are in .tmp/test-results

Scenario: N9 Local run propagates failure
  Given a failing step
  When Scripts/test-local.sh runs
  Then it stops with that step's non-zero exit code and names the step
```

## Path Coverage Matrix
| Unit | Positive | Negative |
|---|---|---|
| SDK package topology (root, SDK, Template, Xcode) | P1 | N1 |
| `PluginManifest` additive fields | P2 | N2 |
| `SwiftEditPluginTesting` harness | P3 | N3 |
| `Plugins/Template` | P4 | N3 (template unknown action) |
| `package-plugin.sh` | P5 | N5 |
| `plugin-catalog` tool + `make-catalog.sh` | P6 | N6 |
| Workflows (`plugins-release.yml`, `plugins-test.yml`, `release.yml`) | P7 | N7 |
| Constitution 1.11.0 / AR-001 fitness | P8 | N8 |
| `Scripts/test-local.sh` | P9 | N9 |
