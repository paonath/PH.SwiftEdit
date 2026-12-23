# Design: Plugin SDK package, template, packaging and signed catalog

## Context
Change 047 put `SwiftEditPluginProtocol` and `SwiftEditPluginCore` in the root package, so a plugin build resolves every root dependency. Reasoning `005_plugin-manager-and-app-slimming` (ADR-04 SDK package, ADR-05 signed catalog, ADR-08 test layers) and the owner's qa answers of 2026-12-22 fix the scope; experts `macos-plugin-isolation`, `oop-architecture-expert`, `shell-expert`, `test-quality-auditor`, `cyber-security-expert`. Brief: `openspec/briefs/brief-plugins-sdk-layout-and-distribution.md`.

## Goals / Non-Goals
- Goals: dependency direction `App → SDK ← Plugin`; reusable plugin test harness; template; reproducible plugin zip; signed catalog published from plugin tags; app release isolated from plugin tags; full local test script.
- Non-Goals: in-app catalog download or verification, Plugin Manager, install/update (050); `contributes` semantics and host API (051); Snippets or font plugins (052, 053); publishing any real plugin.

## Architecture Memory & Module Boundaries (AR-###)
- **AR-001**: `Plugins/SDK/Package.swift` (`PH.SwiftEdit.PluginSDK`, tools 6.2, `.macOS(.v26)`, `.iOS(.v26)`, no dependencies) declares targets `SwiftEditPluginProtocol` (Foundation only), `SwiftEditPluginCore`, `SwiftEditPluginTesting` (test support, depends on Core) and executable `plugin-catalog` (Foundation + CryptoKit); products `SwiftEditPluginProtocol`, `PH.SwiftEdit.Plugin.Core`, `SwiftEditPluginTesting`. Root `Package.swift` adds `.package(path: "Plugins/SDK")` and references the products by package name; `SwiftEditPluginHost` and `SwiftEditPluginFixture` stay in the root. Constitution 1.11.0 lists the SDK package and marks `SwiftEditPluginTesting` test-only.
- **AR-005**: no new external package; CryptoKit is a system framework used only by `plugin-catalog`.

## Constitutional Alignment & Module Boundaries (AR-### / UI-### / DATA-### / API-###)
- `AR-001` amended (MINOR 1.11.0); `ArchitectureImportScanner` target list and test-only set updated; new SDK topology fitness check.
- `API-003`/`API-005`: manifest stays schema version 1 (additive fields only); catalog declares `schemaVersion: 1`; size caps 64 KiB manifest, 1 MiB catalog.
- `SEC-005`: only the public key is committed; `SEC-003`: packaging confined to the plugin folder and `.tmp/output/`.
- `TEST-001`/`TEST-006`/`TEST-008`: L0/L1 in CI, packaging and full run local-only, listed in `CIGateFitness`.

## Decisions
- **Move, do not copy**: `git mv Sources/SwiftEditPluginProtocol Sources/SwiftEditPluginCore Plugins/SDK/Sources/`; same module names, so root imports stay unchanged. `PluginManifestTests`, `PluginFrameCodecTests`, `PluginCoreRuntimeTests` move to `Plugins/SDK/Tests/SwiftEditPluginSDKTests` with an SDK-local test plugin; tests needing the helper or `FixturePlugin` stay in the root.
- **Xcode**: add `XCLocalSwiftPackageReference "../Plugins/SDK"` and point the `SwiftEditPluginProtocol` and `PH.SwiftEdit.Plugin.Core` product dependencies to it; `Scripts/build-app.sh` and packaging fitness stay green.
- **Manifest**: custom `init(from:)` decodes `kind` (`PluginKind`: `library`, `assets`; absent → `library`), optional `entry`, optional `minAppVersion` (SemVer); new case `PluginManifestError.invalidKind`; `contributes` stays an ignored unknown key. Validation: `library` requires a safe `entry`, `assets` forbids it.
- **Harness**: `PluginTestHarness(plugin:manifest:host:)` wraps `PluginRuntime` with an internal queue transport that answers plugin-to-host requests synchronously from `FakePluginHost` (`files: [String: Data]`, `storage.list/read/readPrefix/write`); `invoke(_:params:) -> Result<PluginValue, PluginErrorPayload>`; `recordedRequests`. `ScriptedPluginTransport` in root tests is replaced by the harness where possible.
- **Catalog tool** (`plugin-catalog`): `merge --input <dir> --base-url <url> --output index.json`, `sign --catalog index.json --output index.json.sig` (key: base64 raw 32-byte Ed25519 seed from `PLUGIN_CATALOG_SIGNING_KEY`), `verify --catalog --signature --public-key <file>`, `keygen --public-key-out <file>` (private key to stdout only). Entry: `id, name, version, kind, protocolVersion, minAppVersion?, url, sha256, size, capabilities`; output sorted, `JSONEncoder` with `.sortedKeys` for stable bytes. Pure logic in internal types tested with `@testable import plugin_catalog`.
- **Packaging** (`package-plugin.sh <dir> [--expect-id] [--expect-version]`): reads `manifest.json` with `plutil -extract`, validates id and SemVer; `library` → `swift build -c release -Xswiftc -Osize --package-path <dir>`, copy the product named by `entry`, `codesign -s - --force`; `assets` → copy `resources/` after `find -type l` rejects symlinks; `ditto -c -k --norsrc` into `.tmp/output/plugins/<id>-<version>.zip`; `shasum -a 256`; metadata JSON with size and hash.
- **Workflows**: `plugins-release.yml` (`on.push.tags: plugin/**`, `permissions: contents: write`, `concurrency: plugins-catalog`) parses the tag with a strict regex, finds the single `Plugins/*/manifest.json` with that id, runs the package tests, packages with `--expect-*`, creates the tag release, downloads metadata assets of release `plugins-catalog`, merges, signs (key only in that step's `env`, empty → fail), uploads `index.json`, `index.json.sig` and metadata with `--clobber`. `plugins-test.yml` (`pull_request`/`push` with `paths: Plugins/**`, `contents: read`) runs `swift test` for SDK and Template. `release.yml` tags `v*`. `test.yml` cache key adds `Plugins/SDK/**`.
- **Local script**: `Scripts/test-local.sh` runs named steps in order (root `swift test --no-parallel` ungated, SDK, Template, package Template, keygen into a shell variable, merge/sign/verify in `.tmp/`), writes `.tmp/test-results/summary.txt`; `SWIFTEDIT_TEST_LOCAL_STEPS` overrides the step list for its own script test.
- **KISS**: two shell scripts, one executable target, one harness type plus one fake; no new dependency; no plugin scaffolding generator (copy `Plugins/Template`, documented in `Plugins/README.md`).

## Risks / Trade-offs
- Release download URLs for tags containing `/` → verified in the local catalog round-trip and documented; fallback is URL-encoding the tag in `--base-url`.
- Two `Package.swift` files to keep aligned → topology fitness check and the root build using the SDK by path.
- Concurrent plugin tags racing on the catalog → workflow `concurrency` group serialises catalog updates.
- Key rotation requires an app release (public key compiled in from 050) → documented in `Plugins/README.md`.
- Moving tests may lower root coverage counts → coverage evaluated per package; SDK tests run in `plugins-test.yml` and `test-local.sh`.

## Migration Plan
1. Amend constitution 1.11.0, extend architecture fitness (SDK topology, test-only `SwiftEditPluginTesting`).
2. Create `Plugins/SDK`, move targets and pure tests, wire root and Xcode; full root suite green.
3. Extend the manifest; add the harness; add the Template.
4. Add `plugin-catalog`, `package-plugin.sh`, `make-catalog.sh`, `test-local.sh`.
5. Add and adjust workflows plus workflow fitness tests; update README, bundled Help and `Plugins/README.md`.
6. Manual steps: key pair, secret, public key commit, plugin CI run.

## Security Review
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-22
- Verdict: approved

## Implementation Notes
- Root lean suite: 631 → 624 tests at unit 1 (14 pure SDK tests moved to `Plugins/SDK`, 7 topology/architecture tests added); full ungated run through `Scripts/test-local.sh`: 635 tests in 157 suites, all 5 steps passed.
- Root dependency identity for `.package(path: "Plugins/SDK")` is `SDK` (last path component), so products are referenced as `.product(name: ..., package: "SDK")`.
- `PackageManifestDumpValidator` drops `SwiftEditPluginProtocol` and `SwiftEditPluginCore` from the root target allowlist and now also rejects test-only **products** (`SwiftEditPluginTesting`) on shipped targets.
- `plugin-catalog` depends on `SwiftEditPluginProtocol` to reuse `PluginManifest.isValidID` and `isSemanticVersion`; metadata carries `file` and the tool builds `url = <base-url>/plugin/<id>/v<version>/<file>`.
- `Plugins/Template` targets macOS only (plugins are macOS-only per `macos-plugin-isolation`).
- Bug found during apply: a relative `--out` put the zip in the staging folder; fixed by resolving `--out` to an absolute path, covered by `p5RelativeOutPath`.
- Deviation 3.3: `PluginCoreRuntimeTests` keep the scripted transport, because they assert raw protocol traffic (ids, `initialized`, log filtering) that the harness hides.
- Deviation 6.3: no shared shell library; the two plugin scripts share only `usage`/`help` (about 10 lines).
- Deviation 6.1/8.1: `CIGateFitness` has no local-only suite list; packaging and local-script suites are gated by `ReleasePipelineTestGate.shouldRunE2EUIAndStressTests` (same policy as change 048), so N5 drops the `[Security]` title tag.
- `shellcheck` and `swiftlint` are not installed locally; no project formatter configuration exists, so the format gate was compiler warnings only.
