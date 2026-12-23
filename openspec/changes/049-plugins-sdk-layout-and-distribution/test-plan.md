# Test Plan: Plugin SDK package, template, packaging and signed catalog

## 1. Path Coverage Matrix

| Unit | Positive | Negative | Test |
| :--- | :--- | :--- | :--- |
| SDKPackageTopology | P1 (runtime REQ-001 P1) | N1 (runtime REQ-001 N1) | `PluginSDKTopologyFitnessTests`, `ArchitectureFitnessTests`, `ConstitutionFitnessTests` (root, CI) |
| PluginManifestV1 | runtime REQ-003 P1 | runtime REQ-003 N1 | `PluginManifestTests` (SDK, CI) |
| PluginTestHarness | P3 | N3 | `PluginTestHarnessTests` (SDK, CI) |
| PluginTemplate | P4 | N4 | `TemplatePluginTests` (Template, CI via `plugins-test.yml`) |
| PluginPackagingScript | P5 | N5 | `PluginPackagingScriptTests` (root, local-only) |
| PluginCatalogTool | P6 | N6 | `PluginCatalogTests` (SDK, CI) |
| PluginWorkflows | P7 | N7 | `PluginWorkflowFitnessTests` (root, CI) |
| LocalTestScript | P9 | N9 | `TestLocalScriptTests` (root, local-only) |

## 2. Test Automation Strategy & Commands
- Rules: `TEST-001`, `TEST-006`, `TEST-008`
- CI root: `SWIFTEDIT_RELEASE_PIPELINE=1 swift test --no-parallel` (topology, workflow fitness, root plugin suites).
- CI plugins: `swift test --package-path Plugins/SDK`, `swift test --package-path Plugins/Template`.
- Local: `Scripts/test-local.sh` (ungated root suite, SDK, Template, packaging, catalog round-trip); `shellcheck Plugins/Scripts/*.sh Scripts/test-local.sh` when available.
- `PluginPackagingScriptTests` and `TestLocalScriptTests` gated by `ReleasePipelineTestGate` and listed in `CIGateFitness`; `[Security]` tests are never gated, so N5 keeps the `security` trait in the spec but its local-only test title omits `[Security]` (same policy as change 048).

## 3. Testability Seams & Test Doubles
- Manifest and catalog: pure functions over `Data`, inline JSON fixtures, ephemeral `Curve25519.Signing.PrivateKey()` per test; no file system.
- Harness: real `PluginRuntime` with an in-memory transport and `FakePluginHost` file map; no processes.
- Topology and workflow fitness: read manifest and YAML text; negative cases use fixture strings, not edited repository files.
- Scripts: run against temporary plugin folders (Template copy, asset fixture, symlink fixture) with `.tmp/` rooted in a temp directory; assert exit codes, outputs and that nothing exists outside the output folder.

## 4. AI-Readiness Verification

| Check | Status |
| :--- | :--- |
| Every unit has P and N paths | yes |
| Seams avoid mocks (pure values, real runtime, temp dirs) | yes |
| Local-only tests gated and listed | yes |
| CI commands need no network beyond package checkout | yes |
