# Spec Delta: release-pipeline-and-test-gating

## Purpose
Keep CI recoverable when hosted macOS runners are unavailable, run CI on the same Xcode as local development, and never let a variable choose the machine that receives signing secrets.

## ADDED Requirements

### Requirement: REQ-008 Recoverable Test Workflows [TEST-008]
WHEN `test.yml` or `plugins-test.yml` is defined, the Workflow SHALL offer `workflow_dispatch` without inputs and run on `${{ vars.MACOS_RUNNER || 'xcode-27' }}` with `contents: read`.

#### Scenario: P10 Test workflows can be re-run and moved
- **Path**: P10
- **Trait**: positive
- **GIVEN** `.github/workflows/test.yml` and `.github/workflows/plugins-test.yml`
- **WHEN** the CI runner policy reads them
- **THEN** each declares `workflow_dispatch:`, `runs-on: ${{ vars.MACOS_RUNNER || 'xcode-27' }}` and `contents: read`, and reports no violation

#### Scenario: N10 A test workflow that cannot recover is reported
- **Path**: N10
- **Trait**: negative
- **GIVEN** test workflow text without `workflow_dispatch`, with a literal `runs-on: xcode-27`, or with dispatch `inputs:`
- **WHEN** the CI runner policy reads it
- **THEN** each variant is reported with the workflow name

### Requirement: REQ-009 Pinned Runners for Secret-Bearing Workflows [SEC-005]
The `release.yml` and `plugins-release.yml` Workflows SHALL run on the literal `xcode-27` label without a `workflow_dispatch` trigger.

#### Scenario: P11 Release workflows stay pinned
- **Path**: P11
- **Trait**: positive
- **GIVEN** `.github/workflows/release.yml` and `.github/workflows/plugins-release.yml`
- **WHEN** the CI runner policy reads them
- **THEN** each has `runs-on: xcode-27` and no `workflow_dispatch`

#### Scenario: N11 A variable runner or manual trigger on a release workflow is reported
- **Path**: N11
- **Trait**: security
- **GIVEN** release workflow text whose `runs-on` references `vars.`, or that declares `workflow_dispatch`
- **WHEN** the CI runner policy reads it
- **THEN** each variant is reported with the workflow name

### Requirement: REQ-010 Runner Guard [TEST-008]
IF a test job runs on a runner that is not macOS 26 or later on arm64, THEN the Runner Guard SHALL fail before the build with an `::error::` message naming `MACOS_RUNNER`.

#### Scenario: P12 A macOS 26 arm64 runner passes the guard
- **Path**: P12
- **Trait**: positive
- **GIVEN** `Scripts/ci/check-macos-runner.sh` with a detected version `26.2` and architecture `arm64`, and both test workflows
- **WHEN** the guard runs and the CI runner policy reads the workflows
- **THEN** the guard exits 0, and each test job runs the guard right after checkout and before any `swift` command

#### Scenario: N12 An older macOS or Intel runner fails the guard
- **Path**: N12
- **Trait**: negative
- **GIVEN** the guard with version `15.6` on `arm64`, version `26.2` on `x86_64`, or an empty version
- **WHEN** the guard runs
- **THEN** it exits 1 and prints `::error::` containing `MACOS_RUNNER`

### Requirement: REQ-011 Xcode Toolchain Parity [TEST-008]
WHEN the Runner Guard runs in CI or in `Scripts/test-local.sh`, the Runner Guard SHALL make the active Xcode equal the version pinned in `.xcode-version`, or fail before any build.

#### Scenario: P13 The pinned Xcode is selected and accepted
- **Path**: P13
- **Trait**: positive
- **GIVEN** `.xcode-version` and a runner with `Xcode_<pinned>.app`, or a local machine whose active Xcode is the pinned version
- **WHEN** the guard runs, in CI mode or locally
- **THEN** it exits 0, and in CI mode it writes `DEVELOPER_DIR=<apps>/Xcode_<pinned>.app/Contents/Developer` to `GITHUB_ENV`

#### Scenario: N13 A different Xcode fails the guard
- **Path**: N13
- **Trait**: negative
- **GIVEN** an active Xcode `26.6` while `.xcode-version` pins another version, and no `Xcode_<pinned>.app` on the runner
- **WHEN** the guard runs, in CI mode or locally
- **THEN** it exits 1 with `::error::` naming `.xcode-version`, and writes no `DEVELOPER_DIR`

### Requirement: REQ-012 One macOS Job per Pull Request [TEST-008]
WHEN a pull request runs CI, the CI Workflows SHALL use one macOS job: `test.yml` runs the root lean suite plus the `Plugins/SDK` and `Plugins/Template` tests, and `plugins-test.yml` has no `pull_request` trigger.

#### Scenario: P14 One job covers root and plugin tests
- **Path**: P14
- **Trait**: positive
- **GIVEN** `.github/workflows/test.yml` and `.github/workflows/plugins-test.yml`
- **WHEN** the CI runner policy reads them
- **THEN** `test.yml` runs `swift test --package-path Plugins/SDK` and `swift test --package-path Plugins/Template`, every workflow runs the guard right after checkout, and `plugins-test.yml` has no `pull_request` trigger

#### Scenario: N14 A second pull request job or a missing plugin suite is reported
- **Path**: N14
- **Trait**: negative
- **GIVEN** a `plugins-test.yml` with a `pull_request` trigger, or a `test.yml` without the SDK or Template step
- **WHEN** the CI runner policy reads it
- **THEN** each variant is reported with the workflow name

