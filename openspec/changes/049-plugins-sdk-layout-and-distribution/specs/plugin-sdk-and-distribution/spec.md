# Spec Delta: Plugin SDK and distribution

## Purpose
Give plugin authors an isolated, dependency-free SDK with a test harness and a template, and give the project a safe way to package plugins and publish an Ed25519-signed catalog without touching the app release.

## ADDED Requirements

### Requirement: REQ-001 Isolated SDK package topology
The `Plugins/SDK` package SHALL declare no external dependency and SHALL own `SwiftEditPluginProtocol`, `SwiftEditPluginCore` (product `PH.SwiftEdit.Plugin.Core`), `SwiftEditPluginTesting` and the `plugin-catalog` executable, and every plugin package SHALL depend only on `Plugins/SDK`. [AR-001][AR-005][SEC-008]

#### Scenario: P1 Plugin packages build against the SDK only
- **Path**: P1
- **Trait**: positive
- **GIVEN** the root, `Plugins/SDK` and `Plugins/Template` manifests
- **WHEN** the SDK topology fitness check reads them and the root build resolves its packages
- **THEN** the root resolves `Plugins/SDK` by path, the SDK lists no dependency and the Template lists only `../SDK`

#### Scenario: N1 A forbidden dependency is reported
- **Path**: N1
- **Trait**: security
- **GIVEN** an SDK manifest declaring `https://github.com/apple/swift-log.git`, or a Template manifest depending on the root package path `../..`
- **WHEN** the SDK topology fitness check reads it
- **THEN** one violation naming the manifest and the dependency is reported

### Requirement: REQ-002 Plugin test harness
`SwiftEditPluginTesting` SHALL run a `SwiftEditPlugin` through `PluginRuntime` over an in-memory transport, SHALL answer `storage.*` host requests from a `FakePluginHost` file map, SHALL record every host request, and IF a host method is not served by the fake, THEN it SHALL answer `methodNotFound`. [API-005][API-006][TEST-001]

#### Scenario: P3 Harness runs an action with fake storage
- **Path**: P3
- **Trait**: positive
- **GIVEN** a test plugin whose `list` action calls `storage.list`, and a `FakePluginHost` holding `a.md` and `b.md`
- **WHEN** `PluginTestHarness.invoke("list")` runs
- **THEN** the result holds both names and the recorded host requests contain one `storage.list`

#### Scenario: N3 Harness reports typed errors
- **Path**: N3
- **Trait**: negative
- **GIVEN** the harness with an unknown action, a throwing handler, or an action calling `http.request`
- **WHEN** each action is invoked
- **THEN** the harness returns `methodNotFound`, `pluginError` or a `methodNotFound` host answer, each with its request id

### Requirement: REQ-003 Plugin template package
The repository SHALL provide `Plugins/Template`, a plugin package with a valid `manifest.json` (`it.ph.template`, `kind: library`), one action `template.hello` and harness tests that build and pass with `swift test --package-path Plugins/Template`. [AR-001][TEST-001]

#### Scenario: P4 Template plugin passes its own test
- **Path**: P4
- **Trait**: positive
- **GIVEN** `Plugins/Template`
- **WHEN** `swift test --package-path Plugins/Template` runs
- **THEN** `template.hello` answers `{"text":"Hello"}` through the harness and the manifest decodes

#### Scenario: N4 Template rejects an unknown action
- **Path**: N4
- **Trait**: negative
- **GIVEN** the Template plugin in the harness
- **WHEN** `template.missing` is invoked
- **THEN** the response is `methodNotFound` and the runtime keeps serving

### Requirement: REQ-004 Plugin packaging script
WHEN `Plugins/Scripts/package-plugin.sh <plugin-dir>` runs, the script SHALL write `<id>-<version>.zip`, `.sha256` and metadata JSON under `.tmp/output/plugins/`, the zip holding only `manifest.json`, the ad-hoc signed entry dylib or `resources/`, `LICENSE` and `README.md`. IF the manifest is missing or invalid, its id or version differ from `--expect-*`, or the folder holds a symlink or `..` name, THEN it SHALL exit non-zero without writing outside `.tmp/output/`. [SEC-003][API-005][TEST-008]

#### Scenario: P5 Library and asset plugins are packaged
- **Path**: P5
- **Trait**: positive
- **GIVEN** `Plugins/Template` and an asset fixture with `resources/font.otf`
- **WHEN** `package-plugin.sh` runs for each
- **THEN** each zip lists only allowed files, the dylib passes `codesign --verify`, and the `.sha256` matches the zip

#### Scenario: N5 Packaging refuses unsafe input
- **Path**: N5
- **Trait**: security
- **GIVEN** a manifest with id other than `--expect-id`, a symlink `resources/key` pointing to `~/.ssh`, or a folder without `manifest.json`
- **WHEN** `package-plugin.sh` runs
- **THEN** it exits non-zero, names the problem, and no file appears outside `.tmp/output/`

### Requirement: REQ-005 Signed plugin catalog
The `plugin-catalog` tool SHALL merge plugin metadata into `index.json` schema 1 (latest version per id, sorted), SHALL sign its exact bytes with Ed25519 using `PLUGIN_CATALOG_SIGNING_KEY` into `index.json.sig`, and SHALL verify a catalog against a public key. IF an entry has a non-`https://github.com/` URL, an invalid id, version or SHA-256, or the input exceeds 1 MiB, or the key is missing, THEN it SHALL exit non-zero without writing a signature. [SEC-003][SEC-005][API-003][API-005]

#### Scenario: P6 Catalog merged, signed and verified
- **Path**: P6
- **Trait**: positive
- **GIVEN** metadata for `it.ph.a` 1.0.0, `it.ph.a` 1.1.0 and `it.ph.b` 0.1.0, and an ephemeral key pair
- **WHEN** `merge`, `sign` and `verify` run
- **THEN** `index.json` lists `it.ph.a` 1.1.0 then `it.ph.b` 0.1.0 and verification succeeds

#### Scenario: N6 Tampered or invalid catalog fails
- **Path**: N6
- **Trait**: security
- **GIVEN** a signed catalog with one byte changed, metadata with URL `http://evil.example/x.zip` or a 63-character SHA-256, or an unset `PLUGIN_CATALOG_SIGNING_KEY`
- **WHEN** `verify`, `merge` or `sign` runs
- **THEN** it exits non-zero, prints no key material and writes no signature

### Requirement: REQ-006 Plugin release and CI workflows
The repository SHALL release plugins only from `plugin/<id>/v<semver>` tags through `plugins-release.yml`, which SHALL check that the tag matches the manifest before upload and SHALL pass the signing key only by environment; `release.yml` SHALL trigger only on `v*` tags; `plugins-test.yml` SHALL run SDK and Template tests on changes under `Plugins/**`. [SEC-005][TEST-001][TEST-008]

#### Scenario: P7 Plugin tags release plugins only
- **Path**: P7
- **Trait**: positive
- **GIVEN** the workflow files in `.github/workflows/`
- **WHEN** the workflow fitness check reads them
- **THEN** `plugins-release.yml` triggers on `plugin/**` tags, `release.yml` on `v*` only, and `plugins-test.yml` on `Plugins/**` paths

#### Scenario: N7 Unsafe release workflow rejected
- **Path**: N7
- **Trait**: security
- **GIVEN** a `plugins-release.yml` that puts `secrets.PLUGIN_CATALOG_SIGNING_KEY` in a `run:` command line, lacks the tag/manifest check, or has a `pull_request` trigger, or a `release.yml` on `"*"`
- **WHEN** the workflow fitness check reads it
- **THEN** it fails and names the workflow and the rule

### Requirement: REQ-007 Local full test run
WHEN a developer runs `Scripts/test-local.sh`, the script SHALL run the ungated root suite, the SDK and Template suites, package the Template and round-trip a catalog with an ephemeral key, writing results under `.tmp/test-results/`, and IF any step fails, THEN it SHALL stop with that step's exit code and name the step. [TEST-001][TEST-008]

#### Scenario: P9 Local full run
- **Path**: P9
- **Trait**: positive
- **GIVEN** a macOS machine with Xcode and a clean `.tmp/`
- **WHEN** `Scripts/test-local.sh` runs
- **THEN** every step passes and `.tmp/test-results/summary.txt` lists each step as passed

#### Scenario: N9 Local run propagates failure
- **Path**: N9
- **Trait**: negative
- **GIVEN** a step command that exits with code 3 (injected through `SWIFTEDIT_TEST_LOCAL_STEPS` in the script test)
- **WHEN** `Scripts/test-local.sh` runs
- **THEN** it exits with code 3 and the summary names the failing step
