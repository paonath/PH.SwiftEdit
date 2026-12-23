# Threat Model: Fitness test-support target and size report

## 1. Asset Boundaries & Trust Zones
Assets: shipped app binary, repository working tree, `build/` release folders, `.tmp/output/`. Trust zones: developer machine (trusted), GitHub CI (must not run local-only checks). Governing rules: `AR-001`, `TEST-006`, `SEC-003`.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | A stale `build/<version>` is taken as previous build | Script resolves previous version by semantic sort and prints its path in the report |
| Tampering | Size baseline edited to hide growth | Baseline is versioned in Git; changes reviewed in the diff; malformed baseline fails closed |
| Repudiation | Size claims without evidence | Report JSON stored with the release notes; `CHANGELOG.md` cites measured delta only |
| Information Disclosure | Report leaks absolute home paths into committed files | Report written only under `.tmp/output/` (gitignored); paths made repo-relative |
| Denial of Service | Budget test slows or breaks CI | Test gated by `SWIFTEDIT_RELEASE_PIPELINE`, listed in `CIGateFitness` local-only set |
| Elevation of Privilege | Script deletes or writes outside its scope | `set -euo pipefail`, quoted paths, no `eval`, no `rm` outside `.tmp/`, no `sudo` |

## 3. Abuse Cases & Negative Scenarios
- Baseline JSON truncated: decoding throws, budget test fails.
- Release app missing: script exits non-zero, nothing written outside `.tmp/output/`.
- Build folder name with spaces: quoted handling, report still produced.
- Fitness type re-added to `SwiftEditCore`: fitness scan reports a violation.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-22
- Verdict: approved
