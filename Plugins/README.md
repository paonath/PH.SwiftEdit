# PH.SwiftEdit plugins

Plugins run in their own sandboxed helper process and talk to the app through a versioned JSON protocol. This folder holds everything needed to write, test, package and publish them.

## Layout

```text
Plugins/
├── SDK/                      # package PH.SwiftEdit.PluginSDK, no external dependencies
│   ├── Sources/SwiftEditPluginProtocol/   # wire types and manifest v1
│   ├── Sources/SwiftEditPluginCore/       # product PH.SwiftEdit.Plugin.Core, linked by every plugin
│   ├── Sources/SwiftEditPluginTesting/    # PluginTestHarness and FakePluginHost, for tests only
│   └── Sources/plugin-catalog/            # catalog merge, sign, verify and keygen tool
├── Template/                 # starting point for a new plugin
├── Scripts/
│   ├── package-plugin.sh     # builds and zips one plugin
│   └── make-catalog.sh       # merges plugin metadata into a signed index.json
└── catalog-public-key.txt    # Ed25519 public key that verifies index.json.sig
```

Dependency direction: the app depends on `SDK`, every plugin depends on `SDK`, and a plugin never depends on the app package. A fitness test enforces this.

## Create a plugin

1. Copy `Plugins/Template` to `Plugins/<Name>`.
2. In `Package.swift`, rename the package, the product and the targets.
3. In `manifest.json`, set a new `id` (lowercase letters, digits, `.` and `-`), `name`, `version` and `entry` (`lib<Product>.dylib`).
4. Implement your actions in the type that conforms to `SwiftEditPlugin` and keep the `swiftedit_plugin_main` entry point.
5. Test with `swift test --package-path Plugins/<Name>`; `PluginTestHarness` runs your plugin with a fake host storage.

An asset pack (for example fonts) sets `"kind": "assets"`, has no `entry` and keeps its files under `resources/`.

## Manifest fields

| Field | Required | Notes |
| :--- | :--- | :--- |
| `schemaVersion` | yes | Always `1`. |
| `id`, `name`, `version` | yes | `version` is a semantic version. |
| `protocolVersion` | yes | Range `{ "min": 1, "max": 1 }`. |
| `kind` | no | `library` (default) or `assets`. |
| `entry` | for `library` | Dylib file name; forbidden for `assets`. |
| `minAppVersion` | no | Lowest app version that supports the plugin. |
| `capabilities` | yes | For example `["storage"]`. |
| `contributes` | no | Reserved; ignored for now. |

## Package and publish

- Package locally: `Plugins/Scripts/package-plugin.sh Plugins/<Name>`. The zip, its `.sha256` and a metadata JSON land in `.tmp/output/plugins/`.
- Publish: push a tag `plugin/<id>/v<version>`, for example `plugin/it.ph.template/v0.1.0`. The tag must match `id` and `version` in `manifest.json`.
- The `plugins-release.yml` workflow tests and packages the plugin, attaches the zip to the tag release, then rebuilds and signs `index.json` on the rolling `plugins-catalog` release.
- App tags (`v*`) and plugin tags never trigger each other's workflow.

## Catalog signing key

- The private key lives only in the GitHub secret `PLUGIN_CATALOG_SIGNING_KEY`; `catalog-public-key.txt` holds the public key.
- Create a key pair with `swift run --package-path Plugins/SDK plugin-catalog keygen --public-key-out Plugins/catalog-public-key.txt`; the private key is printed once on standard output.
- Rotation: generate a new pair, replace the secret and the public key, and ship an app release that contains the new public key before publishing new plugins.
- The same key signs app releases: `release.yml` writes a detached `.zip.sig` with `plugin-catalog sign-file` and checks it with `verify-file` against `catalog-public-key.txt`. Without the secret, or when it does not match, the app release is published unsigned with a warning.
- Verify any signed file: `swift run --package-path Plugins/SDK plugin-catalog verify-file --file <file> --signature <file>.sig --public-key Plugins/catalog-public-key.txt`.
