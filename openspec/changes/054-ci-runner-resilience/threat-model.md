# Threat Model: CI recovery when hosted macOS 26 runners are unavailable

## 1. Asset Boundaries & Trust Zones
Assets: repository secrets used only by `release.yml` and `plugins-release.yml` (`PLUGIN_CATALOG_SIGNING_KEY`, Developer ID and notary secrets), the `GITHUB_TOKEN` of test workflows (read-only), test results shown on pull requests. Trust zones: GitHub-hosted runners (trusted), runners named by the repository variable `MACOS_RUNNER` (trusted only for read-only test workflows), repository variables (writable only by admins), pull request code (untrusted, including forks). Governing rules: `SEC-005`, `TEST-008`.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | A variable points the test jobs at an unexpected runner that reports false green results | Only admins can set repository variables; guard checks macOS 26+ arm64; release workflows ignore the variable |
| Tampering | A different Xcode silently builds release artefacts or hides a compiler difference | `.xcode-version` pin enforced by the guard in every workflow and locally; release workflows on the literal `xcode-27` image |
| Tampering | A dispatcher passes crafted input into a shell line | `workflow_dispatch` declares no `inputs`; fitness reports any `inputs:` in the test workflows |
| Repudiation | Unclear why a run used another runner | `runs-on` expression is visible in the run log; guard prints the detected version and architecture |
| Information Disclosure | Signing secrets exposed on a variable-selected or self-hosted machine | `release.yml` and `plugins-release.yml` keep literal `runs-on: xcode-27` and no `workflow_dispatch`; fitness reports `vars.` in their `runs-on` |
| Denial of Service | Hosted capacity outage blocks every pull request | Manual re-run without commits; variable switches test jobs to another macOS 26 arm64 runner |
| Elevation of Privilege | A manual trigger widens token permissions | Test workflows keep `permissions: contents: read`; fitness checks it |

## 3. Abuse Cases & Negative Scenarios
- `MACOS_RUNNER=ubuntu-latest` or `macos-15`: guard exits non-zero before any build with `::error::` naming `MACOS_RUNNER`.
- Intel runner (`x86_64`): guard exits non-zero.
- Active Xcode 26.6 while `.xcode-version` pins 27.2 and no `Xcode_27.2.app`: guard exits non-zero, no `DEVELOPER_DIR` written.
- `release.yml` edited to `runs-on: ${{ vars.MACOS_RUNNER }}`: fitness violation.
- `plugins-release.yml` gaining `workflow_dispatch`: fitness violation.
- `test.yml` dispatch with `inputs:`: fitness violation.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-23
- Verdict: approved
