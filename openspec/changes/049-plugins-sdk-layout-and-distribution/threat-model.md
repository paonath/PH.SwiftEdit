# Threat Model: Plugin SDK package, template, packaging and signed catalog

## 1. Asset Boundaries & Trust Zones
Assets: catalog signing private key, `index.json` and `index.json.sig`, plugin zips and their SHA-256, plugin manifests, the app release pipeline, the SDK source. Trust zones: developer machine (trusted), GitHub Actions with repository secrets (trusted, least privilege per workflow), GitHub Releases download channel (integrity checked, authenticity from the signature), plugin source packages (untrusted input to packaging). Governing rules: `AR-001`, `AR-005`, `API-005`, `API-006`, `SEC-003`, `SEC-005`, `SEC-008`.

## 2. STRIDE Threat Analysis

| Threat Category | Potential Vector | Security Requirement & Mitigation |
| :--- | :--- | :--- |
| Spoofing | Attacker serves a forged `index.json` from a look-alike release or a hijacked asset | Ed25519 signature over the exact catalog bytes, verified by `plugin-catalog verify` with the committed public key (in-app check in 050); entry URLs limited to `https://github.com/` |
| Tampering | Zip replaced after publishing, or zip carrying `../` entries or symlinks | Per-zip SHA-256 recorded in the signed catalog; `package-plugin.sh` adds only `manifest.json`, the entry dylib or `resources/`, `LICENSE`, `README.md`, refuses symlinks and names with `..` |
| Repudiation | Unclear which tag produced a catalog entry | Workflow checks tag id and version equal the manifest; catalog entry URL embeds the tag; GitHub release history is the audit trail |
| Information Disclosure | Private key leaked through argv, logs, disk or a fork pull request | Key read only from `PLUGIN_CATALOG_SIGNING_KEY` environment, masked, never written; `plugins-release.yml` runs only on tag push (no `pull_request` trigger); secret scan gate in archive |
| Denial of Service | Oversized catalog or metadata exhausts the tool; plugin CI slows root CI | Catalog and metadata capped at 1 MiB, manifest at 64 KiB; plugin tests in a separate path-filtered workflow |
| Elevation of Privilege | A plugin tag triggers the app release with `contents: write`; a plugin build pulls root dependencies or links app code | `release.yml` restricted to `v*`; SDK has zero dependencies and Template depends only on `../SDK` (topology fitness); `SwiftEditPluginTesting` never linked by shipped targets; asset packs cannot declare `entry` |

## 3. Abuse Cases & Negative Scenarios
- One byte of `index.json` changed after signing: `verify` exits non-zero.
- Metadata URL `http://evil.example/x.zip` or SHA-256 of 63 characters: `merge` exits non-zero and writes no catalog.
- Signing without `PLUGIN_CATALOG_SIGNING_KEY`: `sign` exits non-zero, no signature file.
- Symlink `resources/key -> ~/.ssh/id_ed25519` in a plugin folder: packaging exits non-zero, nothing written outside `.tmp/output/`.
- Tag `plugin/it.ph.snippets/v9.9.9` on a manifest at `1.0.0`: workflow fails before upload.
- Asset manifest declaring `entry: "x.dylib"`: decoding fails with `invalidEntry`.
- `SwiftEditUI` gaining a dependency on `SwiftEditPluginTesting`: architecture fitness violation.

## 4. Security Review Verdict
- Reviewer: cyber-security-expert (inline review by the planning agent, no separate agent run)
- Date: 2026-12-22
- Verdict: approved
