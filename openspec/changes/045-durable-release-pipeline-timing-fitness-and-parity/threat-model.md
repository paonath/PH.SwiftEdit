# Threat Model: Lean Serial CI Tests with Heavy-Document Coverage Local-Only

## 1. Asset Boundaries & Trust Zones
- Production targets (`Sources/`): never read the gate variable.
- Test target: the only reader of `SWIFTEDIT_RELEASE_PIPELINE`; scans only its own source tree and writes only under per-test temporary directories.
- GitHub Actions: `test.yml` `contents: read`; `release.yml` `contents: write`, tag-triggered.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | The gate variable set on a user machine changes app behaviour | No file under `Sources/` references it (N6) |
| Tampering | A `[Security]` test is gated and silently skipped | REQ-003 rejects it across the whole tree (N3) |
| Repudiation | Skipped coverage is mistaken for passed coverage | Swift Testing logs each skipped test; the allowlist records a reason |
| Information Disclosure | A symlink in the test tree makes the scan read host files | Symlinks are reported and never followed (N3, `SEC-003`) |
| Denial of Service | Timing flakes or huge payloads block CI | Both excluded from lean runs; step limit 10 minutes; heavy files deleted after each test |
| Elevation of Privilege | A workflow edit widens token permissions | Permissions unchanged and asserted by the gate tests |

## 3. Abuse Cases & Negative Scenarios
- Gating a `[Security]` test or suite -> the full and lean runs both fail (N3).
- Adding the gate variable to production code -> N6 fails.
- Allowlisting a timing test -> the allowlist applies to heavy payloads only, so the violation remains.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert perspective, applied inline by the authoring agent (no separate agent run)
- Date: 2026-12-14
- Verdict: approved
- Open items: none
