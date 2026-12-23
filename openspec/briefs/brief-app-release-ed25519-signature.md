# Brief: Ed25519 Detached Signature for App Releases

- **Change ID**: `051-app-release-ed25519-signature` (`050` stays reserved for the plugin manager change named in 049)
- **Branch**: `feature/app-release-ed25519-signature` (based on `feature/plugins-sdk-layout-and-distribution`)
- **Date**: `2026-12-23`
- **Workflow**: `myspec-quick`
- **Modifies Specs**: `openspec/specs/release-pipeline-and-test-gating/spec.md` (`ADDED REQ-005`, `REQ-006`, `REQ-007`)
- **Amends Constitution**: `none` (adheres to `openspec/Constitution.md`; `SEC-003`, `SEC-005`, `API-005`, `TEST-001`, `SDD-009`)

## 1. Disambiguated Prompt
1. `plugin-catalog` gains `sign-file --file <path> --output <sig>` and `verify-file --file --signature --public-key`: detached Ed25519 over the exact bytes of any regular file up to 512 MiB, key only from `PLUGIN_CATALOG_SIGNING_KEY`, symlinks and non-regular files refused.
2. `release.yml` builds `plugin-catalog`, then a dedicated step signs `dist/<archive>.zip` into `.zip.sig`, verifies it against `Plugins/catalog-public-key.txt` and publishes it next to `.zip` and `.zip.sha256`. Apple `codesign` / Developer ID / notarization unchanged.
3. Missing secret, signing failure or a secret that does not match the public key: warning, release continues unsigned, no `.sig` that fails verification is ever published.
4. Tests: `PluginFileSigningTests` (SDK) and `appReleaseSigningViolations` fitness policy. Docs: README, bundled Help, `Plugins/README.md`. In-app verification deferred to change 050.

## 2. `/qa` Decision Log
| # | Question | Decision |
| :--- | :--- | :--- |
| 1 | What "same signature as plugins" means (Gatekeeper accepts only Apple certificates) | Detached Ed25519 with `PLUGIN_CATALOG_SIGNING_KEY`; `codesign` path unchanged (Recommended) |
| 2 | Which file to sign (catalog `sign` has a 1 MiB limit) | New `sign-file` command signing the zip directly (user choice over signing the `.sha256`) |
| 3 | Behaviour without the secret or with a mismatching key | Skip the signature with a warning (user choice over fail-closed); a new control, so no existing security control is weakened and no Security-Waiver is needed |
| 4 | In-app signature verification | Deferred to change 050 (Recommended) |

No `STOP` issued; all four items answered.

## 3. STRIDE
| Category | Threat | Mitigation |
| :--- | :--- | :--- |
| Spoofing | A forged zip on a look-alike release | Ed25519 signature over the exact zip bytes, verifiable with the committed public key |
| Tampering | Zip altered after signing | `verify-file` fails on any changed byte (`N8`); CI verifies before upload |
| Repudiation | Unclear which build produced a release | Signature produced only in the tag-triggered `release.yml`; workflow logs record the warning when unsigned |
| Information Disclosure | Key leaked through argv, logs or a pull request | Key only in the signing step `env`; tool prints no key material; `release.yml` has no `pull_request` trigger (`N9`) |
| Denial of Service | Huge or special file read into memory | 512 MiB ceiling checked before loading; only regular files, no symlink following (`N8`) |
| Elevation of Privilege | Same key reused across catalog and app | Accepted: a zip is never a valid catalog JSON, and catalog verification parses schema v1; rotation procedure in `Plugins/README.md` covers both |

- Security Review: approved

## 4. Path Coverage
| Unit | Positive | Negative / Security |
| :--- | :--- | :--- |
| `plugin-catalog sign-file` / `verify-file` | `P8`: 2 MiB file signed and verified, 64-byte signature, key never printed | `N8`: tampered file or foreign key fails; missing or malformed key exits 1 with no file and no key echo; symlink and directory refused; oversized file refused before loading; usage code 2 |
| `release.yml` signing policy | `P7`: live `release.yml` passes `appReleaseSigningViolations` | `N9`: key in a `run` line, missing `verify-file`, or a `pull_request` trigger reported |

## 5. Verification
- `swift test --package-path Plugins/SDK`: 36 tests passed.
- `swift test`: 636 tests passed. `PluginPackagingScriptTests` P5 fails once on a freshly created worktree because a concurrent test creates `Plugins/Template/.tmp/test-results`; pre-existing and unrelated to this change.
- Local simulation of the signing step: correct key → `.sig` published; missing key and mismatching key → warning, no `.sig`.
