# Tasks: Plugin SDK package, template, packaging and signed catalog

## 1. Unit: SDKPackageTopology

- [ ] 1.1 [RED] TASK-001-RED: write `PluginSDKTopologyFitnessTests` (root resolves `Plugins/SDK` by path, SDK has no dependency, Template depends only on `../SDK`, fixture N1 strings) and extend `ArchitectureFitnessTests` so a shipped target depending on `SwiftEditPluginTesting` is a violation; set `ConstitutionFitnessTests` to 1.11.0; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.2 [GREEN] TASK-001-GREEN: create `Plugins/SDK/Package.swift`, `git mv` `SwiftEditPluginProtocol` and `SwiftEditPluginCore` into `Plugins/SDK/Sources/`, move `PluginManifestTests`, `PluginFrameCodecTests`, `PluginCoreRuntimeTests` to `Plugins/SDK/Tests/SwiftEditPluginSDKTests` with an SDK-local test plugin, add `.package(path: "Plugins/SDK")` to the root manifest, add the `../Plugins/SDK` local package reference in `XcodeApp/PH.SwiftEdit.xcodeproj`, update `ArchitectureImportScanner` target lists, amend constitution 1.11.0 (`AR-001`, `module-topology.md`, Sync Impact row); verify path tests, root suite, SDK suite and `Scripts/build-app.sh --configuration Release` pass (`paths: [P1, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.3 [REFACTOR] TASK-001-REFACTOR: remove empty source folders and stale target names; verify root suite, SDK suite and modularity budgets stay green (`paths: [P1, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 1.4 [DOC] TASK-001-DOC: write concise in-code documentation in English for SDKPackageTopology (purpose comments in both manifests, why the SDK has no dependencies) (`paths: [P1, N1]`) [Const: AR-001 (01-architecture/module-topology.md)]

## 2. Unit: PluginManifestV1

- [ ] 2.1 [RED] TASK-002-RED: extend SDK `PluginManifestTests` with default `library`, asset manifest without entry, `minAppVersion`, ignored `contributes`, and rejections `invalidKind`, library without entry, assets with entry, `minAppVersion: latest`; verify they fail (`paths: [P1, N1] · tags: security · priority: critical`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [ ] 2.2 [GREEN] TASK-002-GREEN: add `PluginKind`, optional `entry`, optional `minAppVersion`, custom `init(from:)` and `PluginManifestError.invalidKind` to `PluginManifest`; adapt root call sites; verify path tests and both suites pass (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [ ] 2.3 [REFACTOR] TASK-002-REFACTOR: share the SemVer pattern between `version` and `minAppVersion`; verify both suites stay green (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]
- [ ] 2.4 [DOC] TASK-002-DOC: write concise in-code documentation in English for PluginManifestV1 (why assets forbid `entry`, why `contributes` is ignored) (`paths: [P1, N1]`) [Const: API-005 (05-api-contracts/integration-and-events.md)]

## 3. Unit: PluginTestHarness

- [ ] 3.1 [RED] TASK-003-RED: write SDK `PluginTestHarnessTests` (action with fake storage and recorded requests; unknown action, throwing handler, unserved host method); verify they fail (`paths: [P3, N3] · priority: high`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [ ] 3.2 [GREEN] TASK-003-GREEN: add target and product `SwiftEditPluginTesting` with `PluginTestHarness` and `FakePluginHost`; verify path tests pass (`paths: [P3, N3]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [ ] 3.3 [REFACTOR] TASK-003-REFACTOR: use the harness in the moved `PluginCoreRuntimeTests` instead of the local scripted transport where it fits; verify SDK suite stays green (`paths: [P3, N3]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [ ] 3.4 [DOC] TASK-003-DOC: write concise in-code documentation in English for PluginTestHarness (usage example, synchronous host answers) (`paths: [P3, N3]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]

## 4. Unit: PluginTemplate

- [ ] 4.1 [RED] TASK-004-RED: write `Plugins/Template/Tests/TemplatePluginTests` (`template.hello` answer, manifest decodes, `template.missing` gives `methodNotFound`); verify they fail (`paths: [P4, N4] · priority: high`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [ ] 4.2 [GREEN] TASK-004-GREEN: add `Plugins/Template` (`Package.swift` depending only on `../SDK`, dynamic product, `manifest.json` `it.ph.template`, entry type exporting `swiftedit_plugin_main`); verify `swift test --package-path Plugins/Template` passes (`paths: [P4, N4]`) [Const: AR-001 (01-architecture/module-topology.md)]
- [ ] 4.3 [REFACTOR] TASK-004-REFACTOR: keep the template minimal (one action, one test file); verify Template and topology tests stay green (`paths: [P4, N4]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]
- [ ] 4.4 [DOC] TASK-004-DOC: write concise in-code documentation in English for PluginTemplate and `Plugins/README.md` (create a plugin by copying the template, versioning, tag scheme, key rotation) (`paths: [P4, N4]`) [Const: TEST-001 (06-testing-fitness/tdd-and-unit-testing.md)]

## 5. Unit: PluginCatalogTool

- [ ] 5.1 [RED] TASK-005-RED: write SDK `PluginCatalogTests` (`@testable import plugin_catalog`: merge latest-per-id sorted, stable bytes, sign/verify round-trip with ephemeral key; tampered byte, non-GitHub URL, bad SHA-256, oversize input, missing key); verify they fail (`paths: [P6, N6] · tags: security · priority: critical`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 5.2 [GREEN] TASK-005-GREEN: add executable target `plugin-catalog` (`merge`, `sign`, `verify`, `keygen`; key only from `PLUGIN_CATALOG_SIGNING_KEY`) and `Plugins/Scripts/make-catalog.sh`; verify path tests pass and no key material is printed except by `keygen` (`paths: [P6, N6]`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]
- [ ] 5.3 [REFACTOR] TASK-005-REFACTOR: separate pure catalog logic from argument parsing; verify SDK suite stays green (`paths: [P6, N6]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 5.4 [DOC] TASK-005-DOC: write concise in-code documentation in English for PluginCatalogTool (catalog schema v1, key format, exit codes) and the `make-catalog.sh` header (`paths: [P6, N6]`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]

## 6. Unit: PluginPackagingScript

- [ ] 6.1 [RED] TASK-006-RED: write local-only `PluginPackagingScriptTests` (Template and asset fixture zips, `codesign --verify`, `.sha256` match; id mismatch, symlink, missing manifest exit non-zero with nothing outside the output folder) and add the suite to the `CIGateFitness` local-only list; verify they fail (`paths: [P5, N5] · tags: security · priority: critical`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 6.2 [GREEN] TASK-006-GREEN: add `Plugins/Scripts/package-plugin.sh` (`set -euo pipefail`, manifest checks via `plutil`, `-Osize` Release build, ad-hoc `codesign`, allowlisted `ditto` zip, `shasum`, metadata JSON under `.tmp/output/plugins/`); verify path tests pass and `shellcheck` is clean when available (`paths: [P5, N5]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 6.3 [REFACTOR] TASK-006-REFACTOR: refactor shared shell helpers; verify script tests stay green (`paths: [P5, N5]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]
- [ ] 6.4 [DOC] TASK-006-DOC: write concise shell header documentation in English for PluginPackagingScript (usage, allowed zip content, outputs, exit codes) (`paths: [P5, N5]`) [Const: SEC-003 (07-security-privacy/authn-authz-and-boundaries.md)]

## 7. Unit: PluginWorkflows

- [ ] 7.1 [RED] TASK-007-RED: write `PluginWorkflowFitnessTests` (plugin tags, `v*` app tags, `Plugins/**` paths, tag/manifest check present, key only in step `env`, no `pull_request` in `plugins-release.yml`; fixture strings for N7); verify they fail (`paths: [P7, N7] · tags: security · priority: critical`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]
- [ ] 7.2 [GREEN] TASK-007-GREEN: add `.github/workflows/plugins-release.yml` and `plugins-test.yml`, restrict `release.yml` to `v*`, add `Plugins/SDK/**` to the `test.yml` cache key; verify path tests and existing workflow gate tests pass (`paths: [P7, N7]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 7.3 [REFACTOR] TASK-007-REFACTOR: reuse the YAML text helpers of the existing workflow gate tests; verify root suite stays green (`paths: [P7, N7]`) [Const: TEST-006 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 7.4 [DOC] TASK-007-DOC: write concise comments in English in the workflow files (why plugin tags are isolated, why the key is step-scoped) and update README plus bundled Help with a plugin authoring pointer (`paths: [P7, N7]`) [Const: SEC-005 (07-security-privacy/secrets-and-supply-chain.md)]

## 8. Unit: LocalTestScript

- [ ] 8.1 [RED] TASK-008-RED: write local-only `TestLocalScriptTests` (all steps pass with summary; injected step exiting 3 stops the run with code 3 and names it) and add the suite to the `CIGateFitness` local-only list; verify they fail (`paths: [P9, N9] · priority: high`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 8.2 [GREEN] TASK-008-GREEN: add `Scripts/test-local.sh` (named steps, ephemeral key in a shell variable only, results in `.tmp/test-results/summary.txt`, `SWIFTEDIT_TEST_LOCAL_STEPS` override); verify path tests pass and one real run is green (`paths: [P9, N9]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 8.3 [REFACTOR] TASK-008-REFACTOR: refactor; verify script tests and a real run stay green (`paths: [P9, N9]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]
- [ ] 8.4 [DOC] TASK-008-DOC: write concise shell header documentation in English for LocalTestScript (steps, outputs, when to run it before a release) (`paths: [P9, N9]`) [Const: TEST-008 (06-testing-fitness/architecture-fitness-and-quality.md)]

## 9. Unit: ManualOperations

- [ ] 9.1 [MANUAL] TASK-049-MANUAL: execute `manual-steps.md` (key pair, `PLUGIN_CATALOG_SIGNING_KEY` secret, public key commit, green `plugins-test.yml` and `test.yml` on `macos-26`) and confirm completion via qa

## 10. Unit: LivingSpecificationReconciliation

- [ ] 10.1 [SYNC] TASK-049-SYNC: Execute /myspec-sync 049-plugins-sdk-layout-and-distribution to reconcile delta changes into openspec/specs/plugin-runtime-and-isolation/spec.md
