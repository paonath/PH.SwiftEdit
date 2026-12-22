#!/usr/bin/env bash
#
# package-plugin.sh - build and zip one PH.SwiftEdit plugin for the catalog.
#
# Usage:
#   Plugins/Scripts/package-plugin.sh <plugin-dir> [--expect-id <id>] [--expect-version <semver>] [--out <dir>]
#   Plugins/Scripts/package-plugin.sh --help
#
# library plugins: Release build with -Osize, ad-hoc codesign of the dylib named by `entry`.
# assets plugins:  copy of resources/ (no code is ever packaged).
#
# Zip content (nothing else is ever added):
#   manifest.json, the entry dylib or resources/, and LICENSE / README.md when present.
#
# Outputs (default --out: .tmp/output/plugins), all named <id>-<version>:
#   .zip      the plugin package
#   .zip.sha256  SHA-256 of the zip
#   .json     catalog metadata (manifest fields, file, sha256, size) read by plugin-catalog merge
# Build products stay under <out>/build/<id>; the plugin folder itself is never written.
#
# Refused input: missing or invalid manifest.json, id or version different from --expect-*,
# any symbolic link in the plugin folder, an assets manifest with `entry`, a library without one.
#
# Exit codes:
#   0  package written
#   1  invalid plugin folder or manifest
#   2  usage error
#   3  build or signing failure
set -euo pipefail
IFS=$'\n\t'

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly repo_root
readonly id_pattern='^[a-z0-9-][a-z0-9.-]{2,63}$'
readonly semver_pattern='^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(-[0-9A-Za-z.-]+)?(\+[0-9A-Za-z.-]+)?$'

plugin_dir=""
expect_id=""
expect_version=""
out_dir="${repo_root}/.tmp/output/plugins"
stage_dir=""

usage() {
    printf 'usage: %s <plugin-dir> [--expect-id <id>] [--expect-version <semver>] [--out <dir>]\n' "$0" >&2
    exit 2
}

help() {
    sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed -e '/^set -euo/d' -e 's/^# \{0,1\}//'
    exit 0
}

fail() {
    printf 'Error: %s\n' "$1" >&2
    exit "${2:-1}"
}

cleanup() {
    if [[ -n "$stage_dir" ]]; then
        rm -rf -- "${stage_dir:?}"
    fi
}
trap cleanup EXIT INT TERM

# Reads one manifest field; prints nothing when the key is absent.
manifest_field() {
    local key="$1"
    plutil -extract "$key" raw -o - "${plugin_dir}/manifest.json" 2>/dev/null || true
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --expect-id) [[ $# -ge 2 ]] || usage; expect_id="$2"; shift 2 ;;
        --expect-version) [[ $# -ge 2 ]] || usage; expect_version="$2"; shift 2 ;;
        --out) [[ $# -ge 2 ]] || usage; out_dir="$2"; shift 2 ;;
        -h|--help) help ;;
        -*) usage ;;
        *) [[ -z "$plugin_dir" ]] || usage; plugin_dir="$1"; shift ;;
    esac
done
[[ -n "$plugin_dir" ]] || usage
[[ -d "$plugin_dir" ]] || fail "plugin folder not found"
plugin_dir="$(cd "$plugin_dir" && pwd)"

# Validate everything before writing anything.
[[ -f "${plugin_dir}/manifest.json" && ! -L "${plugin_dir}/manifest.json" ]] || fail "manifest.json missing"
if [[ -n "$(find "$plugin_dir" -path "${plugin_dir}/.build" -prune -o -type l -print -quit)" ]]; then
    fail "the plugin folder contains a symbolic link"
fi

id="$(manifest_field id)"
version="$(manifest_field version)"
kind="$(manifest_field kind)"
kind="${kind:-library}"
entry="$(manifest_field entry)"

[[ "$id" =~ $id_pattern ]] || fail "manifest id is not valid"
[[ "$version" =~ $semver_pattern ]] || fail "manifest version is not a semantic version"
[[ -z "$expect_id" || "$id" == "$expect_id" ]] || fail "manifest id does not match --expect-id"
[[ -z "$expect_version" || "$version" == "$expect_version" ]] || fail "manifest version does not match --expect-version"
case "$kind" in
    library)
        [[ -n "$entry" && "$entry" != .* && "$entry" != */* ]] || fail "library manifest needs a plain entry file name"
        ;;
    assets)
        [[ -z "$entry" ]] || fail "assets manifest must not declare an entry"
        [[ -d "${plugin_dir}/resources" ]] || fail "assets plugin has no resources folder"
        ;;
    *) fail "manifest kind is not supported" ;;
esac

mkdir -p "$out_dir"
# Absolute, because the zip is created from inside the staging folder.
out_dir="$(cd "$out_dir" && pwd)"
readonly out_dir
readonly name="${id}-${version}"
readonly zip="${out_dir}/${name}.zip"
stage_dir="$(mktemp -d "${out_dir}/stage-${name}.XXXXXX")"
cp "${plugin_dir}/manifest.json" "${stage_dir}/manifest.json"
for extra in LICENSE README.md; do
    if [[ -f "${plugin_dir}/${extra}" ]]; then
        cp "${plugin_dir}/${extra}" "${stage_dir}/${extra}"
    fi
done

if [[ "$kind" == "library" ]]; then
    scratch="${out_dir}/build/${id}"
    swift build -c release --package-path "$plugin_dir" --scratch-path "$scratch" -Xswiftc -Osize >&2 \
        || fail "release build failed" 3
    bin_dir="$(swift build -c release --package-path "$plugin_dir" --scratch-path "$scratch" --show-bin-path)"
    [[ -f "${bin_dir}/${entry}" ]] || fail "build did not produce the manifest entry" 3
    cp "${bin_dir}/${entry}" "${stage_dir}/${entry}"
    codesign --force --sign - "${stage_dir}/${entry}" >&2 || fail "codesign failed" 3
else
    ditto --norsrc --noextattr "${plugin_dir}/resources" "${stage_dir}/resources"
fi

rm -f -- "${zip:?}" "${zip}.sha256" "${out_dir}/${name}.json"
(cd "$stage_dir" && ditto -c -k --norsrc --noextattr . "$zip")
sha="$(shasum -a 256 "$zip" | cut -d ' ' -f 1)"
printf '%s  %s\n' "$sha" "${name}.zip" > "${zip}.sha256"
size="$(stat -f %z "$zip")"

# Metadata = manifest without `entry` (the catalog never needs it) plus file, checksum and size.
metadata="${out_dir}/${name}.json"
cp "${plugin_dir}/manifest.json" "$metadata"
plutil -remove entry "$metadata" 2>/dev/null || true
plutil -remove contributes "$metadata" 2>/dev/null || true
plutil -replace kind -string "$kind" "$metadata"
plutil -insert file -string "${name}.zip" "$metadata"
plutil -insert sha256 -string "$sha" "$metadata"
plutil -insert size -integer "$size" "$metadata"

printf 'Package: %s\n' "$zip"
