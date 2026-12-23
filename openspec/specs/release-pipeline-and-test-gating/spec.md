# Capability: release-pipeline-and-test-gating

## Purpose
Keeps GitHub test runs accurate, serial and fast, and keeps heavy-document and timing coverage in local/debug runs.

## Requirements

### Requirement: Lean Release Pipeline Functional-Only Test Gate [TEST-001]
WHILE `SWIFTEDIT_RELEASE_PIPELINE` is truthy, the Test Suite SHALL skip UI E2E window suites, timing benchmarks and non-allowlisted heavy-document tests, and SHALL run all other functional, golden, fitness and every `[Security]` test serially.

#### Scenario: Release pipeline executes lean functional and security test suite
- **Path**: P3
- **Trait**: positive
- **GIVEN** `SWIFTEDIT_RELEASE_PIPELINE` is `"1"`
- **WHEN** `swift test --no-parallel` runs
- **THEN** functional and limit invariants pass using simulated sizes or small payloads, and every `[Security]` test executes

#### Scenario: Lean run skips heavy and timing tests
- **Path**: N4
- **Trait**: negative
- **GIVEN** `SWIFTEDIT_RELEASE_PIPELINE` is `"1"`
- **WHEN** the heavy-document, timing and UI E2E suites are collected
- **THEN** they are reported as skipped and no wall-clock or CPU threshold is evaluated

### Requirement: Optimized Release App Bundle Build & Cleanup [AR-001]
The Release Workflow SHALL build `SwiftEdit.app` via `./Scripts/build-app.sh --configuration Release --clean --derived-data .tmp/DerivedData` preserving `-Osize`, `wholemodule`, `GCC_OPTIMIZATION_LEVEL=s`, `DEAD_CODE_STRIPPING=YES`, `LLVM_LTO=YES_THIN`, and external `.dSYM`, and SHALL clean `.tmp` on job completion.

#### Scenario: Security suites remain ungated in release pipeline
- **Trait**: security
- **Given** the repository test suites `DocumentSecurityQuarantineTests`, `XcodeAppShellAndPackagingFitnessTests`, and `PerformanceCachingAndSecurityLintTests`
- **When** `ReleasePipelineTestGateTests` inspects their source files
- **Then** none of those security suites reference `ReleasePipelineTestGate` and all execute unconditionally in release

### Requirement: REQ-001 Serial Lean Test Execution in GitHub Workflows [TEST-001][TEST-008]
WHEN `test.yml` or `release.yml` runs tests, the Workflow SHALL execute exactly one `swift test --no-parallel` pass with `SWIFTEDIT_RELEASE_PIPELINE=1`, limited by a step `timeout-minutes` of 10, with an OS-level SwiftPM cache fallback key.

#### Scenario: P1 Both workflows run one serial lean pass
- **Path**: P1
- **Trait**: positive
- **GIVEN** `.github/workflows/test.yml` and `.github/workflows/release.yml`
- **WHEN** the gate tests inspect them
- **THEN** each has one `swift test --no-parallel` step with `SWIFTEDIT_RELEASE_PIPELINE: "1"`, `timeout-minutes: 10` and a `${{ runner.os }}-spm-` restore key

#### Scenario: N1 A parallel or second test pass fails the check
- **Path**: N1
- **Trait**: negative
- **GIVEN** workflow text containing `--parallel`, two `swift test` invocations, or a `swift test` step without the variable
- **WHEN** the workflow check evaluates it
- **THEN** the check fails and names the workflow

### Requirement: REQ-002 Heavy Document Coverage in Local and Debug Runs [TEST-004][TEST-008]
WHILE `SWIFTEDIT_RELEASE_PIPELINE` is unset, the Test Suite SHALL open real temporary files of 3 MiB, 12 MiB, 100,000 lines and more than 64 MiB, assert their load mode or rejection, evaluate the timing budgets removed from CI, and delete the files.

#### Scenario: P4 Heavy files open in a local run
- **Path**: P4
- **Trait**: positive
- **GIVEN** real 3 MiB, 12 MiB and 100,000-line files in an isolated temporary directory
- **WHEN** the workbench opens them during `swift test`
- **THEN** each opens in its documented load mode within its timing budget and the directory is removed

#### Scenario: N5 A file above the hard limit is rejected
- **Path**: N5
- **Trait**: security
- **GIVEN** a real file of 64 MiB plus 1 byte
- **WHEN** the workbench opens it during `swift test`
- **THEN** it is rejected with `DomainError.fileTooLarge` and no tab is created

### Requirement: REQ-003 CI Gate Fitness Check [TEST-006][SEC-003][SEC-010]
WHEN the test suite runs, the Gate Fitness Check SHALL report every `@Test` that uses a timing clock or builds a heavy payload without the gate, unless it is `[Security]` or allowlisted with a reason, every gated `[Security]` test, and every symlink in the test tree.

#### Scenario: P2 The live test tree is clean
- **Path**: P2
- **Trait**: positive
- **GIVEN** all Swift files under `Tests/SwiftEditTests`, including subfolders
- **WHEN** the check scans them
- **THEN** it reports zero violations

#### Scenario: N2 Ungated timing or heavy payload is reported
- **Path**: N2
- **Trait**: negative
- **GIVEN** synthetic ungated tests using `ContinuousClock` through a helper, a range up to 20000, or `PerfBench016.markdown`
- **WHEN** the check scans them
- **THEN** each is reported with file, test name and line, while the same tokens in comments or strings are ignored

#### Scenario: N3 A gated security test or a symlink fails closed
- **Path**: N3
- **Trait**: security
- **GIVEN** a gated `[Security]` test or suite, and a symlinked Swift file pointing outside the scanned root
- **WHEN** the check scans them
- **THEN** both are violations and the symlink target is not read

### Requirement: REQ-004 Release Bundle Build Scope in Branch CI [AR-001][SEC-009]
WHEN `test.yml` runs, the Workflow SHALL build the Release app bundle only for a push to `main`, keep `contents: read` permissions, and leave production sources independent of `SWIFTEDIT_RELEASE_PIPELINE`.

#### Scenario: P5 Push to main verifies packaging
- **Path**: P5
- **Trait**: positive
- **GIVEN** a push to `main`
- **WHEN** `test.yml` runs
- **THEN** the lean test step is followed by `./Scripts/build-app.sh --configuration Release`

#### Scenario: N6 Pull requests skip packaging and production stays isolated
- **Path**: N6
- **Trait**: security
- **GIVEN** a pull request or a push to `develop`, and all files under `Sources/`
- **WHEN** `test.yml` is evaluated and the sources are scanned
- **THEN** the build step is conditional on a push to `main` and no source file references `SWIFTEDIT_RELEASE_PIPELINE`

### Requirement: REQ-005 Ed25519 Detached Signature of App Releases [SEC-005]
WHEN `release.yml` packages the app zip, the Workflow SHALL publish a `.zip.sig` that `plugin-catalog verify-file` accepts against `Plugins/catalog-public-key.txt`, signed with the step-scoped `PLUGIN_CATALOG_SIGNING_KEY`.

### Requirement: REQ-006 Unsigned Fallback Without a Matching Key [SEC-005]
IF `PLUGIN_CATALOG_SIGNING_KEY` is missing or does not match `Plugins/catalog-public-key.txt`, THEN the Workflow SHALL publish the release without `.zip.sig` and emit a warning.

### Requirement: REQ-007 Safe Signing Input [SEC-003][API-005]
WHEN `plugin-catalog sign-file` reads its input, the Tool SHALL accept only a regular file up to 512 MiB, without following a symbolic link or printing key material.

#### Scenario: P8 App archive signed and verified with the plugin catalog key
- **Path**: P8
- **Trait**: positive
- **GIVEN** a release archive larger than 1 MiB and a configured `PLUGIN_CATALOG_SIGNING_KEY` matching `Plugins/catalog-public-key.txt`
- **WHEN** `release.yml` runs the signing step
- **THEN** `plugin-catalog verify-file` accepts `.zip.sig` and the release publishes `.zip`, `.zip.sha256` and `.zip.sig`

#### Scenario: N8 Tampered, unsafe or unsigned inputs never yield a valid published signature
- **Path**: N8
- **Trait**: security
- **GIVEN** a zip with one changed byte, a foreign public key, a symbolic link or directory as input, a file above 512 MiB, or a missing or mismatching secret
- **WHEN** `sign-file`, `verify-file` or the signing step runs
- **THEN** the tool exits non-zero without printing key material, and the release carries no `.zip.sig`

#### Scenario: N9 Unsafe signing workflow is reported
- **Path**: N9
- **Trait**: security
- **GIVEN** a `release.yml` that puts `secrets.PLUGIN_CATALOG_SIGNING_KEY` in a `run` line, omits `verify-file`, or adds a `pull_request` trigger
- **WHEN** the workflow fitness policy reads it
- **THEN** each variant is reported as a violation
