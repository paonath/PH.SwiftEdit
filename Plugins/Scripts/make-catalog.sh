#!/usr/bin/env bash
#
# make-catalog.sh - merge plugin metadata into a signed plugin catalog.
#
# Usage:
#   PLUGIN_CATALOG_SIGNING_KEY=<base64 key> Plugins/Scripts/make-catalog.sh \
#       --input <metadata-dir> --base-url <https://github.com/<owner>/<repo>/releases/download> \
#       [--output-dir <dir>] [--public-key <file>]
#   Plugins/Scripts/make-catalog.sh --help
#
# Steps: plugin-catalog merge -> sign -> verify. Verifying with the committed public key catches a
# secret that does not match Plugins/catalog-public-key.txt before anything is published.
#
# Outputs (default --output-dir: .tmp/output/catalog):
#   index.json       catalog schema version 1, latest version per plugin id, sorted
#   index.json.sig   base64 Ed25519 signature of the exact index.json bytes
#
# The signing key is read only from the environment and never passed on a command line.
#
# Exit codes:
#   0  catalog written, signed and verified
#   1  invalid metadata, missing or wrong key, signature mismatch, missing public key
#   2  usage error
set -euo pipefail
IFS=$'\n\t'

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
readonly repo_root
input=""
base_url=""
output_dir="${repo_root}/.tmp/output/catalog"
public_key="${repo_root}/Plugins/catalog-public-key.txt"

usage() {
    printf 'usage: %s --input <dir> --base-url <url> [--output-dir <dir>] [--public-key <file>]\n' "$0" >&2
    exit 2
}

help() {
    sed -n '2,/^set -euo/p' "${BASH_SOURCE[0]}" | sed -e '/^set -euo/d' -e 's/^# \{0,1\}//'
    exit 0
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --input) [[ $# -ge 2 ]] || usage; input="$2"; shift 2 ;;
        --base-url) [[ $# -ge 2 ]] || usage; base_url="$2"; shift 2 ;;
        --output-dir) [[ $# -ge 2 ]] || usage; output_dir="$2"; shift 2 ;;
        --public-key) [[ $# -ge 2 ]] || usage; public_key="$2"; shift 2 ;;
        -h|--help) help ;;
        *) usage ;;
    esac
done

[[ -n "$input" && -n "$base_url" ]] || usage
[[ -d "$input" ]] || { printf 'Error: metadata folder not found\n' >&2; exit 1; }
[[ -f "$public_key" ]] || { printf 'Error: public key file not found\n' >&2; exit 1; }

mkdir -p "$output_dir"
readonly catalog="${output_dir}/index.json"
readonly signature="${output_dir}/index.json.sig"
rm -f -- "${catalog:?}" "${signature:?}"

readonly tool=(swift run --quiet --package-path "${repo_root}/Plugins/SDK" --scratch-path "${repo_root}/.tmp/plugin-sdk-build" plugin-catalog)

if ! "${tool[@]}" merge --input "$input" --base-url "$base_url" --output "$catalog" \
    || ! "${tool[@]}" sign --catalog "$catalog" --output "$signature" \
    || ! "${tool[@]}" verify --catalog "$catalog" --signature "$signature" --public-key "$public_key"; then
    # Never leave a catalog without a matching signature behind.
    rm -f -- "${catalog:?}" "${signature:?}"
    exit 1
fi

printf 'Catalog: %s\nSignature: %s\n' "$catalog" "$signature"
